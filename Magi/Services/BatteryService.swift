import CoreFoundation
import Foundation
import IOKit

enum BatteryService {
    static func batteryPercent(for service: io_service_t) -> Int? {
        guard service != IO_OBJECT_NULL,
              let value = IORegistryEntrySearchCFProperty(
                service,
                kIOServicePlane,
                "BatteryPercent" as CFString,
                kCFAllocatorDefault,
                IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
              ) as? NSNumber
        else {
            return nil
        }

        let percent = value.intValue
        return (0...100).contains(percent) ? percent : nil
    }
}
