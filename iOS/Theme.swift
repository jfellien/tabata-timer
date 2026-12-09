import SwiftUI
import TabataCore

/// Ruhige, gedeckte Gestaltung der iPhone-App.
enum Theme {
    // Phasenfarben – gedeckt, im Hell- wie Dunkelmodus lesbar.
    static let copper = Color(red: 0.72, green: 0.45, blue: 0.30)
    static let sage = Color(red: 0.49, green: 0.62, blue: 0.53)
    static let slate = Color(red: 0.45, green: 0.54, blue: 0.64)
    static let gold = Color(red: 0.80, green: 0.66, blue: 0.40)
    // Timerfläche
    static let graphite = Color(red: 0.10, green: 0.105, blue: 0.11)
    static let graphiteLift = Color(red: 0.15, green: 0.155, blue: 0.16)
    static let ink = Color(red: 0.93, green: 0.91, blue: 0.87)
    // Akzent für Liste/Editor
    static let accent = Color(red: 0.36, green: 0.30, blue: 0.25)
    static let paper = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.08, green: 0.08, blue: 0.085, alpha: 1)
        : UIColor(red: 0.965, green: 0.955, blue: 0.94, alpha: 1) })
    static let card = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.14, green: 0.14, blue: 0.145, alpha: 1)
        : UIColor(red: 1, green: 0.995, blue: 0.985, alpha: 1) })
    static let tint = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.86, green: 0.70, blue: 0.56, alpha: 1)
        : UIColor(red: 0.50, green: 0.33, blue: 0.22, alpha: 1) })

    static func color(for phase: Phase) -> Color {
        switch phase { case .work: return copper; case .rest: return sage; case .recovery: return slate; case .finished: return gold }
    }
    static func name(for phase: Phase) -> String {
        switch phase { case .work: return "Trainieren"; case .rest: return "Pause"; case .recovery: return "Erholung"; case .finished: return "Geschafft" }
    }
    static func clock(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 60, seconds % 60) }
    static func duration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) s" }
        return seconds % 60 == 0 ? "\(seconds / 60) min" : "\(seconds / 60) min \(seconds % 60) s"
    }
}

extension Font {
    static func serif(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif).weight(weight)
    }
}

/// Feine Ablaufleiste: Abschnitte für Trainieren und Pause im Verhältnis ihrer Dauer.
struct SequenceBar: View {
    let workSeconds: Int
    let restSeconds: Int
    let rounds: Int
    var cycles: Int = 1
    var recoverySeconds: Int = 0
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            let parts = segments
            let gap: CGFloat = parts.count > 48 ? 0.5 : 1.5
            let total = parts.reduce(0.0) { $0 + $1.seconds }
            let usable = max(0, geo.size.width - gap * CGFloat(max(0, parts.count - 1)))
            HStack(spacing: gap) {
                ForEach(parts.indices, id: \.self) { index in
                    Capsule()
                        .fill(parts[index].color)
                        .frame(width: total > 0 ? usable * parts[index].seconds / total : 0)
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    /// Trainieren/Pause je Zyklus, Erholung zwischen Zyklen. Bei sehr vielen Abschnitten
    /// werden die Runden eines Zyklus zu einem Block zusammengefasst.
    private var segments: [(seconds: CGFloat, color: Color)] {
        let n = max(rounds, 0), c = max(cycles, 1)
        let cycleSeconds = CGFloat(n * workSeconds + max(n - 1, 0) * restSeconds)
        var result: [(seconds: CGFloat, color: Color)] = []
        let detailed = (n * 2) * c <= 400
        for cycle in 0..<c {
            if cycle > 0 { result.append((CGFloat(recoverySeconds), Theme.slate)) }
            if detailed {
                for index in 0..<max(n * 2 - 1, 0) {
                    let isWork = index % 2 == 0
                    result.append((CGFloat(isWork ? workSeconds : restSeconds), isWork ? Theme.copper : Theme.sage.opacity(0.55)))
                }
            } else {
                result.append((cycleSeconds, Theme.copper))
            }
        }
        return result
    }
}

/// Dünner Fortschrittsring.
struct ProgressRing: View {
    let progress: Double
    let color: Color
    var lineWidth: CGFloat = 3

    var body: some View {
        ZStack {
            Circle().stroke(Theme.ink.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .accessibilityHidden(true)
    }
}
