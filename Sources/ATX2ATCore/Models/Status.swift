// SPDX-License-Identifier: MIT

public struct Status: Equatable, Sendable {
    public let powerOn: Bool
    public let powerGood: Bool
    public let slowBlow: Bool
    /// Switches 1 to 6, true = ON.
    public let dip: [Bool]
    /// Which of the 32 limit slots switches 1 to 5 select.
    public let slot: Int
    public let volts5: Double
    public let amps5: Double
    public let volts12: Double
    public let amps12: Double

    public init?(frame f: [UInt8], settings: Settings) {
        guard f.count == 14, f[2] == Command.status.rawValue else { return nil }
        let pinF = f[3], pins = f[4]
        powerOn = pins & 0x40 == 0      // PE6, active low
        powerGood = pins & 0x08 != 0    // PC7
        slowBlow = pins & 0x10 != 0     // PB4, switch 6 OFF

        // Switches 1 to 5 are PF1, PF4, PF5, PF6, PF7. They have pull-ups, so ON reads as 0.
        let high = [1, 4, 5, 6, 7].map { pinF >> $0 & 1 == 1 }
        dip = high.map { !$0 } + [!slowBlow]
        slot = high.reduce(0) { $0 << 1 | ($1 ? 1 : 0) }

        // 10-bit ADC with a 3.00 V reference
        func adc(_ i: Int) -> Double { Double(Int(f[i]) << 8 | Int(f[i + 1])) / 1024 * 3 }
        amps5 = adc(5) / 50 / 0.005 * settings.cal5A
        amps12 = adc(7) / 50 / 0.01 * settings.cal12A
        volts5 = adc(9) / 10 * 25 * settings.cal5V
        volts12 = adc(11) / 10 * 57 * settings.cal12V
    }
}
