import Foundation
import Synchronization

protocol ModelFileDownloader: Sendable {
    /// Downloads `url` to `destination`, replacing anything there; `progress` gets the bytes of
    /// this file written so far. A download that drops part way resumes from where it stopped
    /// on the next call, when the server allows it.
    func download(
        _ asset: String,
        from url: URL,
        to destination: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws(IdentifierModelError)
}

/// One `URLSession` download task per file, through a delegate so the bytes written are reported
/// as they arrive.
nonisolated struct URLSessionModelFileDownloader: ModelFileDownloader {
    var configuration: URLSessionConfiguration = .default

    func download(
        _ asset: String,
        from url: URL,
        to destination: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws(IdentifierModelError) {
        let resumeFile = destination.appendingPathExtension("resume")
        let delegate = DownloadDelegate(asset: asset, destination: destination, resumeFile: resumeFile, progress: progress)
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task: URLSessionDownloadTask
        if let resumeData = try? Data(contentsOf: resumeFile) {
            try? FileManager.default.removeItem(at: resumeFile)
            task = session.downloadTask(withResumeData: resumeData)
        } else {
            task = session.downloadTask(with: url)
        }

        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                delegate.begin(continuation)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
        try result.get()
    }
}

private nonisolated final class DownloadDelegate: NSObject, URLSessionDownloadDelegate, Sendable {
    private let asset: String
    private let destination: URL
    /// Where the resume data of a dropped download is kept for the next attempt.
    private let resumeFile: URL
    private let progress: @Sendable (Int64) -> Void
    private let state = Mutex(State())

    private struct State {
        var continuation: CheckedContinuation<Result<Void, IdentifierModelError>, Never>?
        var failure: IdentifierModelError?
    }

    init(asset: String, destination: URL, resumeFile: URL, progress: @escaping @Sendable (Int64) -> Void) {
        self.asset = asset
        self.destination = destination
        self.resumeFile = resumeFile
        self.progress = progress
    }

    func begin(_ continuation: CheckedContinuation<Result<Void, IdentifierModelError>, Never>) {
        state.withLock { $0.continuation = continuation }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        progress(totalBytesWritten)
    }

    /// The temporary file is deleted when this returns, so it is moved here.
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let failure = moveDownload(from: location, response: downloadTask.response)
        state.withLock { $0.failure = failure }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let outcome: Result<Void, IdentifierModelError>
        let recorded = state.withLock { $0.failure }
        if let error {
            if let resumeData = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                try? FileManager.default.createDirectory(at: resumeFile.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? resumeData.write(to: resumeFile, options: .atomic)
            }
            outcome = .failure((error as? URLError)?.code == .cancelled
                ? .cancelled
                : .downloadFailed(asset: asset, description: error.localizedDescription))
        } else if let recorded {
            outcome = .failure(recorded)
        } else {
            outcome = .success(())
        }
        let continuation = state.withLock { state in
            defer { state.continuation = nil }
            return state.continuation
        }
        continuation?.resume(returning: outcome)
    }

    private func moveDownload(from location: URL, response: URLResponse?) -> IdentifierModelError? {
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            return .httpStatus(asset: asset, code: http.statusCode)
        }
        do {
            try FileManager.default.moveReplacing(location, to: destination)
            return nil
        } catch {
            return .storage(description: String(describing: error))
        }
    }
}
