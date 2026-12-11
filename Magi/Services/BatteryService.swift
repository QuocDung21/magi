import CoreFoundation
import Foundation
import IOKit

enum BatteryService {
    private static let serviceClasses = [
        "AppleDeviceManagementHIDEventService",
        "AppleHSBluetoothDevice",
        "BNBMouseDevice"
    ]

    static func batteryPercent(forProductName productName: String) -> Int? {
        for serviceClass in serviceClasses {
            var iterator: io_iterator_t = 0
            guard IOServiceGetMatchingServices(
                kIOMainPortDefault,
                IOServiceMatching(serviceClass),
                &iterator
            ) == KERN_SUCCESS else {
                continue
            }
            defer { IOObjectRelease(iterator) }

            var service = IOIteratorNext(iterator)
            while service != IO_OBJECT_NULL {
                defer {
                    IOObjectRelease(service)
                    service = IOIteratorNext(iterator)
                }

                var unmanagedProperties: Unmanaged<CFMutableDictionary>?
                guard IORegistryEntryCreateCFProperties(
                    service,
                    &unmanagedProperties,
                    kCFAllocatorDefault,
                    0
                ) == KERN_SUCCESS,
                let properties = unmanagedProperties?.takeRetainedValue() as? [String: Any],
                let product = properties["Product"] as? String,
                matches(product: product, expected: productName),
                let value = properties["BatteryPercent"] as? NSNumber
                else {
                    continue
                }

                let percent = value.intValue
                if (0...100).contains(percent) {
                    return percent
                }
            }
        }

        return nil
    }

    private static func matches(product: String, expected: String) -> Bool {
        product.localizedCaseInsensitiveCompare(expected) == .orderedSame ||
        (expected == "Apple Magic Mouse" && product.localizedCaseInsensitiveContains("Magic Mouse"))
    }
}
