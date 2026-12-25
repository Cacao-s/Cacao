# Cacao - family allowance app: Android (Kotlin + Compose) and iOS (SwiftUI).
#
#   make setup      install the JDK and check for the Android SDK
#   make check      everything the Android CI gates on; run before push or tag
#   make ios-check  the same for iOS (Mac only)
#
# ios/Cacao.xcodeproj is generated from ios/project.yml; edit that, not the project.
# Windows has no make: make.ps1 carries the same targets.

SHELL        := /bin/bash
VERSION      ?=
ANDROID_HOME ?= /opt/homebrew/share/android-commandlinetools
export ANDROID_HOME

RUN          := mise exec --
GRADLE       := cd android && $(RUN) ./gradlew --console=plain
IOS_DERIVED  := ios/build
IOS_BUILD    := xcodebuild -project ios/Cacao.xcodeproj -derivedDataPath $(IOS_DERIVED) -quiet
IOS_ARCHIVE  := $(IOS_DERIVED)/Cacao.xcarchive
IOS_SOURCES  := ios/Cacao/App ios/Cacao/Core ios/Cacao/UI ios/CoreTests ios/SnapshotTests ios/StressUITests
SIMULATOR    ?= Cacao iPhone 17 Pro Max
RECORD       ?=
APP_VERSION   = $(shell sed -n 's/^ *versionName = "\(.*\)"/\1/p' android/app/build.gradle.kts)

IOS_VERSION   = $(shell sed -n 's/^ *MARKETING_VERSION: "\(.*\)"/\1/p' ios/project.yml)
IOS_CLIENT    = $(shell sed -n 's/^ *GOOGLE_CLIENT_ID: "\(.*\)"/\1/p' ios/project.yml)

.DEFAULT_GOAL := help
.PHONY: help setup generate build run test check clean release _release-ready \
	ios-generate ios-icon ios-build ios-run ios-test ios-snapshots ios-lint ios-fmt ios-check \
	ios-archive ios-ipa ios-release _ios-release-ready

help: ## Show this help
	@awk 'BEGIN {FS = ":.*## "} /^[a-z][a-z0-9-]*:.*## / {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

setup: ## Install the JDK and check for the Android SDK
	mise install
	@test -d "$(ANDROID_HOME)/platform-tools" || { echo "No Android SDK at $(ANDROID_HOME); set ANDROID_HOME" >&2; exit 1; }

generate: ## Regenerate the theme tokens and strings of both apps from shared/
	python3 tools/codegen/tokens.py
	python3 tools/codegen/i18n.py

build: ## Debug APK
	$(GRADLE) assembleDebug

run: ## Install the debug build on the connected device and launch it
	$(GRADLE) installDebug
	adb shell am start -W -n com.ruru.cacao/.MainActivity

test: ## Unit tests
	$(GRADLE) testDebugUnitTest

check: ## Everything CI gates on (codegen up to date, unit tests, debug build)
	$(RUN) bash tools/ci/android.sh

clean: ## Remove build output
	$(GRADLE) clean

release: _release-ready check ## Signed AAB for Google Play; needs VERSION=x.y.z
	$(GRADLE) lintRelease bundleRelease
	@echo "Built android/app/build/outputs/bundle/release/app-release.aab"

_release-ready:
	@test -n "$(VERSION)" || { echo "VERSION is required: make release VERSION=x.y.z" >&2; exit 2; }
	@test "$(VERSION)" = "$(APP_VERSION)" || { echo "versionName is $(APP_VERSION), not $(VERSION)" >&2; exit 1; }
	@test -f android/keystore.properties || { echo "android/keystore.properties is missing; the AAB would be debug-signed" >&2; exit 1; }

ios-generate: ## Regenerate ios/Cacao.xcodeproj from ios/project.yml
	cd ios && xcodegen generate --quiet

# App Store Connect rejects an icon with an alpha channel, and rsvg-convert always writes one.
ios-icon: ## Render the iOS app icon from ios/AppIcon.svg (needs rsvg-convert + ImageMagick)
	rsvg-convert -w 1024 -h 1024 ios/AppIcon.svg | magick - -alpha off -type TrueColor \
		ios/Cacao/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png

ios-build: ios-generate ## Build the iOS app for the simulator
	$(IOS_BUILD) -scheme Cacao -destination 'generic/platform=iOS Simulator' ARCHS=arm64 build

ios-run: ios-build ## Install and launch on SIMULATOR
	xcrun simctl bootstatus '$(SIMULATOR)' -b >/dev/null
	xcrun simctl install '$(SIMULATOR)' $(IOS_DERIVED)/Build/Products/Debug-iphonesimulator/Cacao.app
	xcrun simctl launch --terminate-running-process '$(SIMULATOR)' com.zeyanlin.cacao

ios-test: ios-generate ## iOS unit tests (on the Mac, no simulator)
	$(IOS_BUILD) -scheme CoreTests -destination 'platform=macOS,arch=arm64' test

# On the Mac only: text renders a little differently on other macOS versions.
ios-snapshots: ios-generate ## Compare every iOS screen with its saved image on SIMULATOR (RECORD=1 saves new ones)
	TEST_RUNNER_RECORD=$(RECORD) $(IOS_BUILD) -scheme SnapshotTests \
		-destination 'platform=iOS Simulator,name=$(SIMULATOR)' ARCHS=arm64 test

ios-lint: ## Swift format check
	xcrun swift-format lint --strict --recursive $(IOS_SOURCES)

ios-fmt: ## Format the Swift sources in place
	xcrun swift-format format --in-place --recursive $(IOS_SOURCES)

ios-check: ## Everything CI gates on for iOS (codegen up to date, format, unit tests, build)
	python3 tools/codegen/tokens.py --check
	python3 tools/codegen/i18n.py --check
	$(MAKE) ios-lint
	$(MAKE) ios-test
	$(MAKE) ios-build

ios-archive: ios-generate ## Archive a signed Release build (automatic signing)
	$(IOS_BUILD) -scheme Cacao -configuration Release -destination 'generic/platform=iOS' \
		-archivePath $(IOS_ARCHIVE) -allowProvisioningUpdates archive

# A Homebrew rsync in PATH breaks IPA packaging ("Copy failed"); force the system one.
ios-ipa: ## Export an uploadable .ipa from the archive
	PATH="/usr/bin:/bin:/usr/sbin:/sbin:$$PATH" xcodebuild -exportArchive -quiet \
		-archivePath $(IOS_ARCHIVE) -exportOptionsPlist ios/exportOptions.plist \
		-exportPath $(IOS_DERIVED)/export -allowProvisioningUpdates

ios-release: _ios-release-ready ios-check ios-archive ios-ipa ## Signed .ipa for App Store Connect; needs VERSION=x.y.z
	@echo "Built $(IOS_DERIVED)/export/Cacao.ipa"

_ios-release-ready:
	@test -n "$(VERSION)" || { echo "VERSION is required: make ios-release VERSION=x.y.z" >&2; exit 2; }
	@test "$(VERSION)" = "$(IOS_VERSION)" || { echo "MARKETING_VERSION is $(IOS_VERSION), not $(VERSION)" >&2; exit 1; }
	@test -n "$(IOS_CLIENT)" || { echo "GOOGLE_CLIENT_ID in ios/project.yml is empty; Google backup would not work" >&2; exit 1; }
