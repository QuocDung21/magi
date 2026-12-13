import AppKit
import AudioToolbox
import Combine
import CoreAudio
import Foundation
import os

enum ClickSoundStyle: String, CaseIterable, Identifiable, Sendable {
    case softTick
    case magicClick
    case mechanical
    case glassTap
    case pop

    var id: String { rawValue }

    var title: String {
        switch self {
        case .softTick: return AppLanguage.localized("Nhẹ nhàng (Soft Tick)")
        case .magicClick: return AppLanguage.localized("Click chuột (Mouse Click)")
        case .mechanical: return AppLanguage.localized("Phím cơ (Thock)")
        case .glassTap: return AppLanguage.localized("Thủy tinh (Glass Tap)")
        case .pop: return AppLanguage.localized("Pop nhẹ (Subtle Pop)")
        }
    }
}

struct AudioOutputRoute: Equatable, Sendable {
    let isHeadphones: Bool
    let deviceName: String?

    static let none = AudioOutputRoute(isHeadphones: false, deviceName: nil)
}

enum HeadphoneRouteClassifier {
    static let dataSourceHeadphones: UInt32 = 0x6864_706E // 'hdpn'
    static let dataSourceInternalSpeaker: UInt32 = 0x6973_706B // 'ispk'

    static func isHeadphoneOutput(
        transportType: UInt32,
        dataSource: UInt32?,
        deviceName: String?
    ) -> Bool {
        let lowerName = (deviceName ?? "").lowercased()

        let explicitHeadphoneKeywords = [
            "headphone", "headset", "airpods", "earpods", "earphone", "earbud", "buds",
            "beats", "tai nghe", "wh-1000", "wf-1000", "quietcomfort", "qc35", "qc45",
            "momentum", "hd 6", "hd6", "dt 770", "dt 990", "ath-m"
        ]
        let explicitSpeakerKeywords = [
            "speaker", "homepod", "soundbar", "loa", "tv", "display", "monitor"
        ]
        let nameLooksLikeHeadphones = explicitHeadphoneKeywords.contains { lowerName.contains($0) }
        let nameLooksLikeSpeaker = explicitSpeakerKeywords.contains { lowerName.contains($0) }

        switch transportType {
        case kAudioDeviceTransportTypeBuiltIn:
            if let dataSource {
                if dataSource == dataSourceHeadphones { return true }
                if dataSource == dataSourceInternalSpeaker { return false }
            }
            return nameLooksLikeHeadphones && !nameLooksLikeSpeaker

        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            if nameLooksLikeSpeaker && !nameLooksLikeHeadphones {
                return false
            }
            return true

        case kAudioDeviceTransportTypeUSB, kAudioDeviceTransportTypeThunderbolt:
            if let dataSource, dataSource == dataSourceHeadphones {
                return true
            }
            return nameLooksLikeHeadphones && !nameLooksLikeSpeaker

        case kAudioDeviceTransportTypeHDMI,
             kAudioDeviceTransportTypeDisplayPort,
             kAudioDeviceTransportTypeAirPlay,
             kAudioDeviceTransportTypeVirtual,
             kAudioDeviceTransportTypeAggregate:
            return nameLooksLikeHeadphones && !nameLooksLikeSpeaker

        default:
            if let dataSource, dataSource == dataSourceHeadphones {
                return true
            }
            return nameLooksLikeHeadphones && !nameLooksLikeSpeaker
        }
    }
}

/// Event-driven CoreAudio headphone detector + zero-allocation tactile click sound player.
/// Idle CPU: 0% (no polling, no AVAudioEngine IO thread).
final class ClickSoundService: ObservableObject, @unchecked Sendable {
    static let volumeRange: ClosedRange<Double> = 0.05...1.0
    static let defaultVolume: Double = 0.35

    @MainActor @Published private(set) var currentRoute: AudioOutputRoute = .none

    private let stateLock = OSAllocatedUnfairLock<AudioOutputRoute>(initialState: .none)
    private let listenerQueue = DispatchQueue(label: "com.sasuke.Magi.ClickSound.AudioRoute", qos: .utility)

    private var isStarted = false
    private var defaultDeviceListenerBlock: AudioObjectPropertyListenerBlock?
    private var monitoredOutputDeviceID: AudioDeviceID = kAudioObjectUnknown
    private var dataSourceListenerBlock: AudioObjectPropertyListenerBlock?

    // Pre-allocated 3-slot pool for the currently selected style (rebuilt lazily only when style changes)
    @MainActor private var cachedPoolStyle: ClickSoundStyle?
    @MainActor private var soundPool: [NSSound] = []
    @MainActor private var nextSoundIndex: Int = 0

    nonisolated var isHeadphoneOutputActive: Bool {
        stateLock.withLock(\.isHeadphones)
    }

    init() {}

    deinit {
        stop()
    }

