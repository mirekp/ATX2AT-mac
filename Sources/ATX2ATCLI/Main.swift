// SPDX-License-Identifier: MIT

import ATX2ATCore
import Foundation

@main
struct Main {
    static func main() async {
        setvbuf(stdout, nil, _IOLBF, 0)     // so that `watch` works in a pipe
        let cli = CLI(service: Converter(), firmwareFile: firmwareFile) { print($0) }
        do {
            try await cli.run(Array(CommandLine.arguments.dropFirst()))
        } catch {
            FileHandle.standardError.write(Data("atx2at: \(error.localizedDescription)\n".utf8))
            exit(error is UsageError ? EX_USAGE : EXIT_FAILURE)
        }
    }

    /// bin/atx2at uses share/atx2at/ucafw121.hex.
    private static var firmwareFile: URL? {
        guard let binary = Bundle.main.executableURL?.resolvingSymlinksInPath() else { return nil }
        let file = binary.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("share/atx2at/ucafw121.hex")
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }
}
