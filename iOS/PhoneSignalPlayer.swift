import AVFoundation
import UIKit
import os
import TabataCore

/// Diagnose für den Sperrbildschirm-Ton (in Xcode-Konsole sichtbar, Kategorie "audio").
private let audioLog = Logger(subsystem: "com.devcrowd.TabataTimer", category: "audio")

/// Best-effort output. In the foreground ambient audio honours silent mode,
/// volume, routing and interruptions; UIKit decides whether feedback is
/// supported and permitted. In the background output only happens while a
/// workout session keeps the app running (`isBackgroundAllowed`), then as
/// mixable playback audio so it is audible on the lock screen.
@MainActor
final class PhoneSignalPlayer: PhoneSignalPlaying {
    /// Set by the app: true while a workout session is active.
    var isBackgroundAllowed: () -> Bool = { false }
    private var isForeground: Bool { UIApplication.shared.applicationState == .active }
    private var mayPlay: Bool { isForeground || isBackgroundAllowed() }
    private var audioPlayer: AVAudioPlayer?
    private let feedback = UINotificationFeedbackGenerator()
    private let tickFeedback = UIImpactFeedbackGenerator(style: .light)

    /// Countdown 3-2-1: short, bright beep with light haptic.
    func playCountdownTick(_ number: Int) {
        guard mayPlay else { audioLog.notice("tick \(number) skipped: foreground=\(self.isForeground) background=\(self.isBackgroundAllowed())"); return }
        tickFeedback.impactOccurred()
        playTone(frequency: 1_046, volume: 0.5, duration: 0.12) // C6, brighter than phase signals.
    }

    func play(_ event: Phase) {
        guard mayPlay else { audioLog.notice("signal \(String(describing: event)) skipped: foreground=\(self.isForeground) background=\(self.isBackgroundAllowed())"); return }
        feedback.notificationOccurred(event == .finished ? .success : .warning)
        let frequency: Double
        switch event {
        case .finished: frequency = 880
        case .recovery: frequency = 523 // Lower, calmer tone for the longer recovery.
        case .work, .rest: frequency = 660
        }
        playTone(frequency: frequency, volume: 0.6, duration: 0.2)
    }

    /// Workout over: back to ambient and release the session (others may
    /// resume), after the last tone has had time to play.
    func workoutAudioEnded() {
        releaseTask?.cancel()
        releaseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(0.6))
            guard let self, !Task.isCancelled else { return }
            self.audioPlayer = nil
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
    private var releaseTask: Task<Void, Never>?

    private func playTone(frequency: Double, volume: Float, duration: Double) {
        releaseTask?.cancel(); releaseTask = nil
        let foreground = isForeground
        do {
            let session = AVAudioSession.sharedInstance()
            // Playback (mixed, never interrupting music) während des gesamten Workouts,
            // damit die Ausgabe nach dem Sperren nicht erst im Hintergrund aktiviert werden muss.
            let category: AVAudioSession.Category = (foreground && !isBackgroundAllowed()) ? .ambient : .playback
            try session.setCategory(category, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let player = try AVAudioPlayer(data: Self.tone(frequency: frequency, duration: duration))
            player.volume = volume
            audioPlayer = player
            let started = player.play()
            audioLog.notice("tone \(Int(frequency)) Hz: foreground=\(foreground) category=\(category.rawValue) started=\(started)")
        } catch {
            // An unavailable route/interruption is not a timer failure. No retry.
            audioLog.error("tone \(Int(frequency)) Hz failed: foreground=\(foreground) error=\(String(describing: error))")
            audioPlayer = nil
        }
    }

    /// Workout beginnt (App im Vordergrund): Ausgabe vorab als Playback aktivieren,
    /// damit Töne auch bei gesperrtem iPhone möglich sind.
    func workoutAudioBegan() {
        releaseTask?.cancel(); releaseTask = nil
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            audioLog.notice("workout audio prepared: foreground=\(self.isForeground)")
        } catch {
            audioLog.error("workout audio prepare failed: \(String(describing: error))")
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

/// Coordinator tick on the main actor; one pending task, replaced on reschedule.
@MainActor
final class TaskTicker: CoordinatorTicking {
    private var task: Task<Void, Never>?
    func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) {
        task?.cancel()
        task = Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            action()
        }
    }
    func cancel() { task?.cancel(); task = nil }
}

/// Foreground-only: the system restores auto-lock when the app leaves the foreground.
@MainActor
final class ApplicationScreenAwake: ScreenAwakeControlling {
    var isIdleTimerDisabled: Bool {
        get { UIApplication.shared.isIdleTimerDisabled }
        set { UIApplication.shared.isIdleTimerDisabled = newValue }
    }
}
