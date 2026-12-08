import Foundation
import Metal
import simd

public enum CubeLUTError: Error, Equatable, Sendable {
    case emptyInput
    case missingSize
    case invalidSize(Int)
    case invalidDataCount(expected: Int, actual: Int)
    case malformedLine(String)
}

public struct CubeLUTData: Equatable, Sendable {
    public let title: String?
    public let dimension: Int
    public let domainMin: SIMD3<Float>
    public let domainMax: SIMD3<Float>
    public let values: [SIMD4<Float>]

    public init(
        title: String?,
        dimension: Int,
        domainMin: SIMD3<Float>,
        domainMax: SIMD3<Float>,
        values: [SIMD4<Float>]
    ) {
        self.title = title
        self.dimension = dimension
        self.domainMin = domainMin
        self.domainMax = domainMax
        self.values = values
    }

    public func makeTexture(device: MTLDevice) -> MTLTexture? {
        guard dimension >= 2,
              dimension <= 65,
              values.count == dimension * dimension * dimension else {
            return nil
        }

        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type3D
        descriptor.pixelFormat = .rgba16Float
        descriptor.width = dimension
        descriptor.height = dimension
        descriptor.depth = dimension
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared

        guard let texture = device.makeTexture(descriptor: descriptor) else {
            return nil
        }

        var halfFloats = [UInt16](repeating: 0, count: values.count * 4)
        for index in values.indices {
            let v = values[index]
            let base = index * 4
            halfFloats[base] = Float16(v.x).bitPattern
            halfFloats[base + 1] = Float16(v.y).bitPattern
            halfFloats[base + 2] = Float16(v.z).bitPattern
            halfFloats[base + 3] = Float16(v.w).bitPattern
        }

        let bytesPerRow = dimension * 4 * MemoryLayout<UInt16>.stride
        let bytesPerImage = bytesPerRow * dimension
        let region = MTLRegionMake3D(0, 0, 0, dimension, dimension, dimension)

        halfFloats.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            texture.replace(
                region: region,
                mipmapLevel: 0,
                slice: 0,
                withBytes: baseAddress,
                bytesPerRow: bytesPerRow,
                bytesPerImage: bytesPerImage
            )
        }

        return texture
    }
}

/// Parses Adobe .cube 3D LUT files into GPU-ready 3D texture data.
public enum CubeLUTParser {
    public static func parse(contentsOf url: URL) throws -> CubeLUTData {
        let content = try String(contentsOf: url, encoding: .utf8)
        return try parse(string: content)
    }

    public static func parse(string: String) throws -> CubeLUTData {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw CubeLUTError.emptyInput
        }

        var title: String?
        var dimension: Int?
        var domainMin = SIMD3<Float>(0, 0, 0)
        var domainMax = SIMD3<Float>(1, 1, 1)
        var values: [SIMD4<Float>] = []

        for rawLine in string.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") {
                continue
            }

            let tokens = line.split(whereSeparator: { $0.isWhitespace })
            guard let keyword = tokens.first else { continue }

            if keyword == "TITLE" {
                let rawTitle = line.dropFirst("TITLE".count).trimmingCharacters(in: .whitespaces)
                title = rawTitle.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                continue
            }

            if keyword == "LUT_3D_SIZE" {
                guard tokens.count == 2, let parsed = Int(tokens[1]) else {
                    throw CubeLUTError.malformedLine(line)
                }
                guard parsed >= 2 && parsed <= 65 else {
                    throw CubeLUTError.invalidSize(parsed)
                }
                dimension = parsed
                values.reserveCapacity(parsed * parsed * parsed)
                continue
            }

            if keyword == "DOMAIN_MIN" {
                domainMin = try parseVec3(tokens: tokens, line: line)
                continue
            }

            if keyword == "DOMAIN_MAX" {
                domainMax = try parseVec3(tokens: tokens, line: line)
                continue
            }

            // Reject 1D LUT tables since this parser exclusively constructs 3D LUT textures.
            if keyword == "LUT_1D_SIZE" {
                throw CubeLUTError.malformedLine(line)
            }

            guard tokens.count == 3,
                  let r = Float(tokens[0]),
                  let g = Float(tokens[1]),
                  let b = Float(tokens[2]),
                  r.isFinite, g.isFinite, b.isFinite else {
                throw CubeLUTError.malformedLine(line)
            }

            values.append(SIMD4<Float>(r, g, b, 1.0))
        }

        guard let validDimension = dimension else {
            throw CubeLUTError.missingSize
        }

        let expectedCount = validDimension * validDimension * validDimension
        guard values.count == expectedCount else {
            throw CubeLUTError.invalidDataCount(expected: expectedCount, actual: values.count)
        }

        return CubeLUTData(
            title: title,
            dimension: validDimension,
            domainMin: domainMin,
            domainMax: domainMax,
            values: values
        )
    }

    private static func parseVec3(tokens: [Substring], line: String) throws -> SIMD3<Float> {
        guard tokens.count == 4,
              let x = Float(tokens[1]),
              let y = Float(tokens[2]),
              let z = Float(tokens[3]),
              x.isFinite, y.isFinite, z.isFinite else {
            throw CubeLUTError.malformedLine(line)
        }
        return SIMD3<Float>(x, y, z)
    }
}
