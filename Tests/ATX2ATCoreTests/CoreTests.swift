// SPDX-License-Identifier: MIT

import XCTest
@testable import ATX2ATCore

/// Read from a real converter on firmware 1.21, all settings at default.
let realEEPROM: [UInt8] = """
56 54 a1 ad 01 15 0f 0f 00 00 00 00 00 00 01 80 80 80 80 a0 a0 a0 a0 41 41 41 41 6e 6e 6e 6e \
14 14 14 14 87 87 87 87 2d 2d 2d 2d 5f 5f 5f 5f 50 50 50 50 5f 1e 3c 0a 5f 1e 3c 0a 5f 1e 3c 0a \
5f 1e 3c 0a 5f 1e 3c 0a 5f 1e 3c 0a 5f 1e 3c 0a 5f 1e 3c 0a 1b
""".split(separator: " ").map { UInt8($0, radix: 16)! }

final class ProtocolTests: XCTestCase {
    let settings = Settings(frame: realEEPROM)!

    func testEncode() {
        XCTAssertEqual(Frame.encode(.readEEPROM), [0x56, 0x04, 0xA1, 0xF3])
        XCTAssertEqual(Frame.encode(.power, [1]), [0x56, 0x05, 0xA2, 0x01, 0xF0])
    }

    func testExtractSkipsJunkAndWaitsForMore() {
        var b: [UInt8] = [0x00, 0x56, 0x01] + realEEPROM.prefix(40)
        XCTAssertNil(Frame.extract(from: &b))
        b += realEEPROM.dropFirst(40)
        XCTAssertEqual(Frame.extract(from: &b), realEEPROM)
        XCTAssertTrue(b.isEmpty)
    }

    func testExtractRejectsBadChecksum() {
        var b = Frame.encode(.status)
        b[3] ^= 1
        XCTAssertNil(Frame.extract(from: &b))
    }

    func testSettings() {
        XCTAssertEqual(settings.firmware, FirmwareVersion(1, 21))
        XCTAssertEqual(settings.screensaver, 15)
        XCTAssertEqual(settings.slowBlow, 15)
        XCTAssertFalse(settings.isATSwitch)
        XCTAssertEqual(settings.limit5V(slot: 0), 8)
        XCTAssertEqual(settings.limit5V(slot: 31), 4)
        XCTAssertEqual(settings.limit12V(slot: 0), 4.75)
        XCTAssertEqual(settings.limit12V(slot: 31), 0.5)
    }

    func testStatus() {
        // Switch 1 ON, the rest OFF. Power on and good, slow blow. ADC: 164, 36, 677, 723
        let body: [UInt8] = [0x56, 0x0E, 0xA0, 0xF0, 0x18, 0, 164, 0, 36, 2, 165, 2, 211]
        let s = Status(frame: body + [Frame.checksum(body)], settings: settings)!
        XCTAssertTrue(s.powerOn)
        XCTAssertTrue(s.powerGood)
        XCTAssertTrue(s.slowBlow)
        XCTAssertEqual(s.dip, [true, false, false, false, false, false])
        XCTAssertEqual(s.slot, 0b01111)
        XCTAssertEqual(s.amps5, 1.92, accuracy: 0.01)
        XCTAssertEqual(s.amps12, 0.21, accuracy: 0.01)
        XCTAssertEqual(s.volts5, 4.96, accuracy: 0.01)
        XCTAssertEqual(s.volts12, 12.07, accuracy: 0.01)
    }

    func testLimits() {
        XCTAssertEqual(Limits.parse("4,5", in: Limits.range5V), 90)
        XCTAssertEqual(Limits.parse("1.15", in: Limits.range5V), 23)
        XCTAssertNil(Limits.parse("8.1", in: Limits.range5V))
        XCTAssertNil(Limits.parse("4.8", in: Limits.range12V))
        XCTAssertNil(Limits.parse("nan", in: Limits.range12V))
        XCTAssertNil(Limits.parse("", in: Limits.range12V))
    }
}

