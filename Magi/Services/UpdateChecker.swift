import AppKit
import Combine
import Foundation

struct SemanticVersion: Comparable, Equatable, Sendable {
    let major: Int
    let minor: Int
    let patch: Int
    let prerelease: [String]

    init?(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.hasPrefix("v") || trimmed.hasPrefix("V")
            ? String(trimmed.dropFirst())
            : trimmed
        guard !stripped.isEmpty else { return nil }

        // Strip build metadata (+...) if present
        let withoutBuild = stripped.split(separator: "+", maxSplits: 1).first.map(String.init) ?? stripped
        let parts = withoutBuild.split(separator: "-", maxSplits: 1).map(String.init)
        let coreParts = parts[0].split(separator: ".").compactMap { Int($0) }
        guard !coreParts.isEmpty else { return nil }

        self.major = coreParts[0]
        self.minor = coreParts.count > 1 ? coreParts[1] : 0
        self.patch = coreParts.count > 2 ? coreParts[2] : 0
        self.prerelease = parts.count > 1
            ? parts[1].split(separator: ".").map(String.init)
            : []
    }

    static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        // A release without prerelease tag is newer than one with prerelease (e.g. 1.0.0 > 1.0.0-beta.1)
        if lhs.prerelease.isEmpty && rhs.prerelease.isEmpty { return false }
        if lhs.prerelease.isEmpty { return false }
        if rhs.prerelease.isEmpty { return true }

        let count = min(lhs.prerelease.count, rhs.prerelease.count)
        for i in 0..<count {
            let l = lhs.prerelease[i]
            let r = rhs.prerelease[i]
            if l == r { continue }
            if let lNum = Int(l), let rNum = Int(r) {
                return lNum < rNum
            }
            return l.localizedStandardCompare(r) == .orderedAscending
        }
        return lhs.prerelease.count < rhs.prerelease.count
    }
}

struct ReleaseUpdateInfo: Equatable, Sendable {
    let versionTag: String
    let releaseName: String
    let releaseNotes: String
    let downloadURL: URL
    let releasePageURL: URL
    let isPrerelease: Bool
}

enum UpdateCheckStatus: Equatable, Sendable {
    case idle
    case checking
    case upToDate(latestVersion: String)
    case available(ReleaseUpdateInfo)
    case failed(String)
}

@MainActor
final class UpdateChecker: ObservableObject {
    static let defaultRepository = "QuocDung21/magi"
    private static let autoCheckKey = "autoCheckForUpdates"
    private static let lastCheckKey = "lastUpdateCheckTimestamp"
    private static let autoCheckIntervalSeconds: TimeInterval = 24 * 60 * 60

    @Published private(set) var status: UpdateCheckStatus = .idle
    @Published var autoCheckEnabled: Bool {
        didSet {
            guard autoCheckEnabled != oldValue else { return }
            defaults.set(autoCheckEnabled, forKey: Self.autoCheckKey)
        }
    }

    var availableUpdate: ReleaseUpdateInfo? {
        if case .available(let info) = status { return info }
        return nil
    }

    private let repository: String
    private let currentVersionString: String
    private let defaults: UserDefaults
    private var checkTask: Task<Void, Never>?

    init(
        repository: String = UpdateChecker.defaultRepository,
        currentVersion: String = AppEnvironment.current.shortVersion,
        defaults: UserDefaults = .standard
    ) {
        self.repository = repository
        self.currentVersionString = currentVersion
        self.defaults = defaults
        if defaults.object(forKey: Self.autoCheckKey) == nil {
            self.autoCheckEnabled = true
        } else {
            self.autoCheckEnabled = defaults.bool(forKey: Self.autoCheckKey)
        }
    }

    deinit {
        checkTask?.cancel()
    }

    func checkOnLaunchIfNeeded() {
        guard autoCheckEnabled else { return }
        let lastCheck = defaults.double(forKey: Self.lastCheckKey)
        let now = Date().timeIntervalSince1970
        guard now - lastCheck >= Self.autoCheckIntervalSeconds else { return }
        checkForUpdates(userInitiated: false)
    }

