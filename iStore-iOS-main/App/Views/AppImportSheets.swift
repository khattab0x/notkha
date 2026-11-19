import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers

struct URLImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTheme) private var T

    @Binding var urlText: String
    let isLoading: Bool
    let importAction: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("IPA URL")
                        .font(T.sans(14, .semibold))
                        .foregroundColor(T.ink)
                    TextField("https://…", text: $urlText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .submitLabel(.done)
                        .padding(.horizontal, 14)
                        .frame(height: 50)
                        .glassSurface(.button, cornerRadius: 15)
                        .overlay {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(T.rule, lineWidth: AppStroke.hairline)
                        }
                }

                Button(action: importAction) {
                    HStack(spacing: 8) {
                        if isLoading {
                            ProgressView().tint(T.ink)
                        } else {
                            Image(systemName: "arrow.down.circle.fill")
                        }
                        Text(isLoading ? "Downloading…" : "Import")
                            .font(T.sans(15, .semibold))
                    }
                    .foregroundColor(T.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .glassSurface(.button, cornerRadius: 16)
                }
                .buttonStyle(GlassTactileButtonStyle())
                .disabled(isLoading || urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Spacer()
            }
            .padding(20)
            .background { ForgeBackdrop() }
            .navigationTitle("Import URL")
            .navigationBarTitleDisplayMode(.inline)
        }
        .floatingGlassBackButton(action: { dismiss() })
        .presentationDetents([.height(260)])
        .presentationDragIndicator(.visible)
        .onChange(of: isLoading) { nowLoading in
            if !nowLoading {
                dismiss()
            }
        }
    }
}

