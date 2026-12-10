import SwiftUI

/// Shows a short introduction once, on first launch.
struct WelcomeGate: ViewModifier {
    @AppStorage("app.welcome.seen") private var seen = false

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: Binding(get: { !seen }, set: { seen = !$0 })) {
            WelcomeView { seen = true }
                .environment(\.layoutDirection, .rightToLeft)
        }
    }
}

private struct WelcomeView: View {
    let onStart: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            WritingWelcome()
            Spacer()

            VStack(spacing: 12) {
                Text("مرحباً بك في Ksign")
                    .font(.title.bold())
                Text("مكان واحد لكل تطبيقاتك")
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)

            Spacer()

            Button(action: onStart) {
                Text("ابدأ")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(Color(red: 0.20, green: 0.23, blue: 0.30),
                                in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .padding(24)
        .background(Color(.systemBackground))
    }
}

/// "Welcome" in a handwriting font, revealed as if it is being written.
private struct WritingWelcome: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0

    var body: some View {
        Text("Welcome")
            .font(.custom("SnellRoundhand-Bold", size: 76))
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .foregroundStyle(
                LinearGradient(colors: [.teal, .green, .yellow, .orange, .pink, .purple, .blue],
                               startPoint: .leading, endPoint: .trailing)
            )
            .mask(alignment: .leading) {
                GeometryReader { geo in
                    Rectangle().frame(width: geo.size.width * progress)
                }
            }
            // English is written left to right, even in an Arabic layout.
            .environment(\.layoutDirection, .leftToRight)
            .task {
                if reduceMotion {
                    progress = 1
                    return
                }
                // Write, hold, then write again.
                while !Task.isCancelled {
                    progress = 0
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    withAnimation(.easeInOut(duration: 2.4)) { progress = 1 }
                    try? await Task.sleep(nanoseconds: 4_500_000_000)
                }
            }
    }
}
