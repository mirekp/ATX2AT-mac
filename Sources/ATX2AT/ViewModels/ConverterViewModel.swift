// SPDX-License-Identifier: MIT

import ATX2ATCore
import Foundation

/// State and actions for the main window. Views only show this and call its actions.
@MainActor
final class ConverterViewModel: ObservableObject {
    struct Option: Identifiable, Equatable {
        let id: UInt8
        let name: String
    }

    struct Reading: Identifiable, Equatable {
        let id: String
        let value5V: String
        let value12V: String
        let isPeak: Bool
    }

    private struct Peak { var volts5 = 0.0, amps5 = 0.0, volts12 = 0.0, amps12 = 0.0 }

    // Device state
    @Published private var settings: Settings?
    @Published private var status: Status?
    @Published private var peak = Peak()
    @Published private var bootloaderFound = false
    @Published private(set) var wantsConnection = true
    @Published private(set) var isBusy = false
    @Published private(set) var message = ""
    @Published private(set) var log: [String] = []

    // Form fields
    @Published var screensaver: UInt8 = 15
    @Published var slowBlow: UInt8 = 15
    @Published var isATSwitch = false
    @Published var limit5V = ""
    @Published var limit12V = ""

    private let service: ConverterService
    private let firmwareFile: URL?
    /// The switch position that the limit fields belong to.
    private var shownSlot: Int?

    init(service: ConverterService, firmwareFile: URL?) {
        self.service = service
        self.firmwareFile = firmwareFile
    }

    /// Runs until the calling task is cancelled.
    func poll() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .milliseconds(500))
        }
    }
}

// MARK: - Display

extension ConverterViewModel {
    var isConnected: Bool { settings != nil }
    var isPowerOn: Bool { status?.powerOn ?? false }

    var firmwareText: String { settings?.firmware.description ?? "-" }
    var powerText: String { status.map { $0.powerOn ? "ON" : "OFF" } ?? "-" }
    var powerGoodText: String { status.map { $0.powerGood ? "Yes" : "No" } ?? "-" }
    var fuseText: String { status.map { $0.slowBlow ? "Slow" : "Fast" } ?? "-" }
    var powerButtonTitle: String { isPowerOn ? "Turn OFF" : "Turn ON" }
    var powerButtonHelp: String { settings?.isATSwitch == true ? "Use the AT switch on the converter" : "" }
    var connectButtonTitle: String { wantsConnection ? "Disconnect" : "Connect" }
    var logText: String { log.joined(separator: "\n") }

    var readings: [Reading] {
        func text(_ v: Double?, _ unit: String) -> String { v.map { String(format: "%.2f ", $0) + unit } ?? "-" }
        return [
            Reading(id: "Voltage", value5V: text(status?.volts5, "V"), value12V: text(status?.volts12, "V"), isPeak: false),
            Reading(id: "Voltage Max", value5V: text(peak.volts5, "V"), value12V: text(peak.volts12, "V"), isPeak: true),
            Reading(id: "Current", value5V: text(status?.amps5, "A"), value12V: text(status?.amps12, "A"), isPeak: false),
            Reading(id: "Current Max", value5V: text(peak.amps5, "A"), value12V: text(peak.amps12, "A"), isPeak: true),
        ]
    }

    /// nil when the switch positions are unknown.
    var dipSwitches: [Bool]? { status?.dip }

    var screensaverOptions: [Option] {
        Self.options(Settings.screensaverChoices, current: screensaver) {
            switch $0 {
            case Settings.screensaverNever: "Never"
            case 15: "15 min (Default)"
            case 60: "1 hour"
            case 120, 240: "\($0 / 60) hours"
            default: "\($0) min"
            }
        }
    }

    var slowBlowOptions: [Option] {
        Self.options(Settings.slowBlowChoices, current: slowBlow) {
            "\(Int($0) * 10) ms" + ($0 == 15 ? " (Default)" : "")
        }
    }

    /// Keeps the converter's own value in the list even if it isn't a usual choice.
    private static func options(_ usual: [UInt8], current: UInt8, name: (UInt8) -> String) -> [Option] {
        Set(usual + [current]).sorted().map { Option(id: $0, name: name($0)) }
    }

    private var isFirmwareOutdated: Bool { settings.map { $0.firmware < .bundled } ?? false }

    var canSwitchPower: Bool { status != nil && !isBusy && settings?.isATSwitch == false }
    var canEditSettings: Bool { isConnected && !isBusy }
    /// The button type setting was added in 1.21.
    var canEditSwitchType: Bool { canEditSettings && !isFirmwareOutdated }
    var canEditLimits: Bool { status != nil && !isBusy }
    var canUpdateFirmware: Bool {
        guard !isBusy else { return false }
        return isConnected ? isFirmwareOutdated && status?.powerOn == false : bootloaderFound
    }
    var updateHelp: String {
        guard isConnected else { return "Connect the converter first" }
        return isFirmwareOutdated ? "Turn the power off before updating" : "The firmware is up to date"
    }
    var newFirmwareText: String { FirmwareVersion.bundled.description }
}

