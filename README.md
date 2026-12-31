# ATX2AT for Mac

A Mac version of the Windows configuration tool for the
[ATX2AT Smart Converter](https://github.com/x86fr/ATX2AT-Smart-Converter) by Sam "Doc TB" Demeulemeester.

- Live voltage, current and maximum values
- Power on and off
- Screensaver, slow-blow delay, power button type and factory reset
- Current limits for the selected DIP switch position
- Firmware update to 1.21 (needs `brew install avrdude`)

Needs macOS 14 or later, and Xcode to build.

    make run         # build and open build/ATX2AT.app
    make test        # tests, with a simulated converter
    make test-live   # read-only test with a real converter

## Command line

    make cli            # build build/cli/bin/atx2at
    sudo make install   # copy it to /usr/local, or set PREFIX=...

    atx2at status       # --json for scripts
    atx2at watch        # live readings until Ctrl-C
    atx2at on
    atx2at set limits 4.5 1.0
    atx2at help         # everything else

It does the same as the app. Quit the app first, because only one program can use the converter at a time.

## Differences from the Windows tool

- Connects by itself and reconnects after a replug.
- Reads every saved setting back to check it.
- Applies the calibration values to the readings, like the converter's own display.
- No motherboard presets. The list in Windows tool 0.4b has no code or values behind it.
- Slow-blow choices are 20 and 70 ms, not 25 and 75. The converter stores 10 ms steps, so the
  Windows tool saves 20 and 70 too.

## Licence

MIT, except for the firmware.

This is an independent Swift implementation. The source of the original firmware and Windows tool, by
Sam "Doc TB" Demeulemeester, was used as a reference for the protocol.

`Firmware/ucafw121.hex` is the original firmware 1.21, under GPL-3.0. See [Firmware](Firmware/README.md).

## Code

MVVM:

- `Sources/ATX2ATCore/Models`: protocol frames, settings, status and limits
- `Sources/ATX2ATCore/Services`: USB search, serial port and the converter
- `Sources/ATX2AT/ViewModels`: state, display text and actions
- `Sources/ATX2AT/Views`: SwiftUI views
- `Sources/ATX2ATCLI`: the command line tool
