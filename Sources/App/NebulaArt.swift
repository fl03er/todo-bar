import CoreGraphics
import Foundation
import ImageIO

/// The character: the Dumbbell Nebula (M27), cut out of a real photo (tools/bake-nebula.py), as a living cloud.
/// The picture bulges toward the viewer and sways, so it looks solid, and small particles drift outward through it,
/// taking its colours. A tiny software renderer draws it, so the menu bar icon and the SwiftUI views share one drawing.
enum NebulaArt {
    static let credit = "아령성운 M27 · 사진: Adam Block/Steward Observatory/University of Arizona (CC BY-SA 3.0 US)"
    /// Width / height of the picture.
    static let aspect: CGFloat = 924.0 / 784.0

    /// The cut-out scaled to `w` × `h` pixels: premultiplied RGBA, 0...1, top row first. Kept, as only a few sizes are used.
    private static var pictures = [Int: [Float]]()
    private static func picture(_ w: Int, _ h: Int) -> [Float]? {
        if let p = pictures[w << 16 | h] { return p }
        guard let url = Bundle.main.url(forResource: "nebula", withExtension: "png"),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        let p = UnsafeBufferPointer(start: ctx.data!.assumingMemoryBound(to: UInt8.self), count: w * h * 4).map { Float($0) / 255 }
        pictures[w << 16 | h] = p
        return p
    }

