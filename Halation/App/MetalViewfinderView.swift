import CoreVideo
import Metal
import MetalKit
import os
import SwiftUI

/// Renders live camera CVPixelBuffer frames through HalationRenderPipeline onto an MTKView.
public struct MetalViewfinderView: UIViewRepresentable {
    public let pipeline: HalationRenderPipeline?
    public let parametersProvider: @MainActor @Sendable () -> RenderParameters
    public let frameSource: LiveFrameBufferBox

    public init(
        pipeline: HalationRenderPipeline?,
        frameSource: LiveFrameBufferBox,
        parametersProvider: @escaping @MainActor @Sendable () -> RenderParameters
    ) {
        self.pipeline = pipeline
        self.frameSource = frameSource
        self.parametersProvider = parametersProvider
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(pipeline: pipeline, frameSource: frameSource, parametersProvider: parametersProvider)
    }

    public func makeUIView(context: Context) -> MTKView {
        let view = MTKView()
        view.device = pipeline?.device ?? MTLCreateSystemDefaultDevice()
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.isPaused = (pipeline == nil)
        view.enableSetNeedsDisplay = false
        view.preferredFramesPerSecond = 60
        view.backgroundColor = .black
        view.delegate = context.coordinator
        return view
    }

    public func updateUIView(_ uiView: MTKView, context: Context) {
        uiView.isPaused = (pipeline == nil)
        context.coordinator.update(parametersProvider: parametersProvider)
    }

    public static func dismantleUIView(_ uiView: MTKView, coordinator: Coordinator) {
        uiView.isPaused = true
        uiView.delegate = nil
        coordinator.flushCache()
    }

    @MainActor
    public final class Coordinator: NSObject, MTKViewDelegate {
        private let pipeline: HalationRenderPipeline?
        private let frameSource: LiveFrameBufferBox
        private var parametersProvider: @MainActor @Sendable () -> RenderParameters
        private var textureCache: CVMetalTextureCache?
        private var renderPipelineState: MTLRenderPipelineState?
        private var processedTexture: MTLTexture?
        private var lastRenderedGeneration: UInt64 = 0

        private static let displayShaderSource = """
        #include <metal_stdlib>
        using namespace metal;
        struct VertexOut {
            float4 position [[position]];
            float2 texCoord;
        };
        vertex VertexOut viewfinderVertex(uint vid [[vertex_id]], constant float2 *scale [[buffer(0)]]) {
            const float2 positions[4] = { {-1, -1}, {1, -1}, {-1, 1}, {1, 1} };
            const float2 texCoords[4] = { {0, 1}, {1, 1}, {0, 0}, {1, 0} };
            VertexOut out;
            out.position = float4(positions[vid] * (*scale), 0.0, 1.0);
            out.texCoord = texCoords[vid];
            return out;
        }
        fragment float4 viewfinderFragment(VertexOut in [[stage_in]], texture2d<float> tex [[texture(0)]]) {
            constexpr sampler s(address::clamp_to_edge, filter::linear);
            return tex.sample(s, in.texCoord);
        }
        """

        init(
            pipeline: HalationRenderPipeline?,
            frameSource: LiveFrameBufferBox,
            parametersProvider: @escaping @MainActor @Sendable () -> RenderParameters
        ) {
            self.pipeline = pipeline
            self.frameSource = frameSource
            self.parametersProvider = parametersProvider
            super.init()

            if let device = pipeline?.device {
                var cache: CVMetalTextureCache?
                CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache)
                self.textureCache = cache
                self.renderPipelineState = Self.buildDisplayPipeline(device: device)
            }
        }

        func update(parametersProvider: @escaping @MainActor @Sendable () -> RenderParameters) {
            self.parametersProvider = parametersProvider
        }

        func flushCache() {
            if let textureCache {
                CVMetalTextureCacheFlush(textureCache, 0)
            }
        }

