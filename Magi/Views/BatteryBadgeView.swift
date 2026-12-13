import SwiftUI

struct BatteryBadgeView: View {
    enum Style {
        case horizontal
        case vertical
    }

    @ObserveInjection private var forceRedraw
    let level: Int?
    var style: Style = .horizontal

    private var clampedFraction: CGFloat {
        guard let level else { return 0 }
        return CGFloat(min(max(level, 0), 100)) / 100.0
    }

    var body: some View {
        Group {
            switch style {
            case .horizontal:
                horizontalBattery
            case .vertical:
                verticalBattery
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .enableInjection()
    }

    // MARK: - Horizontal Battery (sleek Apple pill proportion)
    private var horizontalBattery: some View {
        HStack(spacing: 1.5) {
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(0.07))

                GeometryReader { geo in
                    let inset: CGFloat = 2
                    let maxWidth = max(0, geo.size.width - inset * 2)
                    let fillWidth = maxWidth * clampedFraction
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(fillColor)
                        .frame(width: fillWidth, height: max(0, geo.size.height - inset * 2))
                        .padding(inset)
                }

                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 1)

                labelView(fontSize: 9.5)
                    .padding(.horizontal, 3)
            }
            .frame(width: 40, height: 19)

            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(borderColor)
                .frame(width: 2.2, height: 7)
        }
    }

    // MARK: - Vertical Battery (true vertical battery silhouette)
    private var verticalBattery: some View {
        VStack(spacing: 1.5) {
            RoundedRectangle(cornerRadius: 1.2, style: .continuous)
                .fill(borderColor)
                .frame(width: 9, height: 2.4)

            ZStack {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(Color.primary.opacity(0.07))

                GeometryReader { geo in
                    let inset: CGFloat = 2
                    let maxHeight = max(0, geo.size.height - inset * 2)
                    let fillHeight = maxHeight * clampedFraction
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .fill(fillColor)
                            .frame(width: max(0, geo.size.width - inset * 2), height: fillHeight)
                    }
                    .padding(inset)
                }

                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 1.1)

                labelView(fontSize: 8.5)
                    .padding(.horizontal, 2)
            }
            .frame(width: 26, height: 34)
        }
    }

    // MARK: - Helpers
    @ViewBuilder
    private func labelView(fontSize: CGFloat) -> some View {
        Group {
            if let level {
                Text(Double(level) / 100.0, format: .percent.precision(.fractionLength(0)))
            } else {
                Text("—")
            }
        }
        .font(.system(size: fontSize, weight: .bold, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(textColor)
        .lineLimit(1)
        .minimumScaleFactor(0.72)
    }

    private var accentColor: Color {
        guard let level else { return .secondary }
        if level <= 15 { return .red }
        if level <= 25 { return .orange }
        return .green
    }

    private var fillColor: Color {
        guard level != nil else { return .clear }
        return accentColor.opacity(0.32)
    }

    private var borderColor: Color {
        guard level != nil else { return Color.secondary.opacity(0.45) }
        return accentColor.opacity(0.75)
    }

    private var textColor: Color {
        guard let level else { return .secondary }
        if level <= 15 { return .red }
        return .primary
    }

    private var accessibilityText: String {
        if let level {
            let percentText = (Double(level) / 100.0).formatted(.percent.precision(.fractionLength(0)))
            return AppLanguage.localized("Pin \(percentText)")
        }
        return AppLanguage.localized("Pin không khả dụng")
    }
}