    func start() {
        listenerQueue.sync {
            guard !isStarted else { return }
            isStarted = true
            installDefaultOutputListenerLocked()
            refreshCurrentRouteLocked()
        }
    }

    func stop() {
        listenerQueue.sync {
            guard isStarted else { return }
            isStarted = false
            removeDataSourceListenerLocked()
            removeDefaultOutputListenerLocked()
            stateLock.withLock { $0 = .none }
        }
        Task { @MainActor [weak self] in
            self?.currentRoute = .none
            self?.soundPool.removeAll()
            self?.cachedPoolStyle = nil
        }
    }

    /// Plays a tactile click ONLY if a headphone output is currently active.
    func playTapClickIfHeadphonesConnected(style: ClickSoundStyle = .softTick, volume: Double = defaultVolume) {
        guard stateLock.withLock(\.isHeadphones) else { return }
        playClickNow(style: style, volume: volume)
    }

    /// Plays the click sound immediately (used by the "Nghe thử" button in Settings).
    func playPreviewClick(style: ClickSoundStyle = .softTick, volume: Double = defaultVolume) {
        playClickNow(style: style, volume: volume)
    }

    private func playClickNow(style: ClickSoundStyle, volume: Double) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return
        }
        let clampedVolume = Float(min(max(volume, Self.volumeRange.lowerBound), Self.volumeRange.upperBound))
        Task { @MainActor [weak self] in
            self?.playPooledSoundOnMain(style: style, volume: clampedVolume)
        }
    }

    @MainActor
    private func playPooledSoundOnMain(style: ClickSoundStyle, volume: Float) {
        if cachedPoolStyle != style || soundPool.isEmpty {
            let wavData = Self.makeTactileClickWAV(style: style)
            soundPool = (0..<3).compactMap { _ in NSSound(data: wavData) }
            cachedPoolStyle = style
            nextSoundIndex = 0
        }
        guard !soundPool.isEmpty else { return }
        let sound = soundPool[nextSoundIndex % soundPool.count]
        nextSoundIndex = (nextSoundIndex + 1) % soundPool.count
        if sound.isPlaying {
            sound.stop()
        }
        sound.volume = volume
        sound.play()
    }

    // MARK: - CoreAudio Route Monitoring (Event-Driven, Zero Polling)

    private func installDefaultOutputListenerLocked() {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.refreshCurrentRouteLocked()
        }
        let status = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            listenerQueue,
            block
        )
        if status == noErr {
            defaultDeviceListenerBlock = block
        }
    }

    private func removeDefaultOutputListenerLocked() {
        guard let block = defaultDeviceListenerBlock else { return }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            listenerQueue,
            block
        )
        defaultDeviceListenerBlock = nil
    }

    private func installDataSourceListenerLocked(for deviceID: AudioDeviceID) {
        guard deviceID != kAudioObjectUnknown else { return }
        if monitoredOutputDeviceID == deviceID && dataSourceListenerBlock != nil {
            return
        }
        removeDataSourceListenerLocked()

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDataSource,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return }

        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.refreshCurrentRouteLocked()
        }
        let status = AudioObjectAddPropertyListenerBlock(
            deviceID,
            &address,
            listenerQueue,
            block
        )
        if status == noErr {
            monitoredOutputDeviceID = deviceID
            dataSourceListenerBlock = block
        }
    }

    private func removeDataSourceListenerLocked() {
        guard monitoredOutputDeviceID != kAudioObjectUnknown,
              let block = dataSourceListenerBlock
        else { return }

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDataSource,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(
            monitoredOutputDeviceID,
            &address,
            listenerQueue,
            block
        )
        monitoredOutputDeviceID = kAudioObjectUnknown
        dataSourceListenerBlock = nil
    }

    private func refreshCurrentRouteLocked() {
        let deviceID = Self.defaultOutputDeviceID()
        installDataSourceListenerLocked(for: deviceID)

        let route: AudioOutputRoute
        if deviceID == kAudioObjectUnknown {
            route = .none
        } else {
            let transport = Self.transportType(for: deviceID)
            let dataSource = Self.outputDataSource(for: deviceID)
            let name = Self.deviceName(for: deviceID)
            let isHeadphones = HeadphoneRouteClassifier.isHeadphoneOutput(
                transportType: transport,
                dataSource: dataSource,
                deviceName: name
            )
            route = AudioOutputRoute(isHeadphones: isHeadphones, deviceName: name)
        }

        let previous = stateLock.withLock { current -> AudioOutputRoute in
            let old = current
            current = route
            return old
        }
        guard route != previous else { return }

        Task { @MainActor [weak self] in
            self?.currentRoute = route
        }
    }

    private static func defaultOutputDeviceID() -> AudioDeviceID {
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        return status == noErr ? deviceID : AudioDeviceID(kAudioObjectUnknown)
    }

    private static func transportType(for deviceID: AudioDeviceID) -> UInt32 {
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &transport)
        return status == noErr ? transport : 0
    }

    private static func outputDataSource(for deviceID: AudioDeviceID) -> UInt32? {
        var dataSource: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDataSource,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return nil }
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &dataSource)
        return status == noErr ? dataSource : nil
    }

    private static func deviceName(for deviceID: AudioDeviceID) -> String? {
        var unmanagedName: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &unmanagedName)
        guard status == noErr, let cfName = unmanagedName?.takeRetainedValue() else {
            return nil
        }
        return cfName as String
    }

    // MARK: - In-Memory Tactile Click WAV Synthesis

    static func makeTactileClickWAV(style: ClickSoundStyle = .softTick) -> Data {
        let sampleRate = 44_100
        let sampleCount: Int
        switch style {
        case .softTick: sampleCount = 530   // ~12ms
        case .magicClick: sampleCount = 720 // ~16ms
        case .mechanical: sampleCount = 960 // ~22ms
        case .glassTap: sampleCount = 820   // ~18.5ms
        case .pop: sampleCount = 880        // ~20ms
        }

        var pcm = [Int16](repeating: 0, count: sampleCount)
        // Deterministic LCG for tiny crisp transient noise in mouse/mechanical clicks
        var rngState: UInt64 = 0x5DEECE66D
        func nextNoise() -> Double {
            rngState = rngState &* 6364136223846793005 &+ 1442695040888963407
            let norm = Double((rngState >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
            return norm * 2.0 - 1.0
        }

        var popPhase: Double = 0.0

        for i in 0..<sampleCount {
            let t = Double(i) / Double(sampleRate)
            let sample: Double

            switch style {
            case .softTick:
                let attack = min(1.0, Double(i) / 14.0)
                let decay = exp(-t * 460.0)
                let primary = sin(2.0 * .pi * 1_650.0 * t)
                let harmonic = 0.45 * sin(2.0 * .pi * 3_400.0 * t) * exp(-t * 900.0)
                sample = attack * decay * (primary + harmonic) * 0.65

            case .magicClick:
                // Sharp microswitch snap + subtle 2.6ms secondary settle impulse
                let attack = min(1.0, Double(i) / 6.0)
                let snap = exp(-t * 820.0) * (0.7 * sin(2.0 * .pi * 2_450.0 * t) + 0.35 * nextNoise())
                let t2 = t - 0.0026
                let settle = t2 > 0
                    ? exp(-t2 * 700.0) * 0.48 * sin(2.0 * .pi * 1_350.0 * t2)
                    : 0.0
                sample = attack * (snap + settle) * 0.78

            case .mechanical:
                // Warm low-mid thock body + crisp top transient
                let attack = min(1.0, Double(i) / 10.0)
                let body = exp(-t * 240.0) * sin(2.0 * .pi * 480.0 * t)
                let mid = 0.55 * exp(-t * 480.0) * sin(2.0 * .pi * 1_150.0 * t)
                let top = 0.32 * exp(-t * 1_100.0) * (sin(2.0 * .pi * 2_800.0 * t) + 0.4 * nextNoise())
                sample = attack * (body + mid + top) * 0.58

            case .glassTap:
                // Clean crystalline high-frequency tap
                let attack = min(1.0, Double(i) / 12.0)
                let f1 = exp(-t * 320.0) * sin(2.0 * .pi * 2_750.0 * t)
                let f2 = 0.45 * exp(-t * 520.0) * sin(2.0 * .pi * 4_180.0 * t)
                sample = attack * (f1 + f2) * 0.55

            case .pop:
                // Rounded pitch-dropping bubble pop (980 Hz -> 380 Hz)
                let attack = min(1.0, Double(i) / 18.0)
                let decay = exp(-t * 250.0)
                let freq = 380.0 + 600.0 * exp(-t * 220.0)
                popPhase += 2.0 * .pi * freq / Double(sampleRate)
                sample = attack * decay * sin(popPhase) * 0.75
            }

            let clamped = max(-1.0, min(1.0, sample))
            pcm[i] = Int16(clamped * Double(Int16.max))
        }

        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let byteRate = UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign = numChannels * (bitsPerSample / 8)
        let dataSize = UInt32(sampleCount * MemoryLayout<Int16>.size)
        let riffSize = 36 + dataSize

        var data = Data(capacity: 44 + Int(dataSize))
        func appendLE<T: FixedWidthInteger>(_ value: T) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        data.append(contentsOf: "RIFF".utf8)
        appendLE(riffSize)
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        appendLE(UInt32(16))
        appendLE(UInt16(1)) // PCM
        appendLE(numChannels)
        appendLE(UInt32(sampleRate))
        appendLE(byteRate)
        appendLE(blockAlign)
        appendLE(bitsPerSample)
        data.append(contentsOf: "data".utf8)
        appendLE(dataSize)
        pcm.withUnsafeBufferPointer { buffer in
            data.append(buffer)
        }
        return data
    }
}