        public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        public func draw(in view: MTKView) {
            let snapshot = frameSource.latestIfUpdated(after: lastRenderedGeneration)
            guard let pipeline,
                  let textureCache,
                  let renderPipelineState,
                  let snapshot else {
                return
            }

            let pixelBuffer = snapshot.buffer.value
            let width = CVPixelBufferGetWidth(pixelBuffer)
            let height = CVPixelBufferGetHeight(pixelBuffer)
            guard width > 0, height > 0 else { return }

            var cvTextureOut: CVMetalTexture?
            let status = CVMetalTextureCacheCreateTextureFromImage(
                kCFAllocatorDefault,
                textureCache,
                pixelBuffer,
                nil,
                .bgra8Unorm,
                width,
                height,
                0,
                &cvTextureOut
            )
            guard status == kCVReturnSuccess,
                  let cvTexture = cvTextureOut,
                  let inputTexture = CVMetalTextureGetTexture(cvTexture),
                  let intermediate = ensureProcessedTexture(device: pipeline.device, width: width, height: height),
                  let commandBuffer = pipeline.commandQueue.makeCommandBuffer() else {
                return
            }

            let params = parametersProvider()
            do {
                try pipeline.encode(
                    inputTexture: inputTexture,
                    outputTexture: intermediate,
                    parameters: params,
                    into: commandBuffer
                )
            } catch {
                return
            }

            guard let drawable = view.currentDrawable,
                  let renderPass = view.currentRenderPassDescriptor,
                  let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPass) else {
                return
            }

            let drawableW = max(1.0, Float(drawable.texture.width))
            let drawableH = max(1.0, Float(drawable.texture.height))
            let texAspect = Float(width) / Float(height)
            let viewAspect = drawableW / drawableH
            var scale = SIMD2<Float>(1.0, 1.0)
            if texAspect > viewAspect {
                scale.x = texAspect / viewAspect
            } else {
                scale.y = viewAspect / texAspect
            }

            encoder.setRenderPipelineState(renderPipelineState)
            encoder.setVertexBytes(&scale, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
            encoder.setFragmentTexture(intermediate, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.endEncoding()

            // Keep CVMetalTexture alive until GPU finishes reading it.
            let retainedTexture = UncheckedSendableBox(cvTexture)
            commandBuffer.addCompletedHandler { _ in
                _ = retainedTexture.value
            }
            commandBuffer.present(drawable)
            commandBuffer.commit()
            lastRenderedGeneration = snapshot.generation
        }

        private func ensureProcessedTexture(device: MTLDevice, width: Int, height: Int) -> MTLTexture? {
            if let existing = processedTexture,
               existing.width == width,
               existing.height == height {
                return existing
            }
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm,
                width: width,
                height: height,
                mipmapped: false
            )
            desc.usage = [.shaderRead, .shaderWrite]
            desc.storageMode = .private
            let created = device.makeTexture(descriptor: desc)
            processedTexture = created
            return created
        }

        private static func buildDisplayPipeline(device: MTLDevice) -> MTLRenderPipelineState? {
            guard let lib = try? device.makeLibrary(source: displayShaderSource, options: nil),
                  let vfn = lib.makeFunction(name: "viewfinderVertex"),
                  let ffn = lib.makeFunction(name: "viewfinderFragment") else {
                return nil
            }
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = vfn
            desc.fragmentFunction = ffn
            desc.colorAttachments[0].pixelFormat = .bgra8Unorm
            return try? device.makeRenderPipelineState(descriptor: desc)
        }
    }
}

private struct UncheckedSendableBox<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}

/// Thread-safe holder passing the latest camera frame buffer with monotonic generation tracking.
public final class LiveFrameBufferBox: @unchecked Sendable {
    private struct State: Sendable {
        var buffer: UncheckedSendableBox<CVPixelBuffer>?
        var generation: UInt64 = 0
    }

    private let lock = OSAllocatedUnfairLock<State>(initialState: State())

    public init() {}

    public func update(_ buffer: CVPixelBuffer) {
        let boxed = UncheckedSendableBox(buffer)
        lock.withLock { state in
            state.buffer = boxed
            state.generation &+= 1
        }
    }

    public func clear() {
        lock.withLock { state in
            state.buffer = nil
        }
    }

    fileprivate func latestIfUpdated(after generation: UInt64) -> (buffer: UncheckedSendableBox<CVPixelBuffer>, generation: UInt64)? {
        lock.withLock { state in
            guard let buffer = state.buffer, state.generation != generation else {
                return nil
            }
            return (buffer, state.generation)
        }
    }
}
