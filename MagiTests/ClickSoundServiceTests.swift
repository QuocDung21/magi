import CoreAudio
import XCTest

final class ClickSoundServiceTests: XCTestCase {
    func testBuiltInInternalSpeakersAreNotHeadphones() {
        XCTAssertFalse(
            HeadphoneRouteClassifier.isHeadphoneOutput(
                transportType: kAudioDeviceTransportTypeBuiltIn,
                dataSource: HeadphoneRouteClassifier.dataSourceInternalSpeaker,
                deviceName: "MacBook Pro Speakers"
            )
        )
    }

    func testBuiltIn35mmHeadphoneJackIsHeadphones() {
        XCTAssertTrue(
            HeadphoneRouteClassifier.isHeadphoneOutput(
                transportType: kAudioDeviceTransportTypeBuiltIn,
                dataSource: HeadphoneRouteClassifier.dataSourceHeadphones,
                deviceName: "External Headphones"
            )
        )
    }

    func testBluetoothAirPodsAreHeadphones() {
        XCTAssertTrue(
            HeadphoneRouteClassifier.isHeadphoneOutput(
                transportType: kAudioDeviceTransportTypeBluetooth,
                dataSource: nil,
                deviceName: "AirPods Pro"
            )
        )
    }

    func testBluetoothSpeakerIsNotHeadphones() {
        XCTAssertFalse(
            HeadphoneRouteClassifier.isHeadphoneOutput(
                transportType: kAudioDeviceTransportTypeBluetooth,
                dataSource: nil,
                deviceName: "JBL Flip Speaker"
            )
        )
    }

    func testUSBHeadsetIsHeadphones() {
        XCTAssertTrue(
            HeadphoneRouteClassifier.isHeadphoneOutput(
                transportType: kAudioDeviceTransportTypeUSB,
                dataSource: nil,
                deviceName: "USB-C Gaming Headset"
            )
        )
    }

    func testHDMIMonitorAudioIsNotHeadphones() {
        XCTAssertFalse(
            HeadphoneRouteClassifier.isHeadphoneOutput(
                transportType: kAudioDeviceTransportTypeHDMI,
                dataSource: nil,
                deviceName: "LG UltraFine Display"
            )
        )
    }

    func testTapClickSoundTriggersOnlyForTapClicks() {
        XCTAssertTrue(GestureEngine.shouldPlayTapClickSound(for: .tapLeftClick, overrideAction: nil))
        XCTAssertTrue(GestureEngine.shouldPlayTapClickSound(for: .tapRightClick, overrideAction: nil))
        XCTAssertTrue(GestureEngine.shouldPlayTapClickSound(for: .sideClickLeft, overrideAction: nil))
        XCTAssertTrue(GestureEngine.shouldPlayTapClickSound(for: .sideClickRight, overrideAction: nil))
        XCTAssertTrue(GestureEngine.shouldPlayTapClickSound(for: .tapMiddleClick, overrideAction: nil))
        XCTAssertTrue(GestureEngine.shouldPlayTapClickSound(for: .twoFingerLeftDragStart, overrideAction: nil))

        // Disabled override must not play click sound
        XCTAssertFalse(GestureEngine.shouldPlayTapClickSound(for: .tapLeftClick, overrideAction: .disabled))

        // Physical clicks and swipes/pinches must not play synthetic tap-click sound
        XCTAssertFalse(GestureEngine.shouldPlayTapClickSound(for: .clickThreeFingerMiddle, overrideAction: nil))
        XCTAssertFalse(GestureEngine.shouldPlayTapClickSound(for: .swipe2FBack, overrideAction: nil))
        XCTAssertFalse(GestureEngine.shouldPlayTapClickSound(for: .pinch2FZoomIn, overrideAction: nil))
    }

    func testAllSynthesizedClickSoundStylesProduceValidDistinctWAVs() {
        var uniquePayloads = Set<Data>()
        for style in ClickSoundStyle.allCases {
            let wav = ClickSoundService.makeTactileClickWAV(style: style)
            XCTAssertGreaterThan(wav.count, 44, "Style \(style) WAV too small")
            XCTAssertEqual(String(data: wav.prefix(4), encoding: .ascii), "RIFF")
            XCTAssertEqual(String(data: wav.subdata(in: 8..<12), encoding: .ascii), "WAVE")
            uniquePayloads.insert(wav)
        }
        XCTAssertEqual(uniquePayloads.count, ClickSoundStyle.allCases.count)
    }

    @MainActor
    func testHeadphoneClickSoundSettingDefaultsToFalseAndPersists() {
        let suiteName = "com.sasuke.Magi.ClickSoundSettingsTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to create isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = GestureSettings(defaults: defaults)
        XCTAssertFalse(settings.headphoneClickSoundEnabled)
        XCTAssertEqual(settings.headphoneClickSoundStyle, .softTick)
        XCTAssertEqual(settings.headphoneClickSoundVolume, ClickSoundService.defaultVolume, accuracy: 0.001)
        XCTAssertFalse(settings.currentSnapshot().headphoneClickSoundEnabled)

        settings.headphoneClickSoundEnabled = true
        settings.headphoneClickSoundStyle = .mechanical
        settings.headphoneClickSoundVolume = 0.75
        XCTAssertTrue(settings.currentSnapshot().headphoneClickSoundEnabled)
        XCTAssertEqual(settings.currentSnapshot().headphoneClickSoundStyle, .mechanical)
        XCTAssertEqual(settings.currentSnapshot().headphoneClickSoundVolume, 0.75, accuracy: 0.001)

        // Volume clamping
        settings.headphoneClickSoundVolume = 2.0
        XCTAssertEqual(settings.headphoneClickSoundVolume, ClickSoundService.volumeRange.upperBound, accuracy: 0.001)
        settings.headphoneClickSoundVolume = 0.0
        XCTAssertEqual(settings.headphoneClickSoundVolume, ClickSoundService.volumeRange.lowerBound, accuracy: 0.001)
        settings.headphoneClickSoundVolume = 0.65

        let reloaded = GestureSettings(defaults: defaults)
        XCTAssertTrue(reloaded.headphoneClickSoundEnabled)
        XCTAssertEqual(reloaded.headphoneClickSoundStyle, .mechanical)
        XCTAssertEqual(reloaded.headphoneClickSoundVolume, 0.65, accuracy: 0.001)

        reloaded.restoreRecommendedDefaults()
        XCTAssertFalse(reloaded.headphoneClickSoundEnabled)
        XCTAssertEqual(reloaded.headphoneClickSoundStyle, .softTick)
        XCTAssertEqual(reloaded.headphoneClickSoundVolume, ClickSoundService.defaultVolume, accuracy: 0.001)
    }
}
