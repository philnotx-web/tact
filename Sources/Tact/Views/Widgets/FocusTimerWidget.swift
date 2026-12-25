import SwiftUI
import AppKit

struct FocusTimerWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm
    @ObservedObject private var power = PowerState.shared

    @EnvironmentObject private var timer: FocusTimerService
    @Environment(\.tactStyle) private var style
    @Environment(\.surfaceVisible) private var visible
    @State private var hovering = false

    private let presets = [5, 15, 25, 50]

    var body: some View {
        TimelineView(EverySecond(paused: power.reduced || !visible)) { context in
            switch form {
            case .desktop:
                if widget.size == .small { small(context.date) } else { medium(context.date) }
            case .tile(let side):
                tile(context.date, side: side)
            case .card:
                medium(context.date)
                    .frame(height: 164)
            }
        }
        .onAppear {
            if let minutes = widget.options.timerMinutes, timer.isIdle {
                timer.setMinutes(minutes)
            }
        }
    }

    private var stateText: String {
        if timer.justFinished { return "Done – take a break" }
        if timer.isRunning { return "Focusing" }
        if timer.isPaused { return "Paused" }
        return "Ready"
    }

    private func dial(_ now: Date, size: CGFloat, line: CGFloat) -> some View {
        ZStack {
            RingView(progress: timer.isIdle ? 0 : timer.progress(at: now), lineWidth: line, tint: .orange)
            Text(Fmt.timer(timer.remaining(at: now)))
                .font(style.font(size * 0.24, .medium))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
        }
        .frame(width: size, height: size)
    }

    private var controls: some View {
        HStack(spacing: 6) {
            ControlButton(symbol: timer.isRunning ? "pause.fill" : "play.fill", size: 13) { timer.toggle() }
            ControlButton(symbol: "arrow.counterclockwise", size: 12) { timer.reset() }
        }
    }

    private func small(_ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            WidgetCaption(symbol: "timer", text: stateText)
            Spacer(minLength: 0)
            HStack {
                Spacer()
                dial(now, size: 82, line: 6)
                Spacer()
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                controls
                Spacer()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func medium(_ now: Date) -> some View {
        HStack(spacing: 18) {
            dial(now, size: 112, line: 8)
            VStack(alignment: .leading, spacing: 10) {
                WidgetCaption(symbol: "timer", text: stateText)
                HStack(spacing: 6) {
                    ForEach(presets, id: \.self) { minutes in
                        Button("\(minutes)") { timer.setMinutes(minutes) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .font(style.font(11, .medium))
                            .disabled(timer.isRunning)
                    }
                }
                controls
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func tile(_ now: Date, side: CGFloat) -> some View {
        HStack(spacing: side * 0.12) {
            ZStack {
                dial(now, size: side * 0.78, line: max(2.5, side * 0.06))
                if hovering {
                    Circle()
                        .fill(Color.black.opacity(0.35))
                        .frame(width: side * 0.78, height: side * 0.78)
                    ControlButton(symbol: timer.isRunning ? "pause.fill" : "play.fill", size: side * 0.18) { timer.toggle() }
                        .foregroundStyle(Color.white)
                }
            }
            if widget.size == .medium {
                VStack(alignment: .leading, spacing: 1) {
                    Text(stateText)
                        .font(style.titleFont(max(10, side * 0.2)))
                        .lineLimit(1)
                    Text("\(Int(timer.duration / 60)) min session")
                        .font(style.font(max(9, side * 0.17)))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, side * 0.11)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { value in
            withAnimation(.easeOut(duration: 0.15)) { hovering = value }
        }
    }
}
