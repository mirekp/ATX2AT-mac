// SPDX-License-Identifier: MIT

import Foundation

/// The converter took the command, but the power did not come on.
public enum PowerError: LocalizedError {
    case noSupply, switchedOff

    public var errorDescription: String? {
        switch self {
        case .noSupply: "No power from the ATX supply. Check that it is connected and switched on."
        case .switchedOff: "The converter switched off again. Check the current limits."
        }
    }
}

public struct DeviceError: LocalizedError {
    public let errorDescription: String?
    public init(_ message: String) { errorDescription = message }
    static func posix(_ what: String) -> DeviceError { .init("\(what): \(String(cString: strerror(errno)))") }
}
