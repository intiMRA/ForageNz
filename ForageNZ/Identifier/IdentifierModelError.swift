import Foundation

nonisolated enum IdentifierModelError: Error, Sendable, Equatable {
    case releaseListMissing
    case releaseListUnreadable(description: String)
    case notEnoughSpace(neededBytes: Int64, availableBytes: Int64)
    case downloadFailed(asset: String, description: String)
    case httpStatus(asset: String, code: Int)
    case checksumMismatch(asset: String)
    case storage(description: String)
    case compileFailed(package: String, description: String)
    case cancelled

    var userMessage: String {
        switch self {
        case .releaseListMissing, .releaseListUnreadable:
            "The photo suggestions are missing from this build of the app."
        case let .notEnoughSpace(needed, _):
            "Photo suggestions need \(ByteCountFormatter.string(fromByteCount: needed, countStyle: .file)) of free space on this phone."
        case .downloadFailed, .httpStatus:
            "The photo suggestions could not be downloaded. Check your connection and try again."
        case .checksumMismatch:
            "A downloaded file was damaged. Try the download again."
        case .storage, .compileFailed:
            "The photo suggestions could not be set up on this phone."
        case .cancelled:
            "The download was stopped."
        }
    }
}

nonisolated enum IdentifierInferenceError: Error, Sendable, Equatable {
    case modelUnloadable(name: String, description: String)
    case filesUnreadable(name: String, description: String)
    case unreadablePhoto
    case predictionFailed(description: String)
    case cancelled

    var userMessage: String {
        switch self {
        case .modelUnloadable, .filesUnreadable:
            "The photo suggestions could not be started. Try downloading them again."
        case .unreadablePhoto:
            "That photo could not be read."
        case .predictionFailed:
            "The photo could not be checked. Try again."
        case .cancelled:
            "Stopped."
        }
    }
}
