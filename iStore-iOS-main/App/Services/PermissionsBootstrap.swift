import Photos
import UIKit
import UserNotifications

/// Asks iOS once for the permissions that make the app appear in
/// Settings > Ksign (Photos and Notifications). iOS only lists a permission
/// there after the app has requested it at least once.
enum PermissionsBootstrap {
    private static let doneKey = "permissions.bootstrap.done"

    @MainActor
    static func runOnce() async {
        guard !UserDefaults.standard.bool(forKey: doneKey) else { return }
        UserDefaults.standard.set(true, forKey: doneKey)

        // Let the splash screen finish before showing system prompts.
        try? await Task.sleep(nanoseconds: 2_500_000_000)

        _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])
    }
}