struct AppEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTheme) private var T

    @Binding var appName: String
    @Binding var bundleID: String
    @Binding var version: String
    @Binding var password: String
    let hasSavedPassword: Bool
    let certificateName: String?
    let profileName: String?
    let preflightState: IPAPreflightState
    let isSigning: Bool
    let canSign: Bool
    let dylibURLs: [URL]
    let iconURL: URL?
    let shareURL: URL?
    @Binding var removeExtensions: Bool
    @Binding var enableDocuments: Bool
    let onChooseIcon: (URL) -> Void
    let onChoosePhoto: (PhotosPickerItem?) -> Void
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showIconDocumentPicker = false
    @State private var showDylibFileImporter = false
    @State private var showDylibError = false
    @AppStorage("app.language") private var languageCode = AppLanguage.english.rawValue
    @State private var showShareSheet = false
    @State private var showShareError = false
    let onChooseCertificate: () -> Void
    let onChooseProfile: () -> Void
    let onChooseDylibs: ([URL]) -> Void
    let onRemoveDylib: () -> Void
    let onSignOnly: () -> Void
    let onSign: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    iconButton
                    editFields
                    passwordField
                    toolsSection
                    signButton
                }
                .padding(.top, 18)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .alert("Invalid file", isPresented: $showDylibError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Choose a file that ends with .dylib")
            }
            .background { ForgeBackdrop() }
            .navigationTitle(appName.isEmpty ? "Application" : appName)
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(isPresented: $showIconDocumentPicker) {
            ForgeDocumentPicker(contentTypes: [.image], onPick: { urls in
                showIconDocumentPicker = false
                guard let url = urls.first else { return }
                onChooseIcon(url)
            }, onCancel: {
                showIconDocumentPicker = false
            })
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showDylibFileImporter) {
            // Same picker as the icon, P12 and IPA: it asks Files for any item,
            // so .dylib files are not greyed out, then checks the extension here.
            ForgeDocumentPicker(contentTypes: [.item], allowsMultipleSelection: true, onPick: { urls in
                showDylibFileImporter = false
                let dylibs = urls.filter { $0.pathExtension.lowercased() == "dylib" }
                if !dylibs.isEmpty {
                    onChooseDylibs(dylibs)
                } else if !urls.isEmpty {
                    showDylibError = true
                }
            }, onCancel: {
                showDylibFileImporter = false
            })
            .ignoresSafeArea()
        }
        .floatingGlassBackButton(action: { dismiss() })
        .sheet(isPresented: $showShareSheet) {
            if let shareURL {
                ShareSheet(items: [shareURL])
            }
        }
        .alert("IPA unavailable", isPresented: $showShareError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Sign or import an IPA before sharing it.")
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onChange(of: selectedPhoto) { item in
            onChoosePhoto(item)
        }
    }

    private var iconButton: some View {
        VStack(spacing: 10) {
            Group {
                if let iconURL, let image = UIImage(contentsOfFile: iconURL.path) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "app.fill")
                        .font(.system(size: 42, weight: .medium))
                        .foregroundColor(T.accent2)
                }
            }
            .frame(width: 92, height: 92)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .glassSurface(.card, cornerRadius: 24)
            .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(T.rule, lineWidth: AppStroke.hairline)
                }

            HStack(spacing: 10) {
                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    Label("Photos", systemImage: "photo.on.rectangle")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Color(red: 0.25, green: 0.56, blue: 0.98), in: Capsule())
                }
                .buttonStyle(GlassTactileButtonStyle())

                Button { showIconDocumentPicker = true } label: {
                    Label("Files", systemImage: "folder")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Color(red: 0.24, green: 0.50, blue: 0.28), in: Capsule())
                }
                .buttonStyle(GlassTactileButtonStyle())
            }
        }
        .padding(16)
        .glassSurface(.card, cornerRadius: 22)
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(T.rule, lineWidth: AppStroke.hairline)
        }
        .padding(.horizontal, T.pad)
    }

    private var editFields: some View {
        VStack(spacing: 0) {
            StackedField(label: "App Name", placeholder: "Application name", text: $appName)
            plainDivider
            StackedField(label: "Bundle ID", placeholder: "com.example.app", text: $bundleID)
            plainDivider
            StackedField(label: "Version", placeholder: "1.0", text: $version)
        }
        .padding(.horizontal, 16)
        .glassSurface(.card, cornerRadius: 22)
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(T.rule, lineWidth: AppStroke.hairline)
        }
        .padding(.horizontal, T.pad)
    }

    private var plainDivider: some View {
        Rectangle().fill(T.rule).frame(height: 1)
    }

    /// Certificate / profile rows were removed from this sheet (they are chosen
    /// on the main screen). The P12 password is still asked for when none is saved.
    @ViewBuilder
    private var passwordField: some View {
        if !hasSavedPassword {
            VStack(spacing: 0) {
                StackedField(label: "P12 Password", placeholder: "Required", text: $password, isSecure: true)
            }
            .padding(.horizontal, 16)
            .glassSurface(.card, cornerRadius: 22)
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(T.rule, lineWidth: AppStroke.hairline)
            }
            .padding(.horizontal, T.pad)
        }
    }

    private var toolsSection: some View {
        VStack(spacing: 0) {
            PlainRow(label: dylibURLs.isEmpty
                        ? "Add Dylib"
                        : (AppLanguage.usesArabicScript(languageCode)
                            ? "إضافة دايلوب (\(dylibURLs.count))"
                            : "Add Dylib (\(dylibURLs.count))")) {
                showDylibFileImporter = true
            }
            if !dylibURLs.isEmpty {
                plainDivider
                PlainRow(label: "Remove Dylib", destructive: true) {
                    onRemoveDylib()
                }
            }
            plainDivider
            PlainRow(label: "Share IPA") {
                guard let shareURL, FileManager.default.fileExists(atPath: shareURL.path) else {
                    showShareError = true
                    return
                }
                showShareSheet = true
            }
            plainDivider
            GlassToggleRow(label: "Remove App Extensions", isOn: $removeExtensions)
            plainDivider
            GlassToggleRow(label: "Enable Files import / sharing", isOn: $enableDocuments)
        }
        .padding(.horizontal, 2)
        .glassSurface(.card, cornerRadius: 22)
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(T.rule, lineWidth: AppStroke.hairline)
        }
        .padding(.horizontal, T.pad)
    }

    private var signButton: some View {
        HStack(spacing: 10) {
            actionButton(title: "Sign Only", action: onSignOnly)
            actionButton(title: "Sign & Install", action: onSign)
        }
        .disabled(!canSign || isSigning)
        .opacity(canSign && !isSigning ? 1 : 0.45)
        .padding(.horizontal, T.pad)
    }

    private func actionButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isSigning { ProgressView().tint(.white) }
                Text(isSigning ? LocalizedStringKey("Signing…") : LocalizedStringKey(title))
                    .font(T.sans(17, .bold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(Color(red: 0.25, green: 0.56, blue: 0.98), in: Capsule())
        }
        .buttonStyle(GlassTactileButtonStyle())
    }
}


/// Small gray label above a larger value (matches the Sign tab layout).
struct StackedField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false

    @Environment(\.forgeTheme) private var T

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(LocalizedStringKey(label))
                .font(T.sans(14, .medium))
                .foregroundColor(T.ink3)
            Group {
                if isSecure {
                    SecureField(LocalizedStringKey(placeholder), text: $text)
                } else {
                    TextField(LocalizedStringKey(placeholder), text: $text)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }
            }
            .textFieldStyle(.plain)
            .font(T.sans(19, .semibold))
            .foregroundColor(T.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
    }
}

/// Plain full-width text row, no icon.
struct PlainRow: View {
    let label: String
    var destructive: Bool = false
    var action: () -> Void

    @Environment(\.forgeTheme) private var T

    var body: some View {
        Button(action: action) {
            HStack {
                Text(LocalizedStringKey(label))
                    .font(T.sans(18, .semibold))
                    .foregroundColor(destructive ? T.bad : T.ink)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(height: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassTactileButtonStyle())
    }
}
