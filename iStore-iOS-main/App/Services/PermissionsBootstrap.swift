import UIKit
import UserNotifications

/// Asks iOS once for the notification permission, so the app shows up with
/// "Notifications" in Settings > Ksign. Photos access is NOT requested here.
enum PermissionsBootstrap {
    private static let doneKey = "permissions.bootstrap.done"

    @MainActor
    static func runOnce() async {
        guard !UserDefaults.standard.bool(forKey: doneKey) else { return }
        UserDefaults.standard.set(true, forKey: doneKey)

        // Let the splash screen finish before showing the system prompt.
        try? await Task.sleep(nanoseconds: 2_500_000_000)

        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])
    }
}
