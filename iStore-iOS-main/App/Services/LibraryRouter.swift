import SwiftUI

/// Opens / closes the full-screen Library (the signing hub). Any screen can
/// set `isPresented`; `ContentView` (mounted once at the root) presents it.
@MainActor
final class LibraryRouter: ObservableObject {
    @Published var isPresented = false
    /// Settings opens the same way as the Library: full-screen above the
    /// tab pages while the root tab bar stays visible underneath.
    @Published var isSettingsPresented = false
}
