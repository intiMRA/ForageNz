import AVFoundation

/// Whether the camera can open. The system camera shows a black screen once access is refused,
/// so the app asks first and points to Settings instead.
nonisolated enum CameraAccess: Sendable, Equatable {
    case granted
    case off

    /// Asks only when the user has not answered yet; any refusal or restriction is `.off`.
    static func resolve(
        _ status: AVAuthorizationStatus,
        requestAccess: () async -> Bool
    ) async -> CameraAccess {
        switch status {
        case .authorized:
            .granted
        case .notDetermined:
            await requestAccess() ? .granted : .off
        case .denied, .restricted:
            .off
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
