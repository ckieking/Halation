import CoreGraphics
import Foundation
import Metal
import simd

public enum HalationPipelineError: Error, Sendable {
    case metalUnavailable
    case libraryLoadFailed
    case pipelineCreationFailed(String)
    case lutLoadFailed(String, Error?)
    case invalidDimensions
    case dimensionMismatch
    case textureAllocationFailed
    case commandEncodingFailed
    case commandExecutionFailed(Error?)
}

/// Thread-safe Metal compute pipeline shared by live viewfinder preview and full-resolution capture.
/// Expects non-`_srgb` normalized RGBA/BGRA textures because sRGB <-> Linear conversion is handled explicitly.
public final class HalationRenderPipeline: @unchecked Sendable {
    private struct CachedLUT {
        let texture: MTLTexture
        let domainMin: SIMD3<Float>
        let domainMax: SIMD3<Float>
    }

    private struct TextureKey: Hashable {
        let width: Int
        let height: Int
    }

    private struct ScratchSet: @unchecked Sendable {
        let key: TextureKey
        let linear: MTLTexture
        let highlight: MTLTexture
        let quarterA: MTLTexture
        let quarterB: MTLTexture
    }

    public let device: MTLDevice
    public let commandQueue: MTLCommandQueue

    private let extractPipeline: MTLComputePipelineState
    private let downsamplePipeline: MTLComputePipelineState
    private let blurHorizontalPipeline: MTLComputePipelineState
    private let blurVerticalPipeline: MTLComputePipelineState
    private let compositePipeline: MTLComputePipelineState

    private let lock = NSLock()
    private var lutCache: [FilmStockID: CachedLUT] = [:]
    private var scratchPool: [TextureKey: [ScratchSet]] = [:]

    static var resourceBundle: Bundle {
        #if SWIFT_PACKAGE
        return Bundle.module
        #else
        return Bundle(for: HalationRenderPipeline.self)
        #endif
    }

    public init(device: MTLDevice? = MTLCreateSystemDefaultDevice()) throws {
        guard let device, let queue = device.makeCommandQueue() else {
            throw HalationPipelineError.metalUnavailable
        }
        self.device = device
        self.commandQueue = queue

        let library: MTLLibrary
        #if SWIFT_PACKAGE
        if let shaderURL = Bundle.module.url(forResource: "HalationShaders", withExtension: "metal"),
           let source = try? String(contentsOf: shaderURL, encoding: .utf8) {
            library = try device.makeLibrary(source: source, options: nil)
        } else if let defaultLib = device.makeDefaultLibrary() {
            library = defaultLib
        } else {
            throw HalationPipelineError.libraryLoadFailed
        }
        #else
        if let bundleLib = try? device.makeDefaultLibrary(bundle: Bundle(for: HalationRenderPipeline.self)) {
            library = bundleLib
        } else if let defaultLib = device.makeDefaultLibrary() {
            library = defaultLib
        } else {
            throw HalationPipelineError.libraryLoadFailed
        }
        #endif

        self.extractPipeline = try Self.makeComputePipeline(device: device, library: library, functionName: "halationExtractKernel")
        self.downsamplePipeline = try Self.makeComputePipeline(device: device, library: library, functionName: "downsampleQuarterKernel")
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
        _ = try cachedLUT(for: stock, bundle: bundle)
    }

    private func cachedLUT(for stock: FilmStock, bundle: Bundle? = nil) throws -> CachedLUT {
        if let existing = lock.withLock({ lutCache[stock.id] }) {
            return existing
        }

        let searchBundles = [bundle, Self.resourceBundle, Bundle(for: HalationRenderPipeline.self), Bundle.main].compactMap { $0 }
        var foundURL: URL?
        for candidateBundle in searchBundles {
            if let url = candidateBundle.url(forResource: stock.lutResourceName, withExtension: "cube") {
                foundURL = url
                break
            }
        }

        guard let lutURL = foundURL else {
            throw HalationPipelineError.lutLoadFailed(stock.lutResourceName, nil)
        }

        let parsed: CubeLUTData
        do {
            parsed = try CubeLUTParser.parse(contentsOf: lutURL)
        } catch {
            throw HalationPipelineError.lutLoadFailed(stock.lutResourceName, error)
        }

        guard let texture = parsed.makeTexture(device: device) else {
            throw HalationPipelineError.textureAllocationFailed
        }

        let entry = CachedLUT(texture: texture, domainMin: parsed.domainMin, domainMax: parsed.domainMax)
        lock.withLock {
            lutCache[stock.id] = entry
        }
        return entry
    }

    private func checkoutScratchSet(width: Int, height: Int) throws -> ScratchSet {
        let key = TextureKey(width: width, height: height)
        if let recycled = lock.withLock({ () -> ScratchSet? in
            var list = scratchPool[key] ?? []
            let popped = list.popLast()
            scratchPool[key] = list
            return popped
        }) {
            return recycled
        }

        let fullDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: width,
            height: height,
            mipmapped: false
        )
        fullDesc.usage = [.shaderRead, .shaderWrite]
        fullDesc.storageMode = .private

