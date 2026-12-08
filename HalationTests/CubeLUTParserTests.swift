import Foundation
import Testing
#if canImport(Halation)
@testable import Halation
#else
@testable import HalationFilterEngine
#endif

@Suite("CubeLUTParser")
struct CubeLUTParserTests {
    @Test("Parses valid 2x2x2 cube LUT with comments and metadata")
    func parseValidCube() throws {
        let cubeText = """
        # Sample LUT
        TITLE "Test Identity"
        LUT_3D_SIZE 2
        DOMAIN_MIN 0.0 0.0 0.0
        DOMAIN_MAX 1.0 1.0 1.0

        0.0 0.0 0.0
        1.0 0.0 0.0
        0.0 1.0 0.0
        1.0 1.0 0.0
        0.0 0.0 1.0
        1.0 0.0 1.0
        0.0 1.0 1.0
        1.0 1.0 1.0
        """

        let parsed = try CubeLUTParser.parse(string: cubeText)
        #expect(parsed.title == "Test Identity")
        #expect(parsed.dimension == 2)
        #expect(parsed.values.count == 8)
        #expect(parsed.values[1].x == 1.0)
        #expect(parsed.values[1].y == 0.0)
    }

    @Test("Throws invalidDataCount when triplet count mismatches LUT_3D_SIZE")
    func parseMismatchedCount() {
        let badText = """
        LUT_3D_SIZE 2
        0.0 0.0 0.0
        1.0 1.0 1.0
        """
        #expect(throws: CubeLUTError.invalidDataCount(expected: 8, actual: 2)) {
            _ = try CubeLUTParser.parse(string: badText)
        }
    }

    @Test("Throws missingSize when LUT_3D_SIZE is omitted")
    func parseMissingSize() {
        let noSize = "0.0 0.0 0.0"
        #expect(throws: CubeLUTError.missingSize) {
            _ = try CubeLUTParser.parse(string: noSize)
        }
    }

    @Test("All bundled film stock .cube resources parse cleanly")
    func bundledFilmLUTsExistAndParse() throws {
        let bundle = HalationRenderPipeline.resourceBundle
        for stock in FilmStock.allStocks {
            let url = try #require(bundle.url(forResource: stock.lutResourceName, withExtension: "cube"))
            let lut = try CubeLUTParser.parse(contentsOf: url)
            #expect(lut.dimension == 17)
            #expect(lut.values.count == 17 * 17 * 17)
        }
    }
}
