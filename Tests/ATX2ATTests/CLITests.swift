// SPDX-License-Identifier: MIT

import XCTest
@testable import ATX2ATCLI
@testable import ATX2ATCore

private final class Output: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    func add(_ line: String) { lock.withLock { lines.append(line) } }
    var text: String { lock.withLock { lines.joined(separator: "\n") } }
}

final class CLITests: XCTestCase {
    @discardableResult
    private func run(_ command: String, _ service: FakeService) async throws -> String {
        let output = Output()
        try await CLI(service: service, firmwareFile: URL(fileURLWithPath: "/fake.hex")) { output.add($0) }
            .run(command.split(separator: " ").map(String.init))
        return output.text
    }

    private func assertFails(_ command: String, _ service: FakeService, usage: Bool,
                             line: UInt = #line) async {
        do {
            try await run(command, service)
            XCTFail("expected an error", line: line)
        } catch {
            XCTAssertEqual(error is UsageError, usage, "\(error)", line: line)
        }
    }

    func testPowerAndStatus() async throws {
        let service = FakeService()
        try await run("on", service)
        let json = try await run("status --json", service)
        let s = try JSONDecoder().decode(StatusOutput.self, from: Data(json.utf8))
        XCTAssertTrue(s.powerOn)
        XCTAssertEqual(s.rail5V.volts, 4.96)
        XCTAssertEqual(s.rail5V.limitAmps, 4)
        try await run("off", service)
        let text = try await run("status", service)
        XCTAssertTrue(text.contains("Power         OFF"))
    }

    func testPowerProblemsFail() async {
        let service = FakeService()
        await service.set(supply: false)
        await assertFails("on", service, usage: false)
        await service.set(supply: true, trips: true)
        await assertFails("on", service, usage: false)
    }

    func testSet() async throws {
        let service = FakeService()
        try await run("set screensaver never", service)
        try await run("set slow-blow 200", service)
        try await run("set limits 2,5 1.0", service)
        try await run("set button at", service)
        let eeprom = await service.eeprom
        XCTAssertEqual(eeprom[3...5], [255, 20, 1])
        XCTAssertEqual([eeprom[0x10 + 31], eeprom[0x30 + 31]], [50, 20])
        await assertFails("on", service, usage: false)  // AT button
    }

    func testBadInputWritesNothing() async {
        let service = FakeService()
        for command in ["", "nope", "on now", "set", "set screensaver 3", "set slow-blow 25", "set button x",
                        "set limits 9 1", "set limits 1", "reset", "update"] {
            await assertFails(command, service, usage: true)
        }
        let writes = await service.writes
        let flashed = await service.flashed
        XCTAssertEqual(writes, 0)
        XCTAssertFalse(flashed)
    }

    func testUpdate() async throws {
        let current = FakeService()
        try await run("update --yes", current)
        var flashed = await current.flashed
        XCTAssertFalse(flashed)

        let old = FakeService(minor: 12)
        await assertFails("set button at", old, usage: false)
        try await run("on", old)
        await assertFails("update --yes", old, usage: false)
        try await run("off", old)
        try await run("update --yes", old)
        flashed = await old.flashed
        XCTAssertTrue(flashed)

        let interrupted = FakeService()
        await interrupted.set(plugged: false, bootloader: true)
        try await run("update --yes", interrupted)
        flashed = await interrupted.flashed
        XCTAssertTrue(flashed)
    }

    func testNotFound() async {
        let service = FakeService()
        await service.set(plugged: false)
        await assertFails("status", service, usage: false)
        await assertFails("update --yes", service, usage: false)
    }
}
