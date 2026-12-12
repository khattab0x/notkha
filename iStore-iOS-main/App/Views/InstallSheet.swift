import SwiftUI
import UIKit

/// What the glass install card shows.
struct InstallSheetState {
    enum Phase: Equatable {
        case ready, installing, done
    }

    var title: String
    var version: String
    var bundleId: String
    var icon: UIImage?
    var phase: Phase = .ready
    var progress: Double = 0
}

/// Bottom glass card: app info + round counter that turns into "Open" at 100%.
struct InstallSheetOverlay: View {
    @EnvironmentObject private var installer: InstallController
    @AppStorage("app.language") private var languageCode = AppLanguage.arabic.rawValue
    @State private var dragOffset: CGFloat = 0

    private let ringGradient = LinearGradient(
        colors: [Color(hex: "FF3B7A"), Color(hex: "FF6236")],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    var body: some View {
        ZStack(alignment: .bottom) {
            if let state = installer.sheet {
                Color.black.opacity(0.45)
                    .onTapGesture { installer.dismissSheet() }
                    .transition(.opacity)
                card(state)
                    .offset(y: dragOffset)
                    .gesture(
                        DragGesture()
                            .onChanged { dragOffset = max(0, $0.translation.height) }
                            .onEnded { value in
                                if value.translation.height > 70 { installer.dismissSheet() }
                                withAnimation(.spring()) { dragOffset = 0 }
                            }
                    )
                    .transition(.move(edge: .bottom))
            }
        }
        .ignoresSafeArea()
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: installer.sheet != nil)
        .environment(\.layoutDirection, .leftToRight)
        .environment(\.colorScheme, .dark)
    }

    private func card(_ state: InstallSheetState) -> some View {
        let shape = RoundedRectangle(cornerRadius: 46, style: .continuous)
        return HStack(spacing: 16) {
            ring(state)
            info(state)
        }
        .padding(.leading, 26)
        .padding(.trailing, 28)
        .padding(.top, 40)
        .frame(maxWidth: 420)
        .frame(height: 202, alignment: .top)
        .modifier(InstallGlass(shape: shape))
        .overlay(alignment: .top) {
            Capsule()
                .fill(Color.white.opacity(0.35))
                .frame(width: 52, height: 4)
                .padding(.top, 5)
        }
        .contentShape(shape)
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    private func ring(_ state: InstallSheetState) -> some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.06), lineWidth: 6)
            Circle()
                .trim(from: 0, to: min(max(state.progress, 0), 1))
                .stroke(ringGradient, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(90))
                .shadow(color: Color(hex: "FF3B7A").opacity(0.55), radius: 9)
            if state.phase == .done {
                Text(text("Open", "فتح"))
                    .font(.system(size: 19, weight: .bold))
            } else {
                Text("\(Int(state.progress * 100))%")
                    .font(.system(size: 20, weight: .bold).monospacedDigit())
            }
        }
        .foregroundColor(.white)
        .frame(width: 76, height: 76)
        .contentShape(Circle())
        .onTapGesture {
            guard state.phase == .done else { return }
            open(state.bundleId)
            installer.dismissSheet()
        }
    }

    private func info(_ state: InstallSheetState) -> some View {
        let status: (String, String)
        switch state.phase {
        case .ready:
            status = (text("Ready to install", "جاهز للتثبيت"), "gift")
        case .installing:
            status = (text("Installing…", "جاري التثبيت..."), "square.and.arrow.down")
        case .done:
            status = (text("Installed", "اكتمل التثبيت"), "checkmark.square")
        }

        return HStack(spacing: 16) {
            Group {
                if let icon = state.icon {
                    Image(uiImage: icon).resizable().scaledToFill()
                } else {
                    Image(systemName: "app.fill").resizable().foregroundColor(.gray)
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(state.title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(state.version)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.45))
                HStack(spacing: 6) {
                    Image(systemName: status.1)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Color(hex: "FF4D55"))
                    Text(status.0)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.5))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .frame(height: 91)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
        )
    }

    private func text(_ en: String, _ ar: String) -> String {
        AppLanguage.pick(languageCode, en: en, ar: ar)
    }

    /// Opens the installed app by bundle ID (private API, sideloaded builds).
    private func open(_ bundleID: String) {
        guard let type = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type,
              let workspace = type.perform(NSSelectorFromString("defaultWorkspace"))?
                .takeUnretainedValue() as? NSObject else { return }
        let selector = NSSelectorFromString("openApplicationWithBundleID:")
        guard workspace.responds(to: selector) else { return }
        _ = workspace.perform(selector, with: bundleID)
    }
}

private struct InstallGlass: ViewModifier {
    let shape: RoundedRectangle

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(Color.white.opacity(0.14), lineWidth: 1))
        }
    }
}
