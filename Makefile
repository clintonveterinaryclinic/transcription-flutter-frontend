# Run "make help" to see what it can do

# What to build: linux, windows, macos, apk, or ios
PLATFORM ?= linux

.PHONY: build proto copy-protos run test help

build: proto ## Build the app for Linux, or for another platform with PLATFORM=apk
	flutter build $(PLATFORM) --release

proto: | local-dev/proto ## Generate the Dart code for the protos
	dart run tool/apply_proto.dart

copy-protos: | local-dev/proto ## Copy the protos for the releases on GitHub, after updating local-dev
	dart run tool/copy_protos.dart

run: proto ## Start the app
	flutter run

test: proto ## Check the code, and run the tests
	flutter analyze
	flutter test

help: ## Show this list
	@awk -F ':.*## ' '/^[a-z-]+:.*## / { printf "  make %-12s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

local-dev/proto:
	@echo "There are no protos. Run: git submodule update --init" >&2; exit 1
