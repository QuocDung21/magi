import Foundation
import XCTest

@MainActor
final class UpdateCheckerTests: XCTestCase {
    func testSemanticVersionComparisonHandlesStableBetaAndVPrefix() throws {
        let beta1 = try XCTUnwrap(SemanticVersion("v0.0.1-beta.1"))
        let beta2 = try XCTUnwrap(SemanticVersion("0.0.1-beta.2"))
        let stable001 = try XCTUnwrap(SemanticVersion("v0.0.1"))
        let stable010 = try XCTUnwrap(SemanticVersion("0.1.0"))
        let stable100 = try XCTUnwrap(SemanticVersion("1.0.0"))

        XCTAssertTrue(beta1 < beta2)
        XCTAssertTrue(beta2 < stable001)
        XCTAssertTrue(stable001 < stable010)
        XCTAssertTrue(stable010 < stable100)
        XCTAssertEqual(SemanticVersion("v0.0.1"), SemanticVersion("0.0.1"))
    }

    func testEvaluatePrefersDMGAssetAndDetectsNewerRelease() {
        let release = UpdateChecker.GitHubReleasePayload(
            tagName: "v0.0.2-beta.1",
            name: "Magi v0.0.2-beta.1",
            body: "Bug fixes and improvements",
            htmlURL: "https://github.com/QuocDung21/magi/releases/tag/v0.0.2-beta.1",
            prerelease: true,
            draft: false,
            assets: [
                .init(name: "Magi-0.0.2-beta.1-arm64.zip", browserDownloadURL: "https://example.com/Magi.zip"),
                .init(name: "Magi-0.0.2-beta.1-arm64.dmg", browserDownloadURL: "https://example.com/Magi.dmg")
            ]
        )

        let result = UpdateChecker.evaluate(release: release, currentVersion: "0.0.1-beta.1")
        guard case .available(let info) = result else {
            XCTFail("Expected .available, got \(result)")
            return
        }
        XCTAssertEqual(info.versionTag, "v0.0.2-beta.1")
        XCTAssertEqual(info.downloadURL.absoluteString, "https://example.com/Magi.dmg")
        XCTAssertTrue(info.isPrerelease)

        let upToDate = UpdateChecker.evaluate(release: release, currentVersion: "0.0.2-beta.1")
        XCTAssertEqual(upToDate, .upToDate(latestVersion: "v0.0.2-beta.1"))
    }

    func testAutoCheckPreferencePersistsInUserDefaults() {
        let suiteName = "com.sasuke.MagiTests.UpdateChecker.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let checker = UpdateChecker(currentVersion: "0.0.1", defaults: defaults)
        XCTAssertTrue(checker.autoCheckEnabled)

        checker.autoCheckEnabled = false
        let reloaded = UpdateChecker(currentVersion: "0.0.1", defaults: defaults)
        XCTAssertFalse(reloaded.autoCheckEnabled)
    }
}
