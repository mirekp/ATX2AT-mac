// SPDX-License-Identifier: MIT

import Foundation

/// What the view model needs from a converter. Tests use a fake one.
public protocol ConverterService: Sendable {
    func findConverter() async -> String?
    func findBootloader() async -> String?
    func connect(path: String) async throws -> Settings
    func disconnect() async
    func readStatus(settings: Settings) async throws -> Status
    func setPower(_ on: Bool) async throws
    func write(_ value: UInt8, at address: UInt8) async throws -> Settings
    func writeLimits(slot: Int, raw5V: UInt8, raw12V: UInt8) async throws -> Settings
    func factoryReset() async throws -> Settings
    func flash(hex: URL, log: @escaping @Sendable (String) -> Void) async throws
}

extension ConverterService {
    /// Switches on, then checks that the power stayed on. The converter replies before it switches.
    public func turnOn(settings: Settings) async throws {
        try await setPower(true)
        try await Task.sleep(for: .seconds(1))  // the ATX supply needs up to half a second
        let status = try await readStatus(settings: settings)
        guard status.powerOn else { throw PowerError.switchedOff }
        guard status.powerGood else { throw PowerError.noSupply }
    }
}

/// Owns the serial port. All blocking work runs on its own queue, one command at a time.
public actor Converter: ConverterService {
    private let queue = DispatchSerialQueue(label: "atx2at.serial")
    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private var port: SerialPort?

    public init() {}

    public func findConverter() -> String? { USB.converterPort() }
    public func findBootloader() -> String? { USB.bootloaderPort() }

    /// Opens the port and reads the settings.
    public func connect(path: String) throws -> Settings {
        port = nil
        port = try SerialPort(path: path)
        do { return try readSettings() } catch { port = nil; throw error }
    }

    public func disconnect() { port = nil }

    private func open() throws -> SerialPort {
        guard let port else { throw DeviceError("Not connected") }
        return port
    }

    public func readSettings() throws -> Settings {
        guard let s = Settings(frame: try open().request(.readEEPROM)) else {
            throw DeviceError("Unexpected settings reply")
        }
        return s
    }

    public func readStatus(settings: Settings) throws -> Status {
        guard let s = Status(frame: try open().request(.status), settings: settings) else {
            throw DeviceError("Unexpected status reply")
        }
        return s
    }

    public func setPower(_ on: Bool) throws {
        _ = try open().request(.power, [on ? 1 : 0])
    }

    /// Writes one setting, then reads it back to check it.
    public func write(_ value: UInt8, at address: UInt8) throws -> Settings {
        _ = try open().request(.writeByte, [address, value])
        let s = try readSettings()
        guard s.bytes[Int(address)] == value else { throw DeviceError("The setting was not saved") }
        return s
    }

    /// Writes both limits for one switch position, then reads them back to check them.
    public func writeLimits(slot: Int, raw5V: UInt8, raw12V: UInt8) throws -> Settings {
        precondition((0..<32).contains(slot))
        _ = try open().request(.writeLimits, [Settings.Address.limits + UInt8(slot), raw5V, raw12V])
        let s = try readSettings()
        guard s.bytes[0x10 + slot] == raw5V, s.bytes[0x30 + slot] == raw12V else {
            throw DeviceError("The limits were not saved")
        }
        return s
    }

    public func factoryReset() throws -> Settings {
        // Rewrites up to 74 EEPROM bytes before replying, so allow more time.
        _ = try open().request(.factoryReset, timeout: 3)
        return try readSettings()
    }

    // MARK: Firmware

    private static func findAvrdude() -> String? {
        ["/opt/homebrew/bin/avrdude", "/usr/local/bin/avrdude"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Same steps as the Windows tool: open at 1200 baud to start the bootloader, then run avrdude.
    public func flash(hex: URL, log: @escaping @Sendable (String) -> Void) throws {
        guard let avrdude = Self.findAvrdude() else {
            throw DeviceError("avrdude is missing. Run: brew install avrdude")
        }
        port = nil
        if USB.bootloaderPort() == nil {
            guard let path = USB.converterPort() else { throw DeviceError("Converter not found") }
            log("Starting the bootloader")
            let touch = try SerialPort(path: path, baud: B1200)
            usleep(200_000)
            withExtendedLifetime(touch) {}
        }
        guard let boot = wait(8, for: USB.bootloaderPort) else {
            throw DeviceError("The bootloader did not start. Nothing was written.")
        }
        log("Bootloader on \(boot), writing firmware")

        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: avrdude)
        process.arguments = ["-p", "atmega32u4", "-c", "avr109", "-P", boot, "-b", "57600", "-q", "-D",
                             "-U", "flash:w:\(hex.path):i"]
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        output.split(whereSeparator: \.isNewline).forEach { log(String($0)) }
        guard process.terminationStatus == 0 else {
            throw DeviceError("avrdude failed with code \(process.terminationStatus). See the log.")
        }
        guard wait(15, for: USB.converterPort) != nil else {
            throw DeviceError("Firmware written, but the converter did not come back. Replug the USB cable.")
        }
    }

    private func wait(_ seconds: TimeInterval, for find: () -> String?) -> String? {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if let found = find() { return found }
            usleep(200_000)
        }
        return nil
    }
}