    func checkForUpdates(userInitiated: Bool) {
        checkTask?.cancel()
        status = .checking

        let repo = repository
        let currentVersion = currentVersionString

        checkTask = Task { [weak self] in
            do {
                let release = try await Self.fetchLatestRelease(repository: repo)
                guard !Task.isCancelled, let self else { return }
                self.defaults.set(Date().timeIntervalSince1970, forKey: Self.lastCheckKey)
                self.status = Self.evaluate(release: release, currentVersion: currentVersion)
            } catch {
                guard !Task.isCancelled, let self else { return }
                if userInitiated {
                    self.status = .failed(error.localizedDescription)
                } else {
                    self.status = .idle
                }
            }
        }
    }

    func openDownloadPage() {
        guard let update = availableUpdate else { return }
        NSWorkspace.shared.open(update.downloadURL)
    }

    func openReleaseNotesPage() {
        guard let update = availableUpdate else { return }
        NSWorkspace.shared.open(update.releasePageURL)
    }

    // MARK: - Pure Testable Helpers

    struct GitHubReleasePayload: Decodable, Sendable {
        struct Asset: Decodable, Sendable {
            let name: String
            let browserDownloadURL: String

            enum CodingKeys: String, CodingKey {
                case name
                case browserDownloadURL = "browser_download_url"
            }
        }

        let tagName: String
        let name: String?
        let body: String?
        let htmlURL: String
        let prerelease: Bool
        let draft: Bool
        let assets: [Asset]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case name
            case body
            case htmlURL = "html_url"
            case prerelease
            case draft
            case assets
        }
    }

    nonisolated static func preferredDownloadURL(from release: GitHubReleasePayload) -> URL? {
        if let dmg = release.assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") }),
           let url = URL(string: dmg.browserDownloadURL) {
            return url
        }
        if let zip = release.assets.first(where: { $0.name.lowercased().hasSuffix(".zip") }),
           let url = URL(string: zip.browserDownloadURL) {
            return url
        }
        return URL(string: release.htmlURL)
    }

    nonisolated static func evaluate(
        release: GitHubReleasePayload,
        currentVersion: String
    ) -> UpdateCheckStatus {
        guard let releasePageURL = URL(string: release.htmlURL),
              let downloadURL = preferredDownloadURL(from: release)
        else {
            return .failed(AppLanguage.localized("Không đọc được địa chỉ tải bản cập nhật."))
        }

        if let current = SemanticVersion(currentVersion),
           let latest = SemanticVersion(release.tagName) {
            if latest > current {
                let info = ReleaseUpdateInfo(
                    versionTag: release.tagName,
                    releaseName: release.name?.isEmpty == false ? release.name! : release.tagName,
                    releaseNotes: (release.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                    downloadURL: downloadURL,
                    releasePageURL: releasePageURL,
                    isPrerelease: release.prerelease
                )
                return .available(info)
            }
            return .upToDate(latestVersion: release.tagName)
        }

        // Fallback string check if tag isn't standard SemVer
        if release.tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV")) != currentVersion {
            let info = ReleaseUpdateInfo(
                versionTag: release.tagName,
                releaseName: release.name?.isEmpty == false ? release.name! : release.tagName,
                releaseNotes: (release.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                downloadURL: downloadURL,
                releasePageURL: releasePageURL,
                isPrerelease: release.prerelease
            )
            return .available(info)
        }
        return .upToDate(latestVersion: release.tagName)
    }

    private nonisolated static func fetchLatestRelease(repository: String) async throws -> GitHubReleasePayload {
        // Query /releases?per_page=5 so both stable releases and beta pre-releases are discovered cleanly.
        guard let url = URL(string: "https://api.github.com/repos/\(repository)/releases?per_page=5") else {
            throw UpdateCheckError.invalidURL
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Magi-macOS", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UpdateCheckError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw UpdateCheckError.httpStatus(http.statusCode)
        }

        let releases = try JSONDecoder().decode([GitHubReleasePayload].self, from: data)
        guard let latest = releases.first(where: { !$0.draft }) else {
            throw UpdateCheckError.noReleasePublished
        }
        return latest
    }
}

enum UpdateCheckError: LocalizedError {
    case invalidURL
    case invalidResponse
    case httpStatus(Int)
    case noReleasePublished

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return AppLanguage.localized("Địa chỉ kiểm tra cập nhật không hợp lệ.")
        case .invalidResponse:
            return AppLanguage.localized("Phản hồi từ máy chủ cập nhật không hợp lệ.")
        case .httpStatus(let code):
            return AppLanguage.localized("Không thể kiểm tra cập nhật (HTTP \(code)).")
        case .noReleasePublished:
            return AppLanguage.localized("Chưa có bản phát hành nào trên GitHub.")
        }
    }
}
