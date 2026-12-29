import AVFoundation
import UserNotifications

/// The page's three soft bell notes, made here because the page is suspended in the background.
enum Chime {
    static let rate = 44_100

    private static let player = try? AVAudioPlayer(data: wav())

    static func prepare() {
        // Playback is what lets the app keep going while the dial floats. Mixing leaves music playing.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: .mixWithOthers)
        try? session.setActive(true)
        player?.prepareToPlay()
    }

    static func play() {
        try? AVAudioSession.sharedInstance().setActive(true)
        player?.currentTime = 0
        player?.play()
    }

    static func samples() -> [Float] {
        var out = [Float](repeating: 0, count: Int(1.6 * Double(rate)))
        for (i, note) in [523.25, 659.25, 783.99].enumerated() {    // C5, E5, G5
            let start = 0.03 + Double(i) * 0.16
            for (harmonic, volume) in [(1.0, 0.2), (2.0, 0.04)] {
                for n in 0..<Int(1.2 * Double(rate)) {
                    let t = Double(n) / Double(rate)
                    let gain = t < 0.015 ? volume * t / 0.015
                        : volume * pow(0.0001 / volume, min(1, (t - 0.015) / 1.135))
                    out[Int(start * Double(rate)) + n] += Float(gain * sin(2 * .pi * note * harmonic * t))
                }
            }
        }
        return out
    }

    static func wav() -> Data {
        let pcm = samples().map { Int16(max(-1, min(1, $0)) * 32_767).littleEndian }
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: "RIFF".utf8); put(UInt32(36 + pcm.count * 2))
        data.append(contentsOf: "WAVEfmt ".utf8); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: "data".utf8); put(UInt32(pcm.count * 2))
        pcm.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }
}

/// Says time's up when iPadOS has suspended the app, which it does once the floating window is closed.
/// It is set a second late, so an app that is still awake can chime and cancel it first.
final class Reminder {
    private var wanted: Countdown?

    func update(for countdown: Countdown) {
        let center = UNUserNotificationCenter.current()
        guard let endAt = countdown.endAt else {
            wanted = nil
            center.removePendingNotificationRequests(withIdentifiers: ["done"])
            return
        }
        guard countdown != wanted else { return }
        wanted = countdown
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async {
                let wait = endAt.timeIntervalSinceNow + 1
                guard granted, wait > 0, self.wanted == countdown else { return }
                let content = UNMutableNotificationContent()
                content.title = "Time's up"
                content.sound = countdown.sound ? .default : nil
                center.add(UNNotificationRequest(identifier: "done", content: content,
                                                 trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)))
            }
        }
    }
}
