import Foundation

/// YuNet misses faces that lie on their side or upside down. For photos the
/// detector also looks at the picture turned by a quarter, a half and three
/// quarters, on a reduced copy, and only what it is sure of is added.
///
/// The threshold comes from the public fixtures: at 0.85 the two tilted faces
/// of the ISS crew are found (0.93 and 0.90) and nothing that is not a face;
/// below 0.79 helmets and hands start to come in.
public enum Rotated {
    public static let minimumScore = 0.85
    /// Longest side of the copy that is turned.
    public static let maxSide = 1600

    /// The picture turned clockwise by `quarters` x 90 degrees.
    public static func turn(_ image: RGBImage, quarters: Int) -> RGBImage {
        let q = ((quarters % 4) + 4) % 4
        guard q != 0 else { return image }
        let w = image.width, h = image.height
        let nw = q == 2 ? w : h, nh = q == 2 ? h : w
        var out = [UInt8](repeating: 0, count: w * h * 3)
        image.pixels.withUnsafeBufferPointer { src in
            out.withUnsafeMutableBufferPointer { dst in
                for y in 0..<h {
                    for x in 0..<w {
                        let nx: Int, ny: Int
                        switch q {
                        case 1: (nx, ny) = (h - 1 - y, x)
                        case 2: (nx, ny) = (w - 1 - x, h - 1 - y)
                        default: (nx, ny) = (y, w - 1 - x)
                        }
                        let s = (y * w + x) * 3, d = (ny * nw + nx) * 3
                        dst[d] = src[s]; dst[d + 1] = src[s + 1]; dst[d + 2] = src[s + 2]
                    }
                }
            }
        }
        return RGBImage(width: nw, height: nh, pixels: out)
    }

    /// A box found on the turned picture, in the coordinates of the picture
    /// before turning (`width` x `height`).
    public static func back(_ b: Box, quarters: Int, width: Int, height: Int) -> Box {
        switch ((quarters % 4) + 4) % 4 {
        case 1: Box(x: b.y, y: height - b.x - b.w, w: b.h, h: b.w, score: b.score, source: b.source)
        case 2: Box(x: width - b.x - b.w, y: height - b.y - b.h, w: b.w, h: b.h, score: b.score, source: b.source)
        case 3: Box(x: width - b.y - b.h, y: b.x, w: b.h, h: b.w, score: b.score, source: b.source)
        default: b
        }
    }

    /// The boxes of `extra` that no box in `base` (or a surer one in `extra`)
    /// already covers.
    public static func new(_ extra: [Box], besides base: [Box]) -> [Box] {
        var out: [Box] = []
        for b in extra.sorted(by: { ($0.score ?? 0) > ($1.score ?? 0) }) {
            if (base + out).allSatisfy({ !same($0, b) }) { out.append(b) }
        }
        return out
    }

    private static func same(_ a: Box, _ b: Box) -> Bool {
        let ix = max(0, min(a.x + a.w, b.x + b.w) - max(a.x, b.x))
        let iy = max(0, min(a.y + a.h, b.y + b.h) - max(a.y, b.y))
        let smaller = min(a.w * a.h, b.w * b.h)
        return a.iou(b) >= 0.3 || Double(ix * iy) >= 0.5 * Double(max(1, smaller))
    }

    /// Faces in `picture` that only show when it is turned. `picture` is a copy
    /// scaled by `scale`; the boxes come back in the original's pixels.
    public static func faces(in picture: RGBImage, scale: Double, width: Int, height: Int, besides base: [Box],
                             detect: (RGBImage) throws -> [Box]) rethrows -> [Box] {
        var extra: [Box] = []
        for q in 1...3 {
            for found in try detect(turn(picture, quarters: q)) where (found.score ?? 0) >= minimumScore {
                let b = back(found, quarters: q, width: picture.width, height: picture.height)
                let x = max(0, Int(Double(b.x) / scale)), y = max(0, Int(Double(b.y) / scale))
                let w = min(width - x, Int((Double(b.w) / scale).rounded(.up)))
                let h = min(height - y, Int((Double(b.h) / scale).rounded(.up)))
                if w > 0, h > 0 { extra.append(Box(x: x, y: y, w: w, h: h, score: b.score)) }
            }
        }
        return new(extra, besides: base)
    }
}
