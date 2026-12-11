import Foundation

enum AppEnvironment: String, Sendable {
    case dev
    case release

    static var current: AppEnvironment {
        #if DEBUG || DEV
        return .dev
        #else
        return .release
        #endif
    }

    var isDev: Bool {
        self == .dev
    }

    var displayName: String {
        switch self {
        case .dev: return "Magi Dev"
        case .release: return "Magi"
        }
    }

    var badgeTitle: String? {
        switch self {
        case .dev: return "DEV"
        case .release: return nil
        }
    }

    var bundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? (isDev ? "com.sasuke.Magi.dev" : "com.sasuke.Magi")
    }

    var siblingBundleIdentifier: String {
        isDev ? "com.sasuke.Magi" : "com.sasuke.Magi.dev"
    }

    var siblingDisplayName: String {
        isDev ? "Magi" : "Magi Dev"
    }

    var shortVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.1"
    }

    var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    var isBeta: Bool {
        !isDev && shortVersion.hasPrefix("0.")
    }

    var versionSummary: String {
        if isDev {
            return "v\(shortVersion) (\(buildNumber)) • DEV"
        }
        if isBeta {
            return "v\(shortVersion) (\(buildNumber)) • Beta"
        }
        return "v\(shortVersion) (\(buildNumber))"
    }
}
