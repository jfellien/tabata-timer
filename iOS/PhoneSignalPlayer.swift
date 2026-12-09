import AVFoundation
import UIKit
import TabataCore

/// Foreground best-effort output. Ambient audio honours silent mode, volume,
/// routing and interruptions; UIKit decides whether feedback is supported and
/// permitted. No background audio mode, notification or HealthKit permission.
@MainActor
final class PhoneSignalPlayer: PhoneSignalPlaying {
    private var audioPlayer: AVAudioPlayer?
    private let feedback = UINotificationFeedbackGenerator()
    private let tickFeedback = UIImpactFeedbackGenerator(style: .light)

    /// Countdown 3-2-1: short, bright beep with light haptic.
    func playCountdownTick(_ number: Int) {
        guard UIApplication.shared.applicationState == .active else { return }
        tickFeedback.impactOccurred()
        playTone(frequency: 1_046, volume: 0.5, duration: 0.12) // C6, brighter than phase signals.
    }

    func play(_ event: Phase) {
        guard UIApplication.shared.applicationState == .active else { return }
        feedback.notificationOccurred(event == .finished ? .success : .warning)
        let frequency: Double
        switch event {
        case .finished: frequency = 880
        case .recovery: frequency = 523 // Lower, calmer tone for the longer recovery.
        case .work, .rest: frequency = 660
        }
        playTone(frequency: frequency, volume: 0.6, duration: 0.2)
    }

    private func playTone(frequency: Double, volume: Float, duration: Double) {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let player = try AVAudioPlayer(data: Self.tone(frequency: frequency, duration: duration))
            player.volume = volume
            audioPlayer = player
            player.play()
        } catch {
            // An unavailable route/interruption is not a timer failure. No retry.
            audioPlayer = nil
        }
    }

    /// Short PCM WAV in memory avoids undocumented system-sound identifiers.
    private static func tone(frequency: Double, duration: Double) -> Data {
        let sampleRate = 22_050
        let count = Int(Double(sampleRate) * duration)
        var data = Data()
        func text(_ value: String) { data.append(contentsOf: value.utf8) }
        func u16(_ value: UInt16) {
            var value = value.littleEndian
            withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
        }
        func u32(_ value: UInt32) {
            var value = value.littleEndian
            withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
        }
        text("RIFF"); u32(UInt32(36 + count * 2)); text("WAVEfmt "); u32(16)
        u16(1); u16(1); u32(UInt32(sampleRate)); u32(UInt32(sampleRate * 2)); u16(2); u16(16)
        text("data"); u32(UInt32(count * 2))
        for index in 0..<count {
            let envelope = min(1, Double(index) / 220, Double(count - index) / 440)
            let sample = Int16(sin(2 * .pi * frequency * Double(index) / Double(sampleRate)) * envelope * 12_000)
            u16(UInt16(bitPattern: sample))
        }
        return data
    }
}

/// Foreground-only: the system restores auto-lock when the app leaves the foreground.
@MainActor
final class ApplicationScreenAwake: ScreenAwakeControlling {
    var isIdleTimerDisabled: Bool {
        get { UIApplication.shared.isIdleTimerDisabled }
        set { UIApplication.shared.isIdleTimerDisabled = newValue }
    }
}
