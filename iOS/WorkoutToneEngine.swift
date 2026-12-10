import AVFoundation
import os

private let engineLog = Logger(subsystem: "com.devcrowd.TabataTimer", category: "audio")

/// Durchgehende Audioausgabe während eines Trainings.
///
/// iOS erlaubt gemischtem Ton (der Musik nicht unterbricht) im Hintergrund kein
/// *neues* Starten. Deshalb startet die Ausgabe im Vordergrund mit einer
/// unhörbaren Endlosschleife und läuft bis zum Trainingsende; Signaltöne werden
/// nur in die laufende Ausgabe eingespeist.
@MainActor
final class WorkoutToneEngine {
    private let engine = AVAudioEngine()
    private let silence = AVAudioPlayerNode()
    private let tones = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 22_050, channels: 1)!
    private var configured = false
    private var wanted = false
    private var observers: [NSObjectProtocol] = []

    var isRunning: Bool { wanted && engine.isRunning }

    func start() {
        wanted = true
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            configureIfNeeded()
            try startGraph()
            engineLog.notice("workout output started")
        } catch {
            engineLog.error("workout output start failed: \(String(describing: error))")
        }
    }

    /// Nach Unterbrechungen (z.B. Anruf) wieder anlaufen, soweit iOS das zulässt.
    @discardableResult
    func restartIfNeeded() -> Bool {
        guard wanted, !engine.isRunning else { return isRunning }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            try startGraph()
            engineLog.notice("workout output restarted")
        } catch {
            engineLog.error("workout output restart failed: \(String(describing: error))")
        }
        return isRunning
    }

    func stop() {
        wanted = false
        tones.stop(); silence.stop()
        if engine.isRunning { engine.stop() }
    }

    func play(frequency: Double, volume: Float, duration: Double) {
        guard isRunning, let buffer = Self.buffer(format: format, frequency: frequency, duration: duration) else { return }
        tones.volume = volume
        tones.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !tones.isPlaying { tones.play() }
    }

    private func configureIfNeeded() {
        guard !configured else { return }
        configured = true
        engine.attach(silence)
        engine.attach(tones)
        engine.connect(silence, to: engine.mainMixerNode, format: format)
        engine.connect(tones, to: engine.mainMixerNode, format: format)
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            guard type == .ended else { return }
            Task { @MainActor in self?.restartIfNeeded() }
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.restartIfNeeded() }
        })
    }

    private func startGraph() throws {
        if !engine.isRunning { try engine.start() }
        if !silence.isPlaying, let quiet = Self.buffer(format: format, frequency: 0, duration: 1) {
            silence.scheduleBuffer(quiet, at: nil, options: .loops)
            silence.play()
        }
        if !tones.isPlaying { tones.play() }
    }

    /// Sinuston mit weichem Ein-/Ausblenden; Frequenz 0 ergibt Stille.
    private static func buffer(format: AVAudioFormat, frequency: Double, duration: Double) -> AVAudioPCMBuffer? {
        let count = AVAudioFrameCount(format.sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = count
        let rate = format.sampleRate
        for index in 0..<Int(count) {
            guard frequency > 0 else { samples[index] = 0; continue }
            let envelope = min(1, Double(index) / 220, Double(Int(count) - index) / 440)
            samples[index] = Float(sin(2 * .pi * frequency * Double(index) / rate) * envelope * 0.37)
        }
        return buffer
    }
}
