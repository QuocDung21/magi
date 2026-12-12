import Foundation
import XCTest

final class OnboardingTests: XCTestCase {
    @MainActor
    func testOnboardingCompletionDefaultsToFalsePersistsAndSurvivesDefaultReset() {
        let suiteName = "com.sasuke.Magi.OnboardingTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to create isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = GestureSettings(defaults: defaults)
        XCTAssertFalse(settings.hasCompletedOnboarding)

        settings.hasCompletedOnboarding = true

        let reloaded = GestureSettings(defaults: defaults)
        XCTAssertTrue(reloaded.hasCompletedOnboarding)

        // Restoring gesture defaults should not force first-run onboarding again
        reloaded.restoreRecommendedDefaults()
        XCTAssertTrue(reloaded.hasCompletedOnboarding)
    }
}