    /// The nebula at time `t`, `w` × `h` pixels on a clear background.
    /// `excited`: turns round, pulses, and the particles rush. `asleep`: dim and still.
    static func image(_ w: Int, _ h: Int, t: Double, excited: Bool, asleep: Bool) -> CGImage? {
        guard w > 3, h > 3, let pic = picture(w, h) else { return nil }
        let turn = excited ? Float((t * 4).truncatingRemainder(dividingBy: 2 * .pi)) : 0
        let zoom = excited ? Float(0.90 - 0.08 * abs(sin(t * 9))) : 1
        // Which way the bulge leans. Two unrelated periods, so it never looks like a loop.
        let lean: (x: Float, y: Float) = asleep ? (0, 0) : (Float(0.18 * sin(t * 2 * .pi / 9)), Float(0.11 * sin(t * 2 * .pi / 13 + 1)))
        let W = Float(w), H = Float(h), cx = W * 0.5, cy = H * 0.5, r = W * 0.433 // r: half the nebula's length
        let ct = cos(turn), st = sin(turn)
        let ax = Float(cos(32 * Double.pi / 180)), ay = Float(sin(32 * Double.pi / 180)) // the long axis, as in the photo

        /// Height of the bulge at a point of the picture (offset from the centre, in units of r): 1 in the middle, 0 at the edge.
        func height(_ x: Float, _ y: Float) -> Float {
            let u = x * ax - y * ay, v = (x * ay + y * ax) / 0.74
            return max(0, 1 - u * u - v * v)
        }

        var light = [Float](repeating: 0, count: w * h * 4)
        pic.withUnsafeBufferPointer { pic in light.withUnsafeMutableBufferPointer { out in
            // Picture: for every pixel, where in the photo it looks. Catmull-Rom sampling keeps it crisp while it moves.
            func weights(_ f: Float) -> (Float, Float, Float, Float) {
                (((-0.5 * f + 1) * f - 0.5) * f, (1.5 * f - 2.5) * f * f + 1, ((-1.5 * f + 2) * f + 0.5) * f, (0.5 * f - 0.5) * f * f)
            }
            for y in 0..<h { for x in 0..<w {
                let dx = (Float(x) + 0.5 - cx) / zoom, dy = (Float(y) + 0.5 - cy) / zoom
                var px = dx * ct + dy * st, py = -dx * st + dy * ct
                let z = height(px / r, py / r) * r
                px += cx - lean.x * z - 0.5; py += cy - lean.y * z - 0.5
                let x0 = Int(px.rounded(.down)), y0 = Int(py.rounded(.down))
                if x0 < -1 || y0 < -1 || x0 > w || y0 > h { continue }
                let a = weights(px - Float(x0)), b = weights(py - Float(y0)), wx = [a.0, a.1, a.2, a.3], wy = [b.0, b.1, b.2, b.3]
                var s = SIMD4<Float>.zero
                for j in 0..<4 { let yy = y0 - 1 + j; if yy < 0 || yy >= h { continue }
                    for i in 0..<4 { let xx = x0 - 1 + i; if xx < 0 || xx >= w { continue }
                        let k = (yy * w + xx) * 4
                        s += SIMD4(pic[k], pic[k + 1], pic[k + 2], pic[k + 3]) * (wx[i] * wy[j])
                    } }
                let o = (y * w + x) * 4
                for c in 0..<4 { out[o + c] = max(0, s[c]) }
            } }

            // Particles: each is born somewhere in the nebula, drifts outward while curling a little, and fades away.
            // One in three starts near the edge and flies out of it.
            let flow = excited ? t * 5 : asleep ? 0 : t
            for n in 0..<Int(W * H * 0.05) {
                let life = 4 + 5 * rand(n, 0, 0), age = flow / life + rand(n, 0, 1), lap = Int(age.rounded(.down)), f = Float(age - Double(lap))
                let leaves = n % 3 == 0 && !asleep, q = Float(rand(n, lap, 2))
                let from = leaves ? 0.78 + 0.16 * q : q.squareRoot() * 0.84, d = from + (leaves ? 0.45 : 0.28) * f * (1.6 - 0.6 * f)
                let angle = Float(rand(n, lap, 3)) * 2 * .pi + 0.5 * f
                let long = cos(angle), short = sin(angle) * 0.78
                func spot(_ d: Float) -> (x: Float, y: Float) { (d * (long * ax + short * ay), d * (short * ax - long * ay)) } // units of r
                let (x, y) = spot(d), home = spot(min(d, 0.86)) // outside, it keeps the colour of the edge it came from
                let k = (min(h - 1, max(0, Int(cy + home.y * r))) * w + min(w - 1, max(0, Int(cx + home.x * r)))) * 4
                let top = max(pic[k], pic[k + 1], pic[k + 2], 0.05), white = d > 0.9 ? Float(0.25) : 0.55
                // Its own depth, a bit off the surface: near ones slide more than the picture, far ones less.
                let z = height(x, y) * Float(0.6 + 1.0 * rand(n, lap, 4))
                let qx = (x + lean.x * z) * r * zoom, qy = (y + lean.y * z) * r * zoom
                let px = cx + qx * ct - qy * st - 0.5, py = cy + qx * st + qy * ct - 0.5
                let x0 = Int(px.rounded(.down)), y0 = Int(py.rounded(.down))
                if x0 < 0 || y0 < 0 || x0 >= w - 1 || y0 >= h - 1 { continue }
                // Fade in and out over its life, and before it would cross the border of the drawing.
                let room = min(px, py, W - 2 - px, H - 2 - py) / (H * 0.08)
                let fade = sin(f * .pi) * min(1, max(0, room)), glow = fade * (0.25 + 0.75 * Float(pow(rand(n, lap, 5), leaves ? 1.5 : 3)))
                let fx = px - Float(x0), fy = py - Float(y0)
                for (i, share) in [(1 - fx) * (1 - fy), fx * (1 - fy), (1 - fx) * fy, fx * fy].enumerated() { // over 4 pixels: glides, never flickers
                    let o = ((y0 + i / 2) * w + x0 + i % 2) * 4
                    for c in 0..<3 { out[o + c] += (white + (1 - white) * pic[k + c] / top) * glow * share }
                    out[o + 3] = min(1, out[o + 3] + glow * share)
                }
            }
        } }

        let dim: [Float] = asleep ? [0.44, 0.38, 0.52, 0.75] : [1, 1, 1, 1]
        let bytes = light.enumerated().map { i, v in UInt8(min(v * dim[i % 4], light[i | 3] * dim[3], dim[3]) * 255) } // premultiplied: never above alpha
        guard let data = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Stable pseudo-random 0..<1 for particle `n` on its `lap`-th life.
    static func rand(_ n: Int, _ lap: Int, _ salt: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: n &* 73_856_093 ^ lap &* 19_349_663 ^ salt &* 83_492_791) &+ 0x9E37_79B9_7F4A_7C15
        x = (x ^ x >> 30) &* 0xBF58_476D_1CE4_E5B9
        x = (x ^ x >> 27) &* 0x94D0_49BB_1331_11EB
        return Double((x ^ x >> 31) >> 11) / Double(1 << 53)
    }
}
