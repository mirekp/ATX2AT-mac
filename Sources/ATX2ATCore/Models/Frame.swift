// SPDX-License-Identifier: MIT

import Foundation

/// Frames are: 0x56, total length, command, data..., XOR checksum.
public enum Command: UInt8 {
    case status = 0xA0
    case readEEPROM = 0xA1
    case power = 0xA2
    case factoryReset = 0xB0
    case writeByte = 0xB1
    case writeLimits = 0xB2
}

public enum Frame {
    public static let header: UInt8 = 0x56

    public static func checksum(_ bytes: some Sequence<UInt8>) -> UInt8 {
        bytes.reduce(0, ^)
    }

    public static func encode(_ command: Command, _ data: [UInt8] = []) -> [UInt8] {
        let body = [header, UInt8(data.count + 4), command.rawValue] + data
        return body + [checksum(body)]
    }

    /// Takes the first complete, valid frame out of `buffer`. Returns nil if more bytes are needed.
    public static func extract(from buffer: inout [UInt8]) -> [UInt8]? {
        while true {
            guard let start = buffer.firstIndex(of: header) else {
                buffer.removeAll()
                return nil
            }
            buffer.removeFirst(start)
            guard buffer.count >= 2 else { return nil }
            let length = Int(buffer[1])
            if length < 4 {
                buffer.removeFirst()
                continue
            }
            guard buffer.count >= length else { return nil }
            let frame = Array(buffer[0..<length])
            if checksum(frame) == 0 {
                buffer.removeFirst(length)
                return frame
            }
            buffer.removeFirst()
        }
    }
}
