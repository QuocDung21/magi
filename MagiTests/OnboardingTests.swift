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

    @MainActor
    func testAppLanguageDefaultsToSystemPersistsUpdatesActiveLocaleAndSurvivesDefaultReset() {
        let suiteName = "com.sasuke.Magi.LanguageTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to create isolated UserDefaults suite")
            return
        }
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            AppLanguage.setActiveLanguage(.system)
        }

        let settings = GestureSettings(defaults: defaults)
        XCTAssertEqual(settings.appLanguage, .system)
        XCTAssertNil(defaults.persistentDomain(forName: suiteName)?["AppleLanguages"])

        var callbackCount = 0
        settings.onLanguageChanged = {
            callbackCount += 1
        }

        settings.appLanguage = .english
        XCTAssertEqual(callbackCount, 1)
        XCTAssertEqual(defaults.string(forKey: "appLanguage"), "en")
        XCTAssertEqual(defaults.stringArray(forKey: "AppleLanguages"), ["en"])
        XCTAssertEqual(AppLanguage.activeLocale.identifier, "en")

        let reloaded = GestureSettings(defaults: defaults)
        XCTAssertEqual(reloaded.appLanguage, .english)

        // Restoring gesture defaults must preserve the user's chosen language
        reloaded.restoreRecommendedDefaults()
        XCTAssertEqual(reloaded.appLanguage, .english)

        reloaded.appLanguage = .vietnamese
        XCTAssertEqual(defaults.stringArray(forKey: "AppleLanguages"), ["vi"])
        XCTAssertEqual(AppLanguage.activeLocale.identifier, "vi")

        reloaded.appLanguage = .system
        XCTAssertNil(defaults.persistentDomain(forName: suiteName)?["AppleLanguages"])
    }
}
