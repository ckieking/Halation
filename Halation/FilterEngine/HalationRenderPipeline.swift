import CoreGraphics
import Foundation
import Metal

public enum HalationPipelineError: Error, Sendable {
    case metalUnavailable
    case libraryLoadFailed
    case pipelineCreationFailed(String)
    case lutLoadFailed(String)
    case textureAllocationFailed
    case commandEncodingFailed
}

/// Thread-safe Metal compute pipeline shared by live viewfinder preview and full-resolution capture.
public final class HalationRenderPipeline: @unchecked Sendable {
    public let device: MTLDevice
    public let commandQueue: MTLCommandQueue

    private let extractPipeline: MTLComputePipelineState
    private let blurHorizontalPipeline: MTLComputePipelineState
    private let blurVerticalPipeline: MTLComputePipelineState
    private let compositePipeline: MTLComputePipelineState

    private let lock = NSLock()
    private var lutCache: [FilmStockID: MTLTexture] = [:]
    private var linearScratch: MTLTexture?
    private var highlightScratch: MTLTexture?
    private var blurScratch: MTLTexture?
    private var scratchSize: (width: Int, height: Int) = (0, 0)

    public init(device: MTLDevice? = MTLCreateSystemDefaultDevice()) throws {
        guard let device, let queue = device.makeCommandQueue() else {
            throw HalationPipelineError.metalUnavailable
        }
        self.device = device
        self.commandQueue = queue

        let library: MTLLibrary
        if let bundleLib = try? device.makeDefaultLibrary(bundle: Bundle(for: HalationRenderPipeline.self)) {
            library = bundleLib
        } else if let defaultLib = device.makeDefaultLibrary() {
            library = defaultLib
        } else {
            throw HalationPipelineError.libraryLoadFailed
        }

        self.extractPipeline = try Self.makeComputePipeline(device: device, library: library, functionName: "halationExtractKernel")
        self.blurHorizontalPipeline = try Self.makeComputePipeline(device: device, library: library, functionName: "gaussianBlurHorizontalKernel")
        self.blurVerticalPipeline = try Self.makeComputePipeline(device: device, library: library, functionName: "gaussianBlurVerticalKernel")
        self.compositePipeline = try Self.makeComputePipeline(device: device, library: library, functionName: "filmCompositeKernel")
    }

    private static func makeComputePipeline(
        device: MTLDevice,
        library: MTLLibrary,
        functionName: String
    ) throws -> MTLComputePipelineState {
        guard let fn = library.makeFunction(name: functionName) else {
            throw HalationPipelineError.pipelineCreationFailed(functionName)
        }
        return try device.makeComputePipelineState(function: fn)
    }

    public func preloadLUT(for stock: FilmStock, bundle: Bundle? = nil) throws {
        _ = try lutTexture(for: stock, bundle: bundle)
    }

    private func lutTexture(for stock: FilmStock, bundle: Bundle? = nil) throws -> MTLTexture {
        lock.lock()
        if let cached = lutCache[stock.id] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let searchBundles = [bundle, Bundle(for: HalationRenderPipeline.self), Bundle.main].compactMap { $0 }
        var foundURL: URL?
        for b in searchBundles {
            if let url = b.url(forResource: stock.lutResourceName, withExtension: "cube") {
                foundURL = url
                break
            }
        }

        guard let lutURL = foundURL,
              let parsed = try? CubeLUTParser.parse(contentsOf: lutURL),
              let texture = parsed.makeTexture(device: device) else {
            throw HalationPipelineError.lutLoadFailed(stock.lutResourceName)
        }

        lock.lock()
        lutCache[stock.id] = texture
        lock.unlock()
        return texture
    }

    private func ensureScratchTextures(width: Int, height: Int) throws -> (linear: MTLTexture, highlight: MTLTexture, blur: MTLTexture) {
        if scratchSize.width == width,
           scratchSize.height == height,
           let linearScratch,
           let highlightScratch,
           let blurScratch {
            return (linearScratch, highlightScratch, blurScratch)
        }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: width,
            height: height,
            mipmapped: false
        )
        descriptor.usage = [.shaderRead, .shaderWrite]
        descriptor.storageMode = .private

        guard let linear = device.makeTexture(descriptor: descriptor),
              let highlight = device.makeTexture(descriptor: descriptor),
              let blur = device.makeTexture(descriptor: descriptor) else {
            throw HalationPipelineError.textureAllocationFailed
        }

