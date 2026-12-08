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
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.preferredFramesPerSecond = 60
        view.backgroundColor = .black
        view.delegate = context.coordinator
        return view
    }

    public func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.update(parametersProvider: parametersProvider)
    }

    @MainActor
    public final class Coordinator: NSObject, MTKViewDelegate {
        private let pipeline: HalationRenderPipeline?
        private let frameSource: LiveFrameBufferBox
        private var parametersProvider: @MainActor @Sendable () -> RenderParameters
        private var textureCache: CVMetalTextureCache?
        private var renderPipelineState: MTLRenderPipelineState?
        private var processedTexture: MTLTexture?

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

        public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        public func draw(in view: MTKView) {
            guard let pipeline,
                  let textureCache,
                  let renderPipelineState,
                  let pixelBuffer = frameSource.takeLatest(),
                  let drawable = view.currentDrawable,
                  let renderPass = view.currentRenderPassDescriptor,
                  let commandBuffer = pipeline.commandQueue.makeCommandBuffer() else {
                return
            }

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
                  let inputTexture = CVMetalTextureGetTexture(cvTexture) else {
                return
            }

            guard let intermediate = ensureProcessedTexture(device: pipeline.device, width: width, height: height) else {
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

            // Aspect-fill draw onto MTKView drawable.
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

            guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPass) else { return }
            encoder.setRenderPipelineState(renderPipelineState)
            encoder.setVertexBytes(&scale, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
            encoder.setFragmentTexture(intermediate, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.endEncoding()

            commandBuffer.present(drawable)
            commandBuffer.commit()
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

/// Thread-safe holder passing the latest camera frame buffer to the MTKView draw loop.
public final class LiveFrameBufferBox: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<CVPixelBuffer?>(initialState: nil)

    public init() {}

    public func update(_ buffer: CVPixelBuffer) {
        lock.withLock { $0 = buffer }
    }

    public func takeLatest() -> CVPixelBuffer? {
        lock.withLock { $0 }
    }
}
