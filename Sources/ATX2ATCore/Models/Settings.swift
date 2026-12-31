// SPDX-License-Identifier: MIT

/// The first 0x50 bytes of the converter's EEPROM.
public struct Settings: Equatable, Sendable {
    public enum Address {
        public static let screensaver: UInt8 = 0x03
        public static let slowBlow: UInt8 = 0x04
        public static let options: UInt8 = 0x05
        public static let limits: UInt8 = 0x10
    }
    public static let screensaverNever: UInt8 = 0xFF
    /// The values the app and the command line tool offer, in the units below.
    public static let screensaverChoices: [UInt8] = [1, 2, 5, 10, 15, 30, 60, 120, 240, screensaverNever]
    public static let slowBlowChoices: [UInt8] = [1, 2, 5, 7, 10, 15, 20, 25, 30, 40, 50]
    public static let size = 0x50

    public let bytes: [UInt8]

    public init?(frame: [UInt8]) {
        guard frame.count == Self.size + 4, frame[2] == Command.readEEPROM.rawValue else { return nil }
        bytes = Array(frame[3..<(3 + Self.size)])
    }

    public var firmware: FirmwareVersion { .init(Int(bytes[1]), Int(bytes[2])) }
    /// Minutes, or 0xFF for never.
    public var screensaver: UInt8 { bytes[Int(Address.screensaver)] }
    /// In 10 ms steps.
    public var slowBlow: UInt8 { bytes[Int(Address.slowBlow)] }
    public var isATSwitch: Bool { bytes[Int(Address.options)] & 1 == 1 }
    public func limit5V(slot: Int) -> Double { Double(bytes[0x10 + slot]) / 20 }
    public func limit12V(slot: Int) -> Double { Double(bytes[0x30 + slot]) / 20 }

    // Same formula as the firmware. 0x80 means no correction.
    private func calibration(_ address: Int) -> Double { 0.5 + Double(bytes[address]) / 256 }
    var cal5V: Double { calibration(0x0C) }
    var cal5A: Double { calibration(0x0D) }
    var cal12V: Double { calibration(0x0E) }
    var cal12A: Double { calibration(0x0F) }
}
