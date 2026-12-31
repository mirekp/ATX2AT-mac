// SPDX-License-Identifier: MIT

public struct FirmwareVersion: Comparable, CustomStringConvertible, Sendable {
    public let major: Int
    public let minor: Int
    public init(_ major: Int, _ minor: Int) { self.major = major; self.minor = minor }
    public var description: String { "\(major).\(minor)" }
    public static func < (a: Self, b: Self) -> Bool { (a.major, a.minor) < (b.major, b.minor) }
    /// The version of Firmware/ucafw121.hex.
    public static let bundled = FirmwareVersion(1, 21)
}
