import Foundation

/// Prepares a disposable IPA with an injected dylib. The existing signer then
/// signs that prepared IPA through its unchanged code path.
enum DylibInjectionService {
    private struct BridgeError: LocalizedError {
        let message: String

        var errorDescription: String? { message }
    }

    /// Injects several dylibs by running the single-dylib injector once per
    /// file, each pass feeding its output IPA into the next one.
    static func prepare(ipa: URL,
                        dylibs: [URL],
                        output: URL,
                        temporaryDirectory: URL,
                        injectIntoExtensions: Bool,
                        injectionPath: String = "@executable_path",
                        injectionFolder: String = "/") -> Result<Void, Error> {
        guard !dylibs.isEmpty else {
            return .failure(BridgeError(message: "No dylib selected."))
        }
        var currentInput = ipa
        var intermediates: [URL] = []
        defer {
            for url in intermediates {
                try? FileManager.default.removeItem(at: url)
            }
        }
        for (index, dylib) in dylibs.enumerated() {
            let isLast = index == dylibs.count - 1
            let target = isLast
                ? output
                : temporaryDirectory.appendingPathComponent("fs-inject-step-\(UUID().uuidString).ipa")
            switch prepare(ipa: currentInput,
                           dylib: dylib,
                           output: target,
                           temporaryDirectory: temporaryDirectory,
                           injectIntoExtensions: injectIntoExtensions,
                           injectionPath: injectionPath,
                           injectionFolder: injectionFolder) {
            case .success:
                if !isLast { intermediates.append(target) }
                currentInput = target
            case .failure(let error):
                try? FileManager.default.removeItem(at: target)
                return .failure(error)
            }
        }
        return .success(())
    }

    static func prepare(ipa: URL,
                        dylib: URL,
                        output: URL,
                        temporaryDirectory: URL,
                        injectIntoExtensions: Bool,
                        injectionPath: String,
                        injectionFolder: String) -> Result<Void, Error> {
        #if !FORGE_BRIDGE
        return .failure(BridgeError(message: "Dylib injection is unavailable in this UI-preview build."))
        #else
        var messageBuffer = [CChar](repeating: 0, count: 1024)
        let status = ipa.path.withCString { ipaPath in
            dylib.path.withCString { dylibPath in
                output.path.withCString { outputPath in
                    temporaryDirectory.path.withCString { tempPath in
                        injectionPath.withCString { pathType in
                            injectionFolder.withCString { folder in
                                forgesign_inject_dylib_ipa(ipaPath,
                                                           dylibPath,
                                                           outputPath,
                                                           tempPath,
                                                           injectIntoExtensions ? 1 : 0,
                                                           pathType,
                                                           folder,
                                                           &messageBuffer,
                                                           Int32(messageBuffer.count))
                            }
                        }
                    }
                }
            }
        }
        let message = String(decoding: messageBuffer
            .prefix(while: { $0 != 0 })
            .map { UInt8(bitPattern: $0) }, as: UTF8.self)
        if status == 0 {
            return .success(())
        }
        return .failure(BridgeError(message: message.isEmpty ? "Dylib injection failed." : message))
        #endif
    }
}
