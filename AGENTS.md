# ATX2AT for Mac

SwiftUI app and command line tool for the ATX2AT Smart Converter. See `README.md` for features and
code layout.

## Commands

    make app         # build build/ATX2AT.app
    make cli         # build build/cli/bin/atx2at
    make test        # tests, with a simulated converter
    make test-live   # reads from a real converter; quit the app first
    make release     # signed and notarized app zip, for a GitHub release
    make release-cli # the same for the command line tool

The release commands upload to Apple and change the checksums that the Homebrew tap
(`mirekp/homebrew-tap`) uses. Run them only when asked.

Run `make test` after changing code. Run `make test-live` only when asked, because it needs the hardware.

## Rules

- Protocol, serial and converter code goes in `Sources/ATX2ATCore`. The app and the command line tool
  both use it, and should do the same things.
- Do not run commands that change a connected converter (power, settings, limits, factory reset,
  firmware) unless asked.
- Keep the SwiftPM product name `atx2at-cli`. `atx2at` would clash with the app's binary `ATX2AT` on
  a case-insensitive disk. The Makefile renames it.
- `Firmware/` holds the original firmware under GPL-3.0. Do not edit it. The rest of the project is MIT,
  so do not copy code from the original project into it.
- The command line tool looks for the firmware in `../share/atx2at`, seen from the binary.
- Update `README.md` when commands or behaviour change.
