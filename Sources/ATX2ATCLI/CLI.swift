// SPDX-License-Identifier: MIT

import ATX2ATCore
import Foundation

struct UsageError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message + "\nRun 'atx2at help' for the list of commands." }
}

/// Runs one command. The rules for what is allowed are the same as in the app.
struct CLI {
    static let help = """
    Usage: atx2at <command>

      status [--json]            Show power, voltages, currents and DIP switches
      watch [--json]             Show the readings twice a second until Ctrl-C
      on | off                   Switch the power
      settings [--json]          Show the saved settings
      set screensaver <minutes>  \(choices(Settings.screensaverChoices, screensaverText))
      set slow-blow <ms>         \(choices(Settings.slowBlowChoices, slowBlowText))
      set button <atx|at>        Momentary (atx) or latching (at) power button
      set limits <5V> <12V>      Limits in A for the current DIP switch position
      reset --yes                Reset all settings to factory defaults
      update --yes               Update the firmware to \(FirmwareVersion.bundled) (needs avrdude)

    Quit the ATX2AT app first. Only one program can use the converter at a time.
    """

    let service: ConverterService
    let firmwareFile: URL?
    let out: @Sendable (String) -> Void

    func run(_ arguments: [String]) async throws {
        var args = arguments
        func flag(_ name: String) -> Bool {
            guard let i = args.firstIndex(of: name) else { return false }
            args.remove(at: i)
            return true
        }
        guard !args.isEmpty else { throw UsageError("No command given") }
        if flag("--help") || flag("-h") || args == ["help"] { return out(Self.help) }

        switch args.removeFirst() {
        case "status":
            let json = flag("--json")
            try end(args)
            try await status(json: json)
        case "watch":
            let json = flag("--json")
            try end(args)
            try await watch(json: json)
        case "on":
            try end(args)
            try await power(true)
        case "off":
            try end(args)
            try await power(false)
        case "settings":
            let json = flag("--json")
            try end(args)
            try await settings(json: json)
        case "set":
            try await set(args)
        case "reset":
            let yes = flag("--yes")
            try end(args)
            guard yes else {
                throw UsageError("This resets the current limits for every switch position, the timers and "
                    + "the button type. Calibration is kept. To go ahead, add --yes.")
            }
            _ = try await connect()
            _ = try await service.factoryReset()
            out("Settings reset to factory defaults")
        case "update":
            let yes = flag("--yes")
            try end(args)
            guard yes else { throw UsageError("This writes new firmware to the converter. To go ahead, add --yes.") }
            try await update()
        case let other:
            throw UsageError("Unknown command '\(other)'")
        }
    }

    private func end(_ args: [String]) throws {
        if let extra = args.first { throw UsageError("Unexpected argument '\(extra)'") }
    }

    private func connect() async throws -> Settings {
        guard let path = await service.findConverter() else {
            throw DeviceError(await service.findBootloader() != nil
                ? "The converter is in bootloader mode. Run 'atx2at update --yes', or replug the USB cable."
                : "Converter not found. Plug in the USB cable.")
        }
        return try await service.connect(path: path)
    }
}

// MARK: - Commands

private extension CLI {
    func status(json: Bool) async throws {
        let settings = try await connect()
        let s = try await service.readStatus(settings: settings)
        if json { return try printJSON(StatusOutput(s, settings)) }
        out("""
        Firmware      \(settings.firmware)
        Power         \(s.powerOn ? "ON" : "OFF")
        Power good    \(s.powerGood ? "Yes" : "No")
        eFuse type    \(s.slowBlow ? "Slow" : "Fast")
        DIP switches  \(s.dip.enumerated().map { "\($0 + 1):\($1 ? "ON" : "off")" }.joined(separator: " "))

                 Voltage   Current     Limit
        +5V    \(number(s.volts5)) V  \(number(s.amps5)) A  \(number(settings.limit5V(slot: s.slot))) A
        +12V   \(number(s.volts12)) V  \(number(s.amps12)) A  \(number(settings.limit12V(slot: s.slot))) A
        """)
    }

