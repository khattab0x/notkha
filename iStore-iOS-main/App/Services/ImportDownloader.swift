import Foundation

/// Progress shown in the Library while an IPA is downloaded from a URL.
@MainActor
final class ImportProgressModel: ObservableObject {
    @Published var fraction: Double = 0
    @Published var fileName: String = ""
}

/// Downloads one file and reports progress (0...1). The finished file is moved
/// to a temporary location that the caller owns and must delete.
final class ImportDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<(URL, URLResponse), Error>?
    private var progressHandler: (@Sendable (Double) -> Void)?
    private var movedFile: URL?
    private var moveError: Error?

    func download(from url: URL,
                  progress: @escaping @Sendable (Double) -> Void) async throws -> (URL, URLResponse) {
        try await download(URLRequest(url: url), configuration: .default, progress: progress)
    }

    func download(_ request: URLRequest,
                  configuration: URLSessionConfiguration,
                  progress: @escaping @Sendable (Double) -> Void) async throws -> (URL, URLResponse) {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<(URL, URLResponse), Error>) in
            lock.lock()
            self.continuation = continuation
            self.progressHandler = progress
            lock.unlock()
            let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
            session.downloadTask(with: request).resume()
        }
    }

    // MARK: URLSessionDownloadDelegate

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let fraction = min(1, max(0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
        lock.lock()
        let handler = progressHandler
        lock.unlock()
        handler?(fraction)
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        // The system deletes `location` when this method returns, so move it now.
        let kept = FileManager.default.temporaryDirectory
            .appendingPathComponent("import-\(UUID().uuidString)")
        do {
            try FileManager.default.moveItem(at: location, to: kept)
            lock.lock()
            movedFile = kept
            lock.unlock()
        } catch {
            lock.lock()
            moveError = error
            lock.unlock()
        }
    }

    func urlSession(_ session: URLSession,
                    task: URLSessionTask,
                    didCompleteWithError error: Error?) {
        lock.lock()
        let continuation = self.continuation
        self.continuation = nil
        let file = movedFile
        movedFile = nil
        let storedMoveError = moveError
        moveError = nil
        progressHandler = nil
        lock.unlock()
        session.finishTasksAndInvalidate()

        guard let continuation else { return }
        if let error {
            continuation.resume(throwing: error)
        } else if let storedMoveError {
            continuation.resume(throwing: storedMoveError)
        } else if let file, let response = task.response {
            continuation.resume(returning: (file, response))
        } else {
            continuation.resume(throwing: URLError(.unknown))
        }
    }
}
