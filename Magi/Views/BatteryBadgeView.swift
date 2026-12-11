import SwiftUI

struct BatteryBadgeView: View {
    let level: Int?

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbolName)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(iconColor)

            if let level {
                Text("\(level)%")
                    .monospacedDigit()
            } else {
                Text("—")
            }
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(textColor)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(backgroundTint, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var symbolName: String {
        guard let level else { return "battery.0percent" }
        switch level {
        case 88...100: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }

    private var iconColor: Color {
        guard let level else { return .secondary }
        if level <= 15 { return .red }
        if level <= 25 { return .orange }
        return .green
    }

    private var textColor: Color {
        guard let level else { return .secondary }
        if level <= 15 { return .red }
        if level <= 25 { return .orange }
        return .secondary
    }

    private var backgroundTint: Color {
        guard let level else { return Color.primary.opacity(0.06) }
        if level <= 15 { return Color.red.opacity(0.12) }
        if level <= 25 { return Color.orange.opacity(0.12) }
        return Color.primary.opacity(0.06)
    }

    private var accessibilityText: String {
        if let level {
            return String(localized: "Pin \(level)%")
        }
        return String(localized: "Pin không khả dụng")
    }
}