        let quarterW = max(1, (width + 3) / 4)
        let quarterH = max(1, (height + 3) / 4)
        let quarterDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: quarterW,
            height: quarterH,
            mipmapped: false
        )
        quarterDesc.usage = [.shaderRead, .shaderWrite]
        quarterDesc.storageMode = .private

        guard let linear = device.makeTexture(descriptor: fullDesc),
              let highlight = device.makeTexture(descriptor: fullDesc),
              let quarterA = device.makeTexture(descriptor: quarterDesc),
              let quarterB = device.makeTexture(descriptor: quarterDesc) else {
            throw HalationPipelineError.textureAllocationFailed
        }

        return ScratchSet(key: key, linear: linear, highlight: highlight, quarterA: quarterA, quarterB: quarterB)
    }

    private func returnScratchSet(_ set: ScratchSet) {
        lock.withLock {
            var list = scratchPool[set.key] ?? []
            if list.count < 3 {
                list.append(set)
                scratchPool[set.key] = list
            }
        }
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
        guard width > 0, height > 0 else {
            throw HalationPipelineError.invalidDimensions
        }
        guard width == outputTexture.width, height == outputTexture.height else {
            throw HalationPipelineError.dimensionMismatch
        }

        let lut = try cachedLUT(for: parameters.filmStock, bundle: bundle)
        let scratch = try checkoutScratchSet(width: width, height: height)

        var shouldReturnOnError = true
        defer {
            if shouldReturnOnError {
                returnScratchSet(scratch)
            }
        }

        var uniforms = HalationUniforms(
            parameters: parameters,
            imageWidth: width,
            imageHeight: height,
            lutDomainMin: lut.domainMin,
            lutDomainMax: lut.domainMax
        )

        let threadsPerGroup = MTLSize(width: 16, height: 16, depth: 1)
        let fullGroups = MTLSize(
            width: (width + 15) / 16,
            height: (height + 15) / 16,
            depth: 1
        )
        let quarterGroups = MTLSize(
            width: (scratch.quarterA.width + 15) / 16,
            height: (scratch.quarterA.height + 15) / 16,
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
        pass1.dispatchThreadgroups(fullGroups, threadsPerThreadgroup: threadsPerGroup)
        pass1.endEncoding()

        // Pass 2: Downsample highlights to 1/4 resolution
        guard let pass2 = commandBuffer.makeComputeCommandEncoder() else {
            throw HalationPipelineError.commandEncodingFailed
        }
        pass2.setComputePipelineState(downsamplePipeline)
        pass2.setTexture(scratch.highlight, index: 0)
        pass2.setTexture(scratch.quarterA, index: 1)
        pass2.dispatchThreadgroups(quarterGroups, threadsPerThreadgroup: threadsPerGroup)
        pass2.endEncoding()

        // Pass 3: Horizontal Gaussian blur at 1/4 resolution
        guard let pass3 = commandBuffer.makeComputeCommandEncoder() else {
            throw HalationPipelineError.commandEncodingFailed
        }
        pass3.setComputePipelineState(blurHorizontalPipeline)
        pass3.setTexture(scratch.quarterA, index: 0)
        pass3.setTexture(scratch.quarterB, index: 1)
        pass3.setBytes(&uniforms, length: MemoryLayout<HalationUniforms>.stride, index: 0)
        pass3.dispatchThreadgroups(quarterGroups, threadsPerThreadgroup: threadsPerGroup)
        pass3.endEncoding()

        // Pass 4: Vertical Gaussian blur at 1/4 resolution
        guard let pass4 = commandBuffer.makeComputeCommandEncoder() else {
            throw HalationPipelineError.commandEncodingFailed
        }
        pass4.setComputePipelineState(blurVerticalPipeline)
        pass4.setTexture(scratch.quarterB, index: 0)
        pass4.setTexture(scratch.quarterA, index: 1)
        pass4.setBytes(&uniforms, length: MemoryLayout<HalationUniforms>.stride, index: 0)
        pass4.dispatchThreadgroups(quarterGroups, threadsPerThreadgroup: threadsPerGroup)
        pass4.endEncoding()

        // Pass 5: Halation blend + 3D LUT + CA + Grain + Leak + Vignette
        guard let pass5 = commandBuffer.makeComputeCommandEncoder() else {
            throw HalationPipelineError.commandEncodingFailed
        }
        pass5.setComputePipelineState(compositePipeline)
        pass5.setTexture(scratch.linear, index: 0)
        pass5.setTexture(scratch.quarterA, index: 1)
        pass5.setTexture(lut.texture, index: 2)
        pass5.setTexture(outputTexture, index: 3)
        pass5.setBytes(&uniforms, length: MemoryLayout<HalationUniforms>.stride, index: 0)
        pass5.dispatchThreadgroups(fullGroups, threadsPerThreadgroup: threadsPerGroup)
        pass5.endEncoding()

        shouldReturnOnError = false
        commandBuffer.addCompletedHandler { [weak self] _ in
            self?.returnScratchSet(scratch)
        }
    }

    public func render(
        cgImage: CGImage,
        parameters: RenderParameters,
        date: Date = Date(),
        bundle: Bundle? = nil
    ) throws -> CGImage {
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else {
            throw HalationPipelineError.invalidDimensions
        }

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

        guard commandBuffer.status == .completed else {
            throw HalationPipelineError.commandExecutionFailed(commandBuffer.error)
        }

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