        self.linearScratch = linear
        self.highlightScratch = highlight
        self.blurScratch = blur
        self.scratchSize = (width, height)
        return (linear, highlight, blur)
    }

    public func encode(
        inputTexture: MTLTexture,
        outputTexture: MTLTexture,
        parameters: RenderParameters,
        into commandBuffer: MTLCommandBuffer,
        bundle: Bundle? = nil
    ) throws {
        let width = inputTexture.width
        let height = inputTexture.height
        let lut = try lutTexture(for: parameters.filmStock, bundle: bundle)

        lock.lock()
        let scratch = try ensureScratchTextures(width: width, height: height)
        lock.unlock()

        var uniforms = HalationUniforms(parameters: parameters, imageWidth: width, imageHeight: height)
        let threadsPerGroup = MTLSize(width: 16, height: 16, depth: 1)
        let threadgroups = MTLSize(
            width: (width + 15) / 16,
            height: (height + 15) / 16,
            depth: 1
        )

        // Pass 1: Exposure + Linearize + Highlight extraction
        guard let pass1 = commandBuffer.makeComputeCommandEncoder() else {
            throw HalationPipelineError.commandEncodingFailed
        }
        pass1.setComputePipelineState(extractPipeline)
        pass1.setTexture(inputTexture, index: 0)
        pass1.setTexture(scratch.linear, index: 1)
        pass1.setTexture(scratch.highlight, index: 2)
        pass1.setBytes(&uniforms, length: MemoryLayout<HalationUniforms>.stride, index: 0)
        pass1.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadsPerGroup)
        pass1.endEncoding()

        // Pass 2: Horizontal Gaussian blur
        guard let pass2 = commandBuffer.makeComputeCommandEncoder() else {
            throw HalationPipelineError.commandEncodingFailed
        }
        pass2.setComputePipelineState(blurHorizontalPipeline)
        pass2.setTexture(scratch.highlight, index: 0)
        pass2.setTexture(scratch.blur, index: 1)
        pass2.setBytes(&uniforms, length: MemoryLayout<HalationUniforms>.stride, index: 0)
        pass2.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadsPerGroup)
        pass2.endEncoding()

        // Pass 3: Vertical Gaussian blur
        guard let pass3 = commandBuffer.makeComputeCommandEncoder() else {
            throw HalationPipelineError.commandEncodingFailed
        }
        pass3.setComputePipelineState(blurVerticalPipeline)
        pass3.setTexture(scratch.blur, index: 0)
        pass3.setTexture(scratch.highlight, index: 1)
        pass3.setBytes(&uniforms, length: MemoryLayout<HalationUniforms>.stride, index: 0)
        pass3.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadsPerGroup)
        pass3.endEncoding()

        // Pass 4: Halation blend + 3D LUT + CA + Grain + Leak + Vignette
        guard let pass4 = commandBuffer.makeComputeCommandEncoder() else {
            throw HalationPipelineError.commandEncodingFailed
        }
        pass4.setComputePipelineState(compositePipeline)
        pass4.setTexture(scratch.linear, index: 0)
        pass4.setTexture(scratch.highlight, index: 1)
        pass4.setTexture(lut, index: 2)
        pass4.setTexture(outputTexture, index: 3)
        pass4.setBytes(&uniforms, length: MemoryLayout<HalationUniforms>.stride, index: 0)
        pass4.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadsPerGroup)
        pass4.endEncoding()
    }

    public func render(
        cgImage: CGImage,
        parameters: RenderParameters,
        date: Date = Date(),
        bundle: Bundle? = nil
    ) throws -> CGImage {
        let width = cgImage.width
        let height = cgImage.height
        let bytesPerRow = width * 4
        var rgbaBytes = [UInt8](repeating: 0, count: height * bytesPerRow)

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let inputCtx = CGContext(
            data: &rgbaBytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw HalationPipelineError.textureAllocationFailed
        }
        inputCtx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        let inputDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        inputDesc.usage = [.shaderRead]
        inputDesc.storageMode = .shared

        let outputDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        outputDesc.usage = [.shaderWrite, .shaderRead]
        outputDesc.storageMode = .shared

        guard let inTex = device.makeTexture(descriptor: inputDesc),
              let outTex = device.makeTexture(descriptor: outputDesc) else {
            throw HalationPipelineError.textureAllocationFailed
        }

        let region = MTLRegionMake2D(0, 0, width, height)
        rgbaBytes.withUnsafeBytes { ptr in
            if let base = ptr.baseAddress {
                inTex.replace(region: region, mipmapLevel: 0, withBytes: base, bytesPerRow: bytesPerRow)
            }
        }

        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            throw HalationPipelineError.commandEncodingFailed
        }
        try encode(inputTexture: inTex, outputTexture: outTex, parameters: parameters, into: commandBuffer, bundle: bundle)
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        var outBytes = [UInt8](repeating: 0, count: height * bytesPerRow)
        outBytes.withUnsafeMutableBytes { ptr in
            if let base = ptr.baseAddress {
                outTex.getBytes(base, bytesPerRow: bytesPerRow, from: region, mipmapLevel: 0)
            }
        }

        guard let outCtx = CGContext(
            data: &outBytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let renderedImage = outCtx.makeImage() else {
            throw HalationPipelineError.textureAllocationFailed
        }

        if parameters.dateStampEnabled {
            return DateStampRenderer.applyingDateStamp(to: renderedImage, date: date) ?? renderedImage
        }
        return renderedImage
    }
}
