// SPDX-License-Identifier: MIT

import Foundation

final class SerialPort {
    private let fd: Int32

    init(path: String, baud: Int32 = B115200) throws {
        fd = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard fd >= 0 else { throw DeviceError.posix("Cannot open \(path)") }
        var t = termios()
        guard ioctl(fd, TIOCEXCL) == 0, tcgetattr(fd, &t) == 0 else {
            let error = DeviceError.posix("Cannot set up \(path)")
            Darwin.close(fd)
            throw error
        }
        cfmakeraw(&t)
        t.c_cflag |= tcflag_t(CLOCAL | CREAD)
        cfsetspeed(&t, speed_t(baud))
        guard tcsetattr(fd, TCSANOW, &t) == 0 else {
            let error = DeviceError.posix("Cannot set up \(path)")
            Darwin.close(fd)
            throw error
        }
    }

    deinit { Darwin.close(fd) }

    /// Sends a command and waits for the reply to that command.
    func request(_ command: Command, _ data: [UInt8] = [], timeout: TimeInterval = 1) throws -> [UInt8] {
        tcflush(fd, TCIFLUSH)
        let out = Frame.encode(command, data)
        let written = Darwin.write(fd, out, out.count)
        guard written == out.count else {
            throw written < 0 ? DeviceError.posix("Write failed") : DeviceError("Write was cut short")
        }
        let deadline = Date().addingTimeInterval(timeout)
        var buffer: [UInt8] = []
        var chunk = [UInt8](repeating: 0, count: 256)
        while true {
            let left = deadline.timeIntervalSinceNow
            guard left > 0 else { throw DeviceError("No reply from the converter") }
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard poll(&p, 1, Int32(left * 1000) + 1) > 0 else { continue }
            let n = Darwin.read(fd, &chunk, chunk.count)
            if n < 0 && (errno == EAGAIN || errno == EINTR) { continue }
            guard n > 0 else { throw DeviceError("The converter was disconnected") }
            buffer += chunk[0..<n]
            while let frame = Frame.extract(from: &buffer) {
                if frame[2] == command.rawValue { return frame }
            }
        }
    }
}
