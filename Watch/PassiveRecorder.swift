import Foundation
import CoreMotion

/// Always-on accelerometer capture using CMSensorRecorder.
/// The system records 50 Hz accelerometer data in the background (up to 12 h per arming,
/// retained ~3 days) with no workout session. Data is read back later, not in real time.
final class PassiveRecorder: @unchecked Sendable {
    private let recorder = CMSensorRecorder()

    static var isAvailable: Bool { CMSensorRecorder.isAccelerometerRecordingAvailable() }
    static var isAuthorized: Bool { CMSensorRecorder.isAuthorizedForRecording() }

    /// Re-arms the 12-hour recording when less than 3 hours remain.
    func armIfNeeded() {
        guard Self.isAvailable else { return }
        let key = "recorder.armedUntil"
        let until = UserDefaults.standard.object(forKey: key) as? Date ?? .distantPast
        guard until.timeIntervalSinceNow < 3 * 3600 else { return }
        recorder.recordAccelerometer(forDuration: 12 * 3600)
        UserDefaults.standard.set(Date().addingTimeInterval(12 * 3600), forKey: key)
    }

    /// Reads recorded samples. This can be slow for long ranges, so call it in small chunks.
    func samples(from: Date, to: Date) -> [AccelSample] {
        guard let list = recorder.accelerometerData(from: from, to: to) else { return [] }
        var out: [AccelSample] = []
        for case let d as CMRecordedAccelerometerData in list {
            out.append(AccelSample(t: d.startDate.timeIntervalSince1970,
                                   x: d.acceleration.x, y: d.acceleration.y, z: d.acceleration.z))
        }
        return out
    }
}
