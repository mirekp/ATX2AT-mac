// SPDX-License-Identifier: MIT

import XCTest
@testable import ATX2AT
@testable import ATX2ATCore

actor FakeService: ConverterService {
    var eeprom: [UInt8]
    var on = false
    var dipPins: UInt8 = 0xF2   // all switches OFF, slot 31
    var plugged = true
    var bootloader = false
    var failing = false
    var supply = true
    var trips = false
    private(set) var writes = 0
    private(set) var flashed = false

    init(minor: UInt8 = 21) {
        eeprom = [UInt8](repeating: 0, count: 0x50)
        eeprom[0..<6] = [0xAD, 1, minor, 15, 15, 0]
        for i in 0x0C...0x0F { eeprom[i] = 0x80 }
        for i in 0x10..<0x30 { eeprom[i] = 80; eeprom[i + 0x20] = 10 }
        eeprom[0x10] = 160
    }

    func set(plugged: Bool? = nil, bootloader: Bool? = nil, failing: Bool? = nil, dipPins: UInt8? = nil,
             supply: Bool? = nil, trips: Bool? = nil) {
        if let plugged { self.plugged = plugged }
        if let bootloader { self.bootloader = bootloader }
        if let failing { self.failing = failing }
        if let dipPins { self.dipPins = dipPins }
        if let supply { self.supply = supply }
        if let trips { self.trips = trips }
    }

    private func settings() throws -> Settings {
        if failing { throw DeviceError("fake failure") }
        return Settings(frame: Frame.encode(.readEEPROM, eeprom))!
    }

    func findConverter() -> String? { plugged ? "/dev/fake" : nil }
    func findBootloader() -> String? { bootloader ? "/dev/boot" : nil }
    func connect(path: String) throws -> Settings { try settings() }
    func disconnect() {}
    func readStatus(settings: Settings) throws -> Status {
        if failing || !plugged { throw DeviceError("fake failure") }
        // 5V ADC: 677 = 4.96 V when on
        let v: [UInt8] = on && supply ? [2, 165] : [0, 0]
        let pins: UInt8 = on ? (supply ? 0x18 : 0x10) : 0x50
        return Status(frame: Frame.encode(.status, [dipPins, pins, 0, 0, 0, 0] + v + [0, 0]), settings: settings)!
    }
    func setPower(_ on: Bool) { self.on = on && !trips }
    func write(_ value: UInt8, at address: UInt8) throws -> Settings {
        writes += 1
        eeprom[Int(address)] = value
        return try settings()
    }
    func writeLimits(slot: Int, raw5V: UInt8, raw12V: UInt8) throws -> Settings {
        writes += 1
        eeprom[0x10 + slot] = raw5V
        eeprom[0x30 + slot] = raw12V
        return try settings()
    }
    func factoryReset() throws -> Settings { try settings() }
    func flash(hex: URL, log: @escaping @Sendable (String) -> Void) { flashed = true }
}

@MainActor
final class ConverterViewModelTests: XCTestCase {
    private func connected(_ service: FakeService) async -> ConverterViewModel {
        let vm = ConverterViewModel(service: service, firmwareFile: URL(fileURLWithPath: "/fake.hex"))
        await vm.refresh()  // connects
        await vm.refresh()  // reads the status
        return vm
    }

    func testConnectShowsDevice() async {
        let vm = await connected(FakeService())
        XCTAssertTrue(vm.isConnected)
        XCTAssertEqual(vm.firmwareText, "1.21")
        XCTAssertEqual(vm.powerText, "OFF")
        XCTAssertEqual([vm.limit5V, vm.limit12V], ["4.00", "0.50"])
        XCTAssertFalse(vm.canUpdateFirmware)
    }

    func testPowerAndPeak() async {
        let vm = await connected(FakeService())
        await vm.togglePower()
        await vm.refresh()
        XCTAssertTrue(vm.isPowerOn)
        await vm.togglePower()
        await vm.refresh()
        XCTAssertEqual(vm.readings[0].value5V, "0.00 V")
        XCTAssertEqual(vm.readings[1].value5V, "4.96 V")
        vm.resetPeak()
        XCTAssertEqual(vm.readings[1].value5V, "0.00 V")
    }

    func testPowerProblemsAreReported() async {
        let service = FakeService(), vm = await connected(service)
        await service.set(trips: true)
        await vm.togglePower()
        XCTAssertEqual(vm.message, PowerError.switchedOff.localizedDescription)
        await service.set(supply: false, trips: false)
        await vm.togglePower()
        XCTAssertEqual(vm.message, PowerError.noSupply.localizedDescription)
        XCTAssertTrue(vm.isConnected)
        await vm.refresh()
        XCTAssertTrue(vm.isPowerOn)     // so the button offers Turn OFF
    }

    func testATSwitchDisablesPowerButton() async {
        let vm = await connected(FakeService())
        vm.isATSwitch = true
        await vm.saveSwitchType()
        XCTAssertFalse(vm.canSwitchPower)
    }

    func testTypingIsKeptUntilSwitchesMove() async {
        let service = FakeService(), vm = await connected(service)
        vm.limit5V = "2.5"
        await vm.refresh()
        XCTAssertEqual(vm.limit5V, "2.5")
        await service.set(dipPins: 0)
        await vm.refresh()
        XCTAssertEqual(vm.limit5V, "8.00")
    }

    func testLimits() async {
        let service = FakeService(), vm = await connected(service)
        vm.limit5V = "9"
        await vm.saveLimits()
        var writes = await service.writes
        XCTAssertEqual(writes, 0)
        vm.limit5V = "2,5"
        await vm.saveLimits()
        writes = await service.writes
        XCTAssertEqual(writes, 1)
        let raw = await service.eeprom[0x10 + 31]
        XCTAssertEqual(raw, 50)
        XCTAssertEqual(vm.limit5V, "2.50")
    }

    func testReconnectsAfterUnplug() async {
        let service = FakeService(), vm = await connected(service)
        await service.set(plugged: false)
        await vm.refresh()
        XCTAssertFalse(vm.isConnected)
        await service.set(plugged: true)
        await vm.refresh()
        XCTAssertTrue(vm.isConnected)
    }

    func testDisconnectStaysDisconnected() async {
        let vm = await connected(FakeService())
        await vm.toggleConnection()
        await vm.refresh()
        XCTAssertFalse(vm.isConnected)
    }

    func testFailedSaveDropsConnection() async {
        let service = FakeService(), vm = await connected(service)
        await service.set(failing: true)
        await vm.saveSlowBlow()
        XCTAssertFalse(vm.isConnected)
        XCTAssertEqual(vm.message, "fake failure")
    }

    func testFirmwareUpdateNeedsPowerOff() async {
        let service = FakeService(minor: 12), vm = await connected(service)
        XCTAssertFalse(vm.canEditSwitchType)
        await vm.togglePower()
        await vm.refresh()
        XCTAssertFalse(vm.canUpdateFirmware)
        await vm.togglePower()
        await vm.refresh()
        XCTAssertTrue(vm.canUpdateFirmware)
        await vm.updateFirmware()
        let flashed = await service.flashed
        XCTAssertTrue(flashed)
    }

    func testUpdateFromBootloader() async {
        let service = FakeService()
        await service.set(plugged: false, bootloader: true)
        let vm = await connected(service)
        XCTAssertTrue(vm.canUpdateFirmware)
    }

    func testUnusualValueIsInList() async {
        let vm = await connected(FakeService())
        vm.slowBlow = 35
        XCTAssertTrue(vm.slowBlowOptions.contains { $0.name == "350 ms" })
    }
}
