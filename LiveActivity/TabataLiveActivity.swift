import ActivityKit
import SwiftUI
import TabataCore
import WidgetKit

@main
struct TabataLiveActivityBundle: WidgetBundle {
    var body: some Widget { TabataLiveActivity() }
}

/// Lock screen and Dynamic Island in the calm style of the timer screen:
/// graphite surface, muted phase colours, serif labels, light numerals.
/// No buttons: the app stays the only place to control the workout.
struct TabataLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TabataActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes, state: context.state, isStale: context.isStale)
                .activityBackgroundTint(Theme.graphite)
                .activitySystemActionForegroundColor(Theme.ink)
        } dynamicIsland: { context in
            let look = Look(attributes: context.attributes, state: context.state, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(look.title.uppercased())
                            .font(.caption2.weight(.semibold)).tracking(2)
                            .foregroundStyle(look.color)
                        Text(look.attributes.workoutName)
                            .font(.serif(.footnote)).foregroundStyle(Theme.ink.opacity(0.6))
                            .lineLimit(1)
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RemainingTime(look: look, size: 34)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        PhaseProgress(look: look)
                        if let detail = look.detail {
                            Text(detail)
                                .font(.footnote.weight(.medium)).foregroundStyle(Theme.ink.opacity(0.6))
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                HStack(spacing: 5) {
                    Circle().fill(look.color).frame(width: 8, height: 8)
                    Text(look.compactTitle)
                        .font(.caption.weight(.semibold)).foregroundStyle(look.color)
                        .lineLimit(1)
                }
                .padding(.leading, 2)
            } compactTrailing: {
                RemainingTime(look: look, size: 15)
                    .frame(maxWidth: 46)
            } minimal: {
                MinimalView(look: look)
            }
            .keylineTint(look.color)
        }
    }
}

/// Everything the views derive from the state, in one place.
private struct Look {
    let attributes: TabataActivityAttributes
    let state: TabataActivityAttributes.ContentState
    let isStale: Bool

    var isFinished: Bool { state.phase == .finished }

    var color: Color {
        if isStale { return Theme.ink.opacity(0.5) }
        guard let phase = state.phase else { return Theme.copper }
        return Theme.color(for: phase)
    }

    var title: String {
        guard let phase = state.phase else { return "Gleich geht's los" }
        return Theme.name(for: phase)
    }

    /// Short label for the narrow compact island.
    var compactTitle: String {
        guard let phase = state.phase else { return "Los" }
        switch phase {
        case .work: return "Training"
        case .rest: return "Pause"
        case .recovery: return "Erholung"
        case .finished: return "Geschafft"
        }
    }

    /// Round (and cycle only when there are several), as on the timer screen.
    var detail: String? {
        if isStale { return "Nicht mehr aktuell – öffne die App" }
        switch state.phase {
        case nil: return "Runde 1 von \(attributes.rounds)"
        case .finished?:
            return attributes.cycles > 1
                ? "\(attributes.cycles) Zyklen · je \(attributes.rounds) Runden"
                : "\(attributes.rounds) \(attributes.rounds == 1 ? "Runde" : "Runden")"
        case .recovery?:
            return "Als Nächstes: Zyklus \(state.cycle + 1) von \(attributes.cycles)"
        default:
            let round = "Runde \(state.round) von \(attributes.rounds)"
            return attributes.cycles > 1 ? "\(round) · Zyklus \(state.cycle) von \(attributes.cycles)" : round
        }
    }
}

/// System-driven countdown to the phase end; frozen value while paused.
private struct RemainingTime: View {
    let look: Look
    let size: CGFloat

    var body: some View {
        Group {
            if let paused = look.state.pausedSeconds {
                Text(Theme.clock(paused)).foregroundStyle(Theme.ink.opacity(0.55))
            } else if let interval = look.state.interval, !look.isStale {
                Text(timerInterval: interval, countsDown: true).foregroundStyle(Theme.ink)
            } else if look.isFinished {
                Image(systemName: "checkmark").foregroundStyle(Theme.gold)
            } else {
                Text("–").foregroundStyle(Theme.ink.opacity(0.5))
            }
        }
        .font(.system(size: size, weight: .light).monospacedDigit())
        .multilineTextAlignment(.trailing)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

/// Thin bar filling up to the phase end; a calm dashed line while paused.
private struct PhaseProgress: View {
    let look: Look

    var body: some View {
        Group {
            if let interval = look.state.interval, !look.isStale {
                ProgressView(timerInterval: interval, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .progressViewStyle(.linear)
                    .tint(look.color)
            } else {
                Capsule()
                    .fill(look.isFinished ? Theme.gold : Theme.ink.opacity(0.14))
                    .frame(height: 4)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct MinimalView: View {
    let look: Look

    var body: some View {
        if let interval = look.state.interval, !look.isStale {
            Text(timerInterval: interval, countsDown: true)
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(look.color)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.5)
        } else {
            Image(systemName: look.isFinished ? "checkmark" : "pause.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(look.color)
        }
    }
}

private struct LockScreenView: View {
    let look: Look

    init(attributes: TabataActivityAttributes, state: TabataActivityAttributes.ContentState, isStale: Bool) {
        look = Look(attributes: attributes, state: state, isStale: isStale)
    }

    var body: some View {
        ZStack {
            // Same soft glow from the top as the timer screen.
            RadialGradient(colors: [look.color.opacity(0.22), .clear], center: .topLeading, startRadius: 0, endRadius: 260)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(look.attributes.workoutName)
                        .font(.serif(.subheadline)).foregroundStyle(Theme.ink.opacity(0.6))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    if look.state.isPaused {
                        Text("PAUSIERT")
                            .font(.caption2.weight(.semibold)).tracking(2)
                            .foregroundStyle(Theme.ink.opacity(0.7))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .overlay(Capsule().stroke(Theme.ink.opacity(0.3), lineWidth: 1))
                    }
                }
                HStack(alignment: .lastTextBaseline) {
                    Text(look.title)
                        .font(.serif(.title, weight: .medium))
                        .foregroundStyle(look.color)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 12)
                    RemainingTime(look: look, size: 44)
                        .frame(maxWidth: 140, alignment: .trailing)
                }
                PhaseProgress(look: look)
                if let detail = look.detail {
                    Text(detail)
                        .font(.footnote.weight(.medium)).tracking(0.5)
                        .foregroundStyle(Theme.ink.opacity(0.6))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
        }
        .foregroundStyle(Theme.ink)
        .accessibilityElement(children: .combine)
    }
}
