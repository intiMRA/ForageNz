import AVFoundation

/// Whether the camera can open. The system camera shows a black screen once access is refused,
/// so the app asks first and points to Settings instead.
nonisolated enum CameraAccess: Sendable, Equatable {
    case granted
    /// Refused; the user can turn it back on in Settings.
    case off
    /// Blocked by Screen Time or a device profile, which Settings for ForageNZ cannot undo.
    case restricted

    /// Asks only when the user has not answered yet.
    static func resolve(
        _ status: AVAuthorizationStatus,
        requestAccess: () async -> Bool
    ) async -> CameraAccess {
        switch status {
        case .authorized:
            .granted
        case .notDetermined:
            await requestAccess() ? .granted : .off
        case .denied:
            .off
        case .restricted:
            .restricted
        @unknown default:
            .granted
        }
    }
}

protocol CameraAccessProvider: Sendable {
    func access() async -> CameraAccess
}

struct DeviceCameraAccessProvider: CameraAccessProvider {
    func access() async -> CameraAccess {
        await CameraAccess.resolve(AVCaptureDevice.authorizationStatus(for: .video)) {
            await AVCaptureDevice.requestAccess(for: .video)
        }
    }
}