    func watch(json: Bool) async throws {
        let settings = try await connect()
        var max5 = 0.0, max12 = 0.0
        if !json { out("Time      Power    +5V V    +5V A      Max   +12V V   +12V A      Max") }
        while !Task.isCancelled {
            let s = try await service.readStatus(settings: settings)
            if json {
                try printJSON(StatusOutput(s, settings), pretty: false)
            } else {
                max5 = max(max5, s.amps5)
                max12 = max(max12, s.amps12)
                let time = Date().formatted(.verbatim(
                    "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
                    timeZone: .current, calendar: .current))
                let numbers = [s.volts5, s.amps5, max5, s.volts12, s.amps12, max12].map(number)
                out("\(time)  \(s.powerOn ? "ON " : "OFF")  \(numbers.joined(separator: "  "))")
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    func power(_ on: Bool) async throws {
        let settings = try await connect()
        guard !settings.isATSwitch else {
            throw DeviceError("The power button type is AT. Use the AT switch on the converter.")
        }
        if on {
            try await service.turnOn(settings: settings)
        } else {
            try await service.setPower(false)
        }
        out("Power switched \(on ? "on" : "off")")
    }

    func settings(json: Bool) async throws {
        let s = try await connect()
        if json { return try printJSON(SettingsOutput(s)) }
        let screensaver = Self.screensaverText(s.screensaver)
        out("""
        Screensaver      \(screensaver)\(s.screensaver == Settings.screensaverNever ? "" : " min")
        Slow-blow delay  \(Self.slowBlowText(s.slowBlow)) ms
        Power button     \(s.isATSwitch ? "AT (latching)" : "ATX (momentary)")
        """)
    }

    func set(_ args: [String]) async throws {
        // Check the values before connecting.
        switch (args.first, args.dropFirst().map { $0.lowercased() }) {
        case ("screensaver", let v) where v.count == 1:
            let value = try Self.choose(v[0], from: Settings.screensaverChoices, Self.screensaverText)
            _ = try await connect()
            _ = try await service.write(value, at: Settings.Address.screensaver)
            out("Screensaver saved")
        case ("slow-blow", let v) where v.count == 1:
            let value = try Self.choose(v[0], from: Settings.slowBlowChoices, Self.slowBlowText)
            _ = try await connect()
            _ = try await service.write(value, at: Settings.Address.slowBlow)
            out("Slow-blow delay saved")
        case ("button", let v) where v == ["atx"] || v == ["at"]:
            let s = try await connect()
            guard s.firmware >= .bundled else {
                throw DeviceError("The button type needs firmware \(FirmwareVersion.bundled). This converter has \(s.firmware).")
            }
            let old = s.bytes[Int(Settings.Address.options)]
            _ = try await service.write(v == ["at"] ? old | 1 : old & ~1, at: Settings.Address.options)
            out("Power button type saved")
        case ("limits", let v) where v.count == 2:
            guard let raw5V = Limits.parse(v[0], in: Limits.range5V),
                  let raw12V = Limits.parse(v[1], in: Limits.range12V) else {
                throw UsageError("Limits must be 0.05 to 8.00 A on +5V and 0.05 to 4.75 A on +12V")
            }
            let slot = try await service.readStatus(settings: connect()).slot
            let s = try await service.writeLimits(slot: slot, raw5V: raw5V, raw12V: raw12V)
            out(String(format: "Limits saved for this switch position: +5V %.2f A, +12V %.2f A",
                       s.limit5V(slot: slot), s.limit12V(slot: slot)))
        default:
            throw UsageError("Use: set screensaver <minutes>, set slow-blow <ms>, set button <atx|at> "
                + "or set limits <5V> <12V>")
        }
    }

    func update() async throws {
        guard let firmwareFile else {
            throw DeviceError("Firmware file missing. Build with 'make cli' or 'make install'.")
        }
        // If only the bootloader is there, an earlier update was interrupted. Just write again.
        let hasConverter = await service.findConverter() != nil
        let hasBootloader = await service.findBootloader() != nil
        if hasConverter || !hasBootloader {
            let settings = try await connect()
            guard settings.firmware < .bundled else {
                return out("The firmware is up to date (\(settings.firmware))")
            }
            guard try await !service.readStatus(settings: settings).powerOn else {
                throw DeviceError("Turn the power off before updating")
            }
        }
        out("Updating firmware. Do not unplug the USB cable.")
        try await service.flash(hex: firmwareFile, log: out)
        out("Firmware updated to \(FirmwareVersion.bundled)")
    }
}

// MARK: - Text

private extension CLI {
    static func screensaverText(_ raw: UInt8) -> String { raw == Settings.screensaverNever ? "never" : "\(raw)" }
    static func slowBlowText(_ raw: UInt8) -> String { "\(Int(raw) * 10)" }

    static func choices(_ values: [UInt8], _ name: (UInt8) -> String) -> String {
        values.map(name).joined(separator: ", ")
    }

    static func choose(_ text: String, from values: [UInt8], _ name: (UInt8) -> String) throws -> UInt8 {
        guard let value = values.first(where: { name($0) == text }) else {
            throw UsageError("'\(text)' is not one of: \(choices(values, name))")
        }
        return value
    }

    func number(_ v: Double) -> String { String(format: "%7.2f", v) }

    func printJSON(_ value: some Encodable, pretty: Bool = true) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = pretty ? [.sortedKeys, .prettyPrinted] : .sortedKeys
        out(String(decoding: try encoder.encode(value), as: UTF8.self))
    }
}

// MARK: - JSON

private func rounded(_ v: Double) -> Double { (v * 100).rounded() / 100 }

struct StatusOutput: Codable {
    struct Rail: Codable { let volts, amps, limitAmps: Double }
    let firmware: String
    let powerOn, powerGood, slowBlow: Bool
    let dipSwitches: [Bool]
    let rail5V, rail12V: Rail

    init(_ s: Status, _ settings: Settings) {
        firmware = settings.firmware.description
        powerOn = s.powerOn
        powerGood = s.powerGood
        slowBlow = s.slowBlow
        dipSwitches = s.dip
        rail5V = Rail(volts: rounded(s.volts5), amps: rounded(s.amps5), limitAmps: settings.limit5V(slot: s.slot))
        rail12V = Rail(volts: rounded(s.volts12), amps: rounded(s.amps12), limitAmps: settings.limit12V(slot: s.slot))
    }
}

struct SettingsOutput: Codable {
    let firmware: String
    /// Missing means never.
    let screensaverMinutes: Int?
    let slowBlowMilliseconds: Int
    let powerButton: String

    init(_ s: Settings) {
        firmware = s.firmware.description
        screensaverMinutes = s.screensaver == Settings.screensaverNever ? nil : Int(s.screensaver)
        slowBlowMilliseconds = Int(s.slowBlow) * 10
        powerButton = s.isATSwitch ? "at" : "atx"
    }
}
