import SwiftUI

struct TouchVisualizerView: View {
    let touches: [TouchPointSnapshot]
    let showCenterZone: Bool
    let isEnabled: Bool
    let deviceName: String?

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                // Outer Magic Mouse body
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(nsColor: .controlBackgroundColor),
                                Color(nsColor: .windowBackgroundColor).opacity(0.9)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.primary.opacity(0.24),
                                        Color.primary.opacity(0.08)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1.5
                            )
                    )
                    .shadow(color: .black.opacity(0.10), radius: 10, y: 4)

                // Apple-style subtle center mark & optional middle-click zone
                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height

                    if showCenterZone {
                        let zoneWidth = w * (0.62 - 0.38)
                        let zoneHeight = h * 0.72
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.accentColor.opacity(0.09))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(
                                        Color.accentColor.opacity(0.35),
                                        style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                                    )
                            )
                            .frame(width: zoneWidth, height: zoneHeight)
                            .position(x: w * 0.5, y: h * 0.38)
                    }

                    Image(systemName: "apple.logo")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(.tertiary.opacity(0.7))
                        .position(x: w * 0.5, y: h * 0.62)

                    // Small mouse glyph near the lower center
                    Image(systemName: "computermouse")
                        .font(.system(size: 18, weight: .light))
                        .foregroundStyle(.tertiary)
                        .position(x: w * 0.5, y: h * 0.76)

                    // Live finger contacts (x: 0..1 left-to-right, y: 0..1 bottom-to-top)
                    ForEach(touches) { touch in
                        let posX = CGFloat(touch.x) * (w - 28) + 14
                        let posY = (1.0 - CGFloat(touch.y)) * (h - 32) + 16
                        let diameter = CGFloat(min(max(touch.size * 18 + 18, 20), 38))

                        ZStack {
                            Circle()
                                .fill(isEnabled ? Color.accentColor.opacity(0.28) : Color.secondary.opacity(0.25))
                                .frame(width: diameter + 10, height: diameter + 10)

                            Circle()
                                .fill(isEnabled ? Color.accentColor : Color.secondary)
                                .frame(width: diameter, height: diameter)
                                .shadow(color: Color.accentColor.opacity(0.4), radius: 6)
                        }
                        .position(x: posX, y: posY)
                    }
                }
                .clipShape(Capsule(style: .continuous))
            }
            .frame(width: 148, height: 256)

            HStack(spacing: 6) {
                Circle()
                    .fill(touches.isEmpty ? Color.secondary.opacity(0.4) : Color.accentColor)
                    .frame(width: 7, height: 7)
                Text(touches.isEmpty ? "Chưa chạm ngón tay" : "Đang chạm: \(touches.count) ngón")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            if let deviceName {
                HStack(spacing: 4) {
                    Image(systemName: "apple.logo")
                        .font(.caption2)
                    Text(deviceName)
                        .font(.caption2)
                }
                .foregroundStyle(.tertiary)
            }
        }
    }
}
