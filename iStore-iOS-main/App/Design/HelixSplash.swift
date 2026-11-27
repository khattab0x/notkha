import SwiftUI

struct HelixSplash: View {
    var onFinish: () -> Void

    @State private var start = Date()
    private let duration: Double = 3.0
    private let particles = Particle.make(count: 180)

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TimelineView(.animation) { tl in
                Canvas { ctx, size in
                    let time = tl.date.timeIntervalSince(start)

                    let raw = min(max((time - 0.8) / 1.6, 0), 1)
                    let p = raw * raw * (3 - 2 * raw)

                    let radius  = lerp(55, 16, p)
                    let turns   = lerp(1.6, 3.2, p)
                    let scatter = lerp(26, 0, p)
                    let spin    = time * lerp(2.2, 3.0, p)
                    let height  = size.height * 0.22
                    let center  = CGPoint(x: size.width / 2, y: size.height / 2)

                    for pt in particles {
                        let a = pt.t * turns * 2 * .pi + pt.strand * .pi + spin
                        let depth = (sin(a) + 1) / 2

                        let wobble = sin(time * 3 + pt.jz * 10) * 3 * (1 - p)
                        let x = center.x + cos(a) * radius + pt.jx * scatter + wobble
                        let y = center.y + (pt.t - 0.5) * height + pt.jy * scatter

                        let s = pt.size * lerp(1, 0.6, p) * (0.6 + 0.6 * depth)
                        let rect = CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s)

                        ctx.opacity = 0.35 + 0.65 * depth
                        ctx.fill(Path(ellipseIn: rect),
                                 with: .color(Color(red: 0.0, green: 0.48, blue: 1.0)))
                    }
                }
            }
            .ignoresSafeArea()
        }
        .onAppear { start = Date() }
        .task {
            try? await Task.sleep(for: .seconds(duration))
            onFinish()
        }
    }

    private func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
}

struct Particle {
    let t: Double
    let strand: Double
    let size: Double
    let jx: Double, jy: Double, jz: Double

    static func make(count: Int) -> [Particle] {
        var g = SeededRNG(seed: 7)
        return (0..<count).map { i in
            Particle(
                t: Double(i / 2) / Double(count / 2),
                strand: Double(i % 2),
                size: .random(in: 2...8, using: &g),
                jx: .random(in: -1...1, using: &g),
                jy: .random(in: -1...1, using: &g),
                jz: .random(in: 0...1, using: &g)
            )
        }
    }
}

struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed &+ 0x9E3779B97F4A7C15
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
