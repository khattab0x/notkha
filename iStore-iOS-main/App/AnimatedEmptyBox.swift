import SwiftUI


/// صندوق متحرك: الكرة تخرج من داخل الصندوق وتمشي على الخط المنقّط
/// إلى نقطة معيّنة وتتوقف، ثم تختفي وتبدأ من جديد.
struct AnimatedEmptyBox: View {
    /// حجم العرض (التصميم الأصلي 360x400 نقطة، والمقياس 1/3 يعطي ~120x133).
    var scale: CGFloat = 1.0 / 3.0

    /// مدة الدورة الكاملة بالثواني.
    private let cycle: TimeInterval = 3.6

    // MARK: - Geometry (design space)

    private static let origin = CGPoint(x: 410, y: 1090)
    private static func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x - origin.x, y: y - origin.y)
    }
    private static func poly(_ points: [(CGFloat, CGFloat)]) -> Path {
        var p = Path()
        for (i, c) in points.enumerated() {
            let point = pt(c.0, c.1)
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.closeSubpath()
        return p
    }

    private static let backLeftFlap  = poly([(421, 1278), (543, 1191), (593, 1217), (472, 1280)])
    private static let backRightFlap = poly([(641, 1191), (765, 1252), (715, 1280), (593, 1217)])
    private static let floor         = poly([(472, 1280), (593, 1217), (715, 1280), (593, 1343)])
    private static let leftFace      = poly([(471, 1330), (593, 1343), (593, 1477), (471, 1430)])
    private static let rightFace     = poly([(593, 1343), (715, 1330), (715, 1430), (593, 1477)])
    private static let frontLeftFlap  = poly([(421, 1305), (472, 1281), (593, 1343), (543, 1368)])
    private static let frontRightFlap = poly([(593, 1343), (715, 1281), (765, 1305), (641, 1368)])

    /// المسار الذي تمشي عليه الكرة (يبدأ من داخل الصندوق).
    private static let trail: Path = {
        var p = Path()
        p.move(to: pt(593, 1303))
        p.addCurve(to: pt(607, 1219), control1: pt(565, 1290), control2: pt(560, 1235))
        p.addCurve(to: pt(618, 1110), control1: pt(672, 1212), control2: pt(712, 1135))
        return p
    }()

    // MARK: - Colors

    private let flapColor  = Color(red: 0.95, green: 0.95, blue: 0.96)
    private let floorColor = Color(red: 0.79, green: 0.81, blue: 0.86)
    private let leftColor  = Color(red: 0.80, green: 0.82, blue: 0.86)
    private let rightColor = Color(red: 0.90, green: 0.91, blue: 0.93)
    private let dashColor  = Color(white: 0.58)

    // MARK: - Timing

    /// يرجع (تقدّم الكرة 0...1، الشفافية 0...1) حسب الوقت داخل الدورة.
    private func state(at date: Date) -> (progress: CGFloat, opacity: Double) {
        let f = date.timeIntervalSinceReferenceDate
            .truncatingRemainder(dividingBy: cycle) / cycle

        let fadeIn: Double = 0.08      // ظهور
        let travelStart: Double = 0.12 // بداية الحركة
        let travelEnd: Double = 0.62   // نهاية الحركة (وقوف)
        let fadeOutStart: Double = 0.86

        let opacity: Double
        if f < fadeIn { opacity = f / fadeIn }
        else if f > fadeOutStart { opacity = max(0, 1 - (f - fadeOutStart) / (1 - fadeOutStart)) }
        else { opacity = 1 }

        let progress: Double
        if f <= travelStart { progress = 0 }
        else if f >= travelEnd { progress = 1 }
        else {
            let t = (f - travelStart) / (travelEnd - travelStart)
            progress = t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2 // easeInOut
        }
        return (CGFloat(progress), opacity)
    }

    // MARK: - Body

    var body: some View {
        TimelineView(.animation) { context in
            let s = state(at: context.date)
            let p = max(s.progress, 0.001)
            let trimmed = Self.trail.trimmedPath(from: 0, to: p)
            let ball = trimmed.currentPoint ?? Self.pt(593, 1303)

            ZStack(alignment: .topLeading) {
                Self.backLeftFlap.fill(flapColor)
                Self.backRightFlap.fill(flapColor)
                Self.floor.fill(floorColor)
                Self.leftFace.fill(leftColor)
                Self.rightFace.fill(rightColor)

                // الخط المنقّط + الكرة (داخل الصندوق ثم تطلع منه)
                ZStack(alignment: .topLeading) {
                    trimmed.stroke(
                        dashColor,
                        style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [7, 8])
                    )
                    Circle()
                        .fill(Color(white: 0.55))
                        .frame(width: 20, height: 20)
                        .position(x: ball.x + 18, y: ball.y + 5)
                    Circle()
                        .fill(Color(white: 0.92))
                        .frame(width: 26, height: 26)
                        .position(x: ball.x, y: ball.y)
                    Circle()
                        .fill(Color(white: 0.96))
                        .frame(width: 20, height: 20)
                        .position(x: ball.x + 22, y: ball.y - 2)
                }
                .opacity(s.opacity)

                Self.frontLeftFlap.fill(flapColor)
                Self.frontRightFlap.fill(flapColor)
            }
            .frame(width: 360, height: 400, alignment: .topLeading)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: 360 * scale, height: 400 * scale, alignment: .topLeading)
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()
        AnimatedEmptyBox()
    }
}
