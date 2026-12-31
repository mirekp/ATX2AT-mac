APP = build/ATX2AT.app
CLI = build/cli
PREFIX ?= /usr/local
VERSION = $(shell plutil -extract CFBundleShortVersionString raw Resources/Info.plist)

# "make release" changes these. "-" signs for this Mac only.
SWIFT_BUILD = swift build -c release
SIGN = --sign -

# For "make release": a certificate in the keychain, and a login saved with
# "xcrun notarytool store-credentials atx2at".
SIGN_ID ?= Developer ID Application
NOTARY_PROFILE ?= atx2at
ZIP = build/release/ATX2AT-$(VERSION).zip

.PHONY: app cli install release release-cli run test test-live clean

app: build/AppIcon.icns
	$(SWIFT_BUILD) --product ATX2AT
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp "$$($(SWIFT_BUILD) --show-bin-path)/ATX2AT" $(APP)/Contents/MacOS/
	cp Resources/Info.plist $(APP)/Contents/
	cp Firmware/ucafw121.hex LICENSE Resources/Credits.rtf build/AppIcon.icns $(APP)/Contents/Resources/
	cp Firmware/LICENSE $(APP)/Contents/Resources/ucafw121-LICENSE
	codesign --force $(SIGN) $(APP)

build/AppIcon.icns: scripts/icon.swift
	mkdir -p build
	swift scripts/icon.swift build/AppIcon.iconset
	iconutil -c icns build/AppIcon.iconset -o $@

# The firmware must be in ../share/atx2at, seen from the binary.
cli:
	$(SWIFT_BUILD) --product atx2at-cli
	mkdir -p $(CLI)/bin $(CLI)/share/atx2at
	install -m 755 "$$($(SWIFT_BUILD) --show-bin-path)/atx2at-cli" $(CLI)/bin/atx2at
	install -m 644 Firmware/ucafw121.hex LICENSE $(CLI)/share/atx2at/
	install -m 644 Firmware/LICENSE $(CLI)/share/atx2at/ucafw121-LICENSE

# Uses what "make cli" built, so that "sudo make install" does not build as root.
install:
	@test -x $(CLI)/bin/atx2at || { echo 'Run "make cli" first'; exit 1; }
	install -d $(PREFIX)/bin $(PREFIX)/share/atx2at
	install -m 755 $(CLI)/bin/atx2at $(PREFIX)/bin/
	install -m 644 $(CLI)/share/atx2at/* $(PREFIX)/share/atx2at/

# A signed and notarized app for Apple silicon and Intel, zipped for a GitHub release.
release:
	rm -rf build/release
	$(MAKE) app APP=build/release/ATX2AT.app \
		SWIFT_BUILD="swift build -c release --arch arm64 --arch x86_64" \
		SIGN='--options runtime --timestamp --sign "$(SIGN_ID)"'
	ditto -c -k --keepParent build/release/ATX2AT.app build/release/notarize.zip
	xcrun notarytool submit build/release/notarize.zip --keychain-profile "$(NOTARY_PROFILE)" --wait
	rm build/release/notarize.zip
	xcrun stapler staple build/release/ATX2AT.app
	spctl --assess --type execute --verbose build/release/ATX2AT.app
	ditto -c -k --keepParent build/release/ATX2AT.app $(ZIP)
	shasum -a 256 $(ZIP)

# The same for the command line tool. A ticket cannot be stapled to it, so macOS looks it up online.
CLI_NAME = atx2at-cli-$(VERSION)
release-cli:
	rm -rf build/release/$(CLI_NAME) build/release/$(CLI_NAME).zip
	$(MAKE) cli CLI=build/release/$(CLI_NAME) \
		SWIFT_BUILD="swift build -c release --arch arm64 --arch x86_64"
	codesign --force --options runtime --timestamp --identifier com.dependency-injection.atx2at-cli \
		--sign "$(SIGN_ID)" build/release/$(CLI_NAME)/bin/atx2at
	ditto -c -k --keepParent build/release/$(CLI_NAME) build/release/$(CLI_NAME).zip
	xcrun notarytool submit build/release/$(CLI_NAME).zip --keychain-profile "$(NOTARY_PROFILE)" --wait
	shasum -a 256 build/release/$(CLI_NAME).zip

run: app
	open $(APP)

test:
	swift test

# Only reads from the connected converter. Quit the app first.
test-live:
	ATX2AT_LIVE=1 swift test --filter testLive

clean:
	rm -rf build .build
