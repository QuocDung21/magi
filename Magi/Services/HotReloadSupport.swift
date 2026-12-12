import Combine
import Foundation
import SwiftUI

enum HotReloadSupport {
    /// Loads InjectionNext's macOS injection bundle in Debug builds when installed.
    /// Completely compiled out in Release builds and skipped during unit tests.
    static func loadIfAvailable() {
        #if DEBUG
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return
        }
        let candidatePaths = [
            "/Applications/InjectionNext.app/Contents/Resources/macOSInjection.bundle",
            "/Applications/InjectionIII.app/Contents/Resources/macOSInjection.bundle"
        ]
        for path in candidatePaths where FileManager.default.fileExists(atPath: path) {
            if let bundle = Bundle(path: path), !bundle.isLoaded {
                bundle.load()
            }
            return
        }
        #endif
    }
}

#if DEBUG
@MainActor
final class InjectionObserver: ObservableObject {
    static let shared = InjectionObserver()
    @Published private(set) var injectionNumber: Int = 0
    private var observer: NSObjectProtocol?

    private init() {
        observer = NotificationCenter.default.addObserver(
            forName: Notification.Name("INJECTION_BUNDLE_NOTIFICATION"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.injectionNumber &+= 1
            }
        }
    }
}

@MainActor
@propertyWrapper
struct ObserveInjection: DynamicProperty {
    @ObservedObject private var observer = InjectionObserver.shared
    var wrappedValue: Int { observer.injectionNumber }
    init() {}
}

extension View {
    /// Type-erases the view in Debug builds so InjectionNext can hot-swap SwiftUI `body` layouts.
    func enableInjection() -> AnyView {
        AnyView(self)
    }
}
#else
@propertyWrapper
struct ObserveInjection: DynamicProperty {
    var wrappedValue: Int { 0 }
    init() {}
}

extension View {
    @inline(__always)
    func enableInjection() -> Self {
        self
    }
}
#endif
