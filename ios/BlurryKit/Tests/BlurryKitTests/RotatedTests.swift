import XCTest
@testable import BlurryKit

final class RotatedTests: XCTestCase {
    /// Turning moves every pixel where `back` says it came from.
    func testTurnAndBackAgree() {
        let w = 5, h = 3
        let image = RGBImage(width: w, height: h, pixels: (0..<(w * h)).flatMap { [UInt8($0), 0, 0] })
        for q in 0...3 {
            let turned = Rotated.turn(image, quarters: q)
            for y in 0..<turned.height {
                for x in 0..<turned.width {
                    let b = Rotated.back(Box(x: x, y: y, w: 1, h: 1), quarters: q, width: w, height: h)
                    XCTAssertEqual(Int(turned.pixels[(y * turned.width + x) * 3]), b.y * w + b.x, "\(q) \(x),\(y)")
                }
            }
        }
    }

    func testFourQuartersGiveThePictureBack() {
        let image = RGBImage(width: 4, height: 7, pixels: (0..<(4 * 7 * 3)).map { UInt8($0) })
        XCTAssertEqual((0..<4).reduce(image) { img, _ in Rotated.turn(img, quarters: 1) }, image)
    }

    func testNewDropsWhatIsAlreadyCovered() {
        let base = [Box(x: 0, y: 0, w: 100, h: 100, score: 0.9)]
        let extra = [Box(x: 10, y: 10, w: 90, h: 90, score: 0.95), Box(x: 300, y: 0, w: 50, h: 50, score: 0.9),
                     Box(x: 305, y: 5, w: 50, h: 50, score: 0.88)]
        XCTAssertEqual(Rotated.new(extra, besides: base).map(\.x), [300])
    }

    /// The ISS crew floats in every direction: one face only shows when the
    /// picture is turned. The upright group portrait gains nothing.
    func testTiltedFacesOnTheFixtures() throws {
        let det = try FaceDetector(level: Levels.shared.mostSensitive)
        for (name, expected) in [("iss038_crew.jpg", 1), ("challenger_51l_crew.jpg", 0), ("sts125_crew.jpg", 0)] {
            let rgb = try ImageIn.load(url: Reference.root.appendingPathComponent("tests/fixtures/public/\(name)")).rgb
            let extra = try Rotated.faces(in: rgb, scale: 1, width: rgb.width, height: rgb.height,
                                          besides: try det.detect(rgb)) { try det.detect($0) }
            XCTAssertEqual(extra.count, expected, "\(name): \(extra)")
        }
    }
}
