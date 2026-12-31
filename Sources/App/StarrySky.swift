import SwiftUI

/// The background: a black sky with small, still stars. Most are barely there, a few shine.
struct StarrySky: View {
    var body: some View {
        Canvas { ctx, area in
            ctx.fill(Path(CGRect(origin: .zero, size: area)), with: .color(.black))
            for s in Self.stars where s.y < area.height {
                ctx.fill(Path(ellipseIn: CGRect(x: s.x, y: s.y, width: s.size, height: s.size)), with: .color(s.color))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 10 per 100 × 100 pt, down to a height no panel reaches.
    private static let stars: [(x: Double, y: Double, size: Double, color: Color)] = (0..<350).map { i in
        func r(_ k: Int) -> Double { NebulaArt.rand(i, 7, k) }
        // How much light (in fully lit pixels): 0.1 for the faintest tenth, 1.8 for the brightest tenth, 11 at most.
        let steps = [0.06, 0.09, 0.12, 0.14, 0.15, 0.16, 0.3, 0.55, 0.9, 1.8, 11], u = r(3) * 10
        let light = steps[Int(u)] + (steps[Int(u) + 1] - steps[Int(u)]) * pow(u - u.rounded(.down), u > 9 ? 3 : 1)
        let size = max(1.2, (light * 1.45).squareRoot()) // in pixels; the faint ones get dimmer, not smaller
        let tint = [Color.white, .white, Color(red: 0.76, green: 0.85, blue: 1), Color(red: 1, green: 0.8, blue: 0.62)][Int(r(4) * 4)]
        return (r(1) * 346, r(2) * 1000, size / 2, tint.opacity(min(0.9, light / (size * size * 0.785))))
    }
}