// MARK: - Actions

extension ConverterViewModel {
    func refresh() async {
        guard wantsConnection, !isBusy else { return }
        do {
            if let settings {
                let new = try await service.readStatus(settings: settings)
                // A command or a disconnect may have started during the read.
                if !isBusy, isConnected { show(new) }
            } else {
                try await connect()
            }
        } catch {
            guard wantsConnection, !isBusy else { return }
            await drop()
            say(error.localizedDescription)
        }
    }

    func toggleConnection() async {
        guard !isBusy else { return }
        wantsConnection.toggle()
        if !wantsConnection {
            say("Disconnected")
            await drop()
        }
    }

    func togglePower() async {
        guard canSwitchPower, let settings else { return }
        if isPowerOn {
            await run("Power switched off") { try await $0.setPower(false); return nil }
        } else {
            await run("Power switched on") { try await $0.turnOn(settings: settings); return nil }
        }
    }

    func resetPeak() { peak = Peak() }

    func saveScreensaver() async {
        let value = screensaver
        await run("Screensaver saved") { try await $0.write(value, at: Settings.Address.screensaver) }
    }

    func saveSlowBlow() async {
        let value = slowBlow
        await run("Slow-blow delay saved") { try await $0.write(value, at: Settings.Address.slowBlow) }
    }

    func saveSwitchType() async {
        guard let settings else { return }
        let old = settings.bytes[Int(Settings.Address.options)]
        let value = isATSwitch ? old | 1 : old & ~1
        await run("Power button type saved") { try await $0.write(value, at: Settings.Address.options) }
    }

    func saveLimits() async {
        guard let slot = shownSlot else { return }
        guard let raw5V = Limits.parse(limit5V, in: Limits.range5V),
              let raw12V = Limits.parse(limit12V, in: Limits.range12V) else {
            return say("Limits must be 0.05 to 8.00 A on +5V and 0.05 to 4.75 A on +12V")
        }
        await run("Limits saved for this switch position") {
            try await $0.writeLimits(slot: slot, raw5V: raw5V, raw12V: raw12V)
        }
    }

    func factoryReset() async {
        await run("Settings reset to factory defaults") { try await $0.factoryReset() }
    }

    func updateFirmware() async {
        guard canUpdateFirmware else { return }
        guard let firmwareFile else { return say("Firmware file missing. Build the app with make.") }
        isBusy = true
        defer { isBusy = false }
        forget()
        say("Updating firmware. Do not unplug the USB cable.")
        do {
            try await service.flash(hex: firmwareFile) { line in
                Task { @MainActor in self.add(line) }
            }
            say("Firmware updated to \(newFirmwareText)")
        } catch {
            say(error.localizedDescription)
        }
    }
}

// MARK: - Helpers

private extension ConverterViewModel {
    func connect() async throws {
        bootloaderFound = await service.findBootloader() != nil
        guard let path = await service.findConverter() else {
            return say(bootloaderFound ? "Converter is in bootloader mode"
                                       : "Converter not found. Plug in the USB cable.")
        }
        let new = try await service.connect(path: path)
        guard wantsConnection, !isBusy else { return await service.disconnect() }
        load(new)
        say(isFirmwareOutdated ? "Connected. Firmware \(new.firmware) is out of date." : "Connected on \(path)")
    }

    func run(_ done: String, _ work: (ConverterService) async throws -> Settings?) async {
        guard isConnected, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            if let new = try await work(service) { load(new) }
            say(done)
        } catch let error as PowerError {
            say(error.localizedDescription)     // the connection is fine
        } catch {
            say(error.localizedDescription)
            await drop()    // refresh() reconnects and reloads the real settings
        }
    }

    func load(_ new: Settings) {
        settings = new
        screensaver = new.screensaver
        slowBlow = new.slowBlow
        isATSwitch = new.isATSwitch
        if let status { showLimits(slot: status.slot) }
    }

    func show(_ new: Status) {
        status = new
        peak.volts5 = max(peak.volts5, new.volts5)
        peak.amps5 = max(peak.amps5, new.amps5)
        peak.volts12 = max(peak.volts12, new.volts12)
        peak.amps12 = max(peak.amps12, new.amps12)
        // Don't overwrite what the user is typing unless the switches moved.
        if shownSlot != new.slot { showLimits(slot: new.slot) }
    }

    func showLimits(slot: Int) {
        guard let settings else { return }
        shownSlot = slot
        limit5V = String(format: "%.2f", settings.limit5V(slot: slot))
        limit12V = String(format: "%.2f", settings.limit12V(slot: slot))
    }

    func forget() {
        settings = nil
        status = nil
        shownSlot = nil
    }

    func drop() async {
        forget()
        await service.disconnect()
    }

    func say(_ text: String) {
        // The search repeats twice a second, so log each message once.
        if text != message || isBusy { add(text) }
        message = text
    }

    func add(_ text: String) {
        log.append("\(Date().formatted(date: .omitted, time: .standard))  \(text)")
        if log.count > 500 { log.removeFirst(log.count - 500) }
    }
}