/// Acts like the firmware on a pseudo terminal, so write commands never touch real hardware.
final class FakeConverter: @unchecked Sendable {
    let path: String
    private let master: Int32
    private let slave: Int32
    private var eeprom = Array(realEEPROM[3..<83])
    private var on = false
    var ignoresWrites = false

    init() {
        var m: Int32 = 0, s: Int32 = 0
        var name = [CChar](repeating: 0, count: 128)
        precondition(openpty(&m, &s, &name, nil, nil) == 0)
        var t = termios()
        tcgetattr(s, &t); cfmakeraw(&t); tcsetattr(s, TCSANOW, &t)
        master = m; slave = s; path = String(cString: name)
        Thread.detachNewThread { [self] in serve() }
    }

    func stop() { close(slave); close(master) }

    private func serve() {
        var buffer: [UInt8] = [], chunk = [UInt8](repeating: 0, count: 64)
        while true {
            let n = read(master, &chunk, 64)
            guard n > 0 else { return }
            buffer += chunk[0..<n]
            while let f = Frame.extract(from: &buffer) { reply(f) }
        }
    }

    private func reply(_ f: [UInt8]) {
        var data: [UInt8] = []
        switch Command(rawValue: f[2])! {
        case .status: data = [0xF2, on ? 0x18 : 0x50, 0, 0, 0, 0, 0, 0, 0, 0]
        case .readEEPROM: data = eeprom
        case .power: on = f[3] != 0
        case .factoryReset: eeprom = Array(realEEPROM[3..<83])
        case .writeByte: if !ignoresWrites { eeprom[Int(f[3])] = f[4] }
        case .writeLimits: eeprom[Int(f[3])] = f[4]; eeprom[Int(f[3]) + 0x20] = f[5]
        }
        let out = Frame.encode(Command(rawValue: f[2])!, data)
        // Split the reply to test reassembly.
        _ = out.prefix(3).withUnsafeBytes { write(master, $0.baseAddress, $0.count) }
        usleep(5000)
        _ = out.dropFirst(3).withUnsafeBytes { write(master, $0.baseAddress, $0.count) }
    }
}

final class ConverterTests: XCTestCase {
    func testAllCommands() async throws {
        let fake = FakeConverter(), c = Converter()
        var s = try await c.connect(path: fake.path)
        XCTAssertEqual(s.firmware, .bundled)

        try await c.setPower(true)
        var st = try await c.readStatus(settings: s)
        XCTAssertTrue(st.powerOn)
        XCTAssertEqual(st.slot, 31)
        try await c.setPower(false)
        st = try await c.readStatus(settings: s)
        XCTAssertFalse(st.powerOn)

        s = try await c.write(30, at: Settings.Address.screensaver)
        XCTAssertEqual(s.screensaver, 30)
        s = try await c.writeLimits(slot: 31, raw5V: 90, raw12V: 20)
        XCTAssertEqual(s.limit5V(slot: 31), 4.5)
        XCTAssertEqual(s.limit12V(slot: 31), 1)
        XCTAssertEqual(s.limit5V(slot: 30), 4)
        s = try await c.factoryReset()
        XCTAssertEqual(s.bytes, Settings(frame: realEEPROM)!.bytes)

        await c.disconnect()
        fake.stop()
    }

    func testFailedWriteIsReported() async throws {
        let fake = FakeConverter(), c = Converter()
        fake.ignoresWrites = true
        _ = try await c.connect(path: fake.path)
        do {
            _ = try await c.write(30, at: Settings.Address.screensaver)
            XCTFail("expected an error")
        } catch {}
        await c.disconnect()
        fake.stop()
    }

    /// Read-only check on real hardware: make test-live
    func testLive() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["ATX2AT_LIVE"] == "1")
        let c = Converter()
        let path = try XCTUnwrap(USB.converterPort())
        let s = try await c.connect(path: path)
        print("LIVE firmware \(s.firmware)", try await c.readStatus(settings: s))
        await c.disconnect()
    }
}
