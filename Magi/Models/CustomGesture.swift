import Foundation

struct NormalizedTouchPoint: Codable, Equatable, Hashable, Sendable {
    let x: Double
    let y: Double
}

struct CustomGesture: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: UUID
    var name: String
    var isEnabled: Bool
    var fingerCount: Int
    var templatePoints: [NormalizedTouchPoint]
    var matchThreshold: Double
    var action: GestureAction
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = true,
        fingerCount: Int,
        templatePoints: [NormalizedTouchPoint],
        matchThreshold: Double = CustomGestureMatcher.defaultMatchThreshold,
        action: GestureAction,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.fingerCount = min(max(fingerCount, 1), 4)
        self.templatePoints = templatePoints
        self.matchThreshold = min(max(matchThreshold, 0.55), 0.95)
        self.action = action
        self.createdAt = createdAt
    }

    var fingerBadgeText: String {
        "\(fingerCount)F"
    }
}

enum CustomGestureStore {
    private static let storageKey = "customGesturesV1"

    static func load(from defaults: UserDefaults) -> [CustomGesture] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([CustomGesture].self, from: data)
        else {
            return []
        }
        return decoded
    }

    static func save(_ gestures: [CustomGesture], to defaults: UserDefaults) {
        if gestures.isEmpty {
            defaults.removeObject(forKey: storageKey)
            return
        }
        if let data = try? JSONEncoder().encode(gestures) {
            defaults.set(data, forKey: storageKey)
        }
    }
}
