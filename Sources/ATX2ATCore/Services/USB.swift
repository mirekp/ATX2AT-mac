// SPDX-License-Identifier: MIT

import Foundation
import IOKit
import IOKit.serial

public enum USB {
    static let vendor = 0x2341
    static let converter = 0x8037   // Arduino Micro
    static let bootloader = 0x0037

    public static func converterPort() -> String? { port(product: converter) }
    public static func bootloaderPort() -> String? { port(product: bootloader) }

    private static func port(product: Int) -> String? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(kIOSerialBSDServiceValue),
                                           &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            func parent(_ key: String) -> Int? {
                IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString, kCFAllocatorDefault,
                    IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)) as? Int
            }
            if parent("idVendor") == vendor, parent("idProduct") == product {
                return IORegistryEntryCreateCFProperty(service, kIOCalloutDeviceKey as CFString,
                                                       kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
            }
        }
        return nil
    }
}
