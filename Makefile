SIM ?= iPhone 17
.PHONY: project test build-sim build-device

project:            ## Regenerate Commonplace.xcodeproj from project.yml
	xcodegen generate

test:               ## Run core package tests on the Mac
	cd CommonplaceCore && swift test

build-sim:          ## Build app + extension for the simulator (no signing)
	xcodebuild -project Commonplace.xcodeproj -scheme Commonplace \
	  -destination 'platform=iOS Simulator,name=$(SIM)' build

build-device:       ## Build for a real device (needs DEVELOPMENT_TEAM)
	xcodebuild -project Commonplace.xcodeproj -scheme Commonplace \
	  -destination 'generic/platform=iOS' -allowProvisioningUpdates build
