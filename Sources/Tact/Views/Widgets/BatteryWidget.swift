import SwiftUI
import AppKit

struct BatteryWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var battery: BatteryService
    @Environment(\.tactStyle) private var style

    var body: some View {
        switch form {
        case .desktop:
            if widget.size == .small { small } else { medium }
        case .tile(let side):
            tile(side)
        case .card:
            medium
                .frame(height: 150)
        }
    }

    private var tint: Color {
        if battery.isCharging { return .green }
        if battery.hasBattery && battery.level < 0.2 { return .red }
        return .accentColor
    }

    private var percent: String {
        battery.hasBattery ? "\(Int((battery.level * 100).rounded()))%" : "AC"
    }

    private func gauge(size: CGFloat, line: CGFloat) -> some View {
        ZStack {
            RingView(progress: battery.hasBattery ? battery.level : 1, lineWidth: line, tint: tint)
            VStack(spacing: 0) {
                Image(systemName: battery.isCharging ? "bolt.fill" : (battery.hasBattery ? "laptopcomputer" : "powerplug"))
                    .font(.system(size: size * 0.16, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(percent)
                    .font(style.font(size * 0.22, .semibold))
                    .monospacedDigit()
            }
        }
        .frame(width: size, height: size)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetCaption(symbol: battery.symbol, text: "Battery")
            Spacer(minLength: 0)
            HStack {
                Spacer()
                gauge(size: 76, line: 6)
                Spacer()
            }
            Spacer(minLength: 0)
            Text(battery.remainingText ?? battery.statusText)
                .font(style.font(12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var medium: some View {
        HStack(spacing: 20) {
            gauge(size: 104, line: 8)
            VStack(alignment: .leading, spacing: 8) {
                WidgetCaption(symbol: battery.symbol, text: "Battery")
                Text(battery.statusText)
                    .font(style.titleFont(16))
                if let remaining = battery.remainingText {
                    Text(remaining)
                        .font(style.font(12))
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 6) {
                    Image(systemName: "thermometer.medium")
                    Text("Thermal state: \(battery.thermalTitle)")
                }
                .font(style.font(11))
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func tile(_ side: CGFloat) -> some View {
        HStack(spacing: side * 0.12) {
            gauge(size: side * 0.74, line: max(2.5, side * 0.06))
            if widget.size == .medium {
                VStack(alignment: .leading, spacing: 1) {
                    Text(battery.statusText)
                        .font(style.titleFont(max(10, side * 0.2)))
                        .lineLimit(1)
                    Text(battery.remainingText ?? battery.thermalTitle)
                        .font(style.font(max(9, side * 0.17)))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, side * 0.13)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
