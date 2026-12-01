# Ensure standard Go and tool paths are available
export PATH := $(PATH):/usr/local/go/bin:$(HOME)/go/bin

TAG_NAME ?= $(shell git describe --tags --abbrev=0 2>/dev/null || echo "0.1.0")
BUILD_NUMBER ?= $(shell date +%Y%m%d%H%M)
GO ?= go

# Packaging runs through the yoga CLI (see yoga.toml); make install_deps
# installs the version go.mod builds the app with. Artifacts land in dist/<os>/.
YOGA ?= yoga
YOGA_VERSION = $(shell $(GO) list -m -f '{{.Version}}' github.com/mirzakhany/yoga 2>/dev/null || echo "v0.46.0")

# Compilers for CGO
LINUX_CC ?= gcc
WINDOWS_CC ?= x86_64-w64-mingw32-gcc

# Dist directories
DIST_DIR ?= dist

# Ldflags
LDFLAGS_COMMON = -s -w -X github.com/chapar-rest/chapar/version.AppVersion=$(TAG_NAME)
LDFLAGS_WINDOWS = $(LDFLAGS_COMMON) -H=windowsgui

.PHONY: all
all: build_all

.PHONY: install_deps
install_deps:
	$(GO) install github.com/mirzakhany/yoga/cmd/yoga@$(YOGA_VERSION)

# Use this instead of `go mod vendor`: it also restores the tree-sitter C
# sources that `go mod vendor` drops.
.PHONY: vendor
vendor:
	./build/vendor.sh

.PHONY: run
run:
	$(GO) run .

.PHONY: test
test:
	$(GO) test ./...

.PHONY: lint
lint:
	golangci-lint run -c .golangci-lint.yaml

.PHONY: fmt
fmt:
	golangci-lint fmt

.PHONY: clean
clean:
	rm -rf ./$(DIST_DIR)

# ---------------------------------------------------------------------------
# Direct Binary Builds (CGO go build)
# ---------------------------------------------------------------------------

.PHONY: build_linux
build_linux:
	@mkdir -p $(DIST_DIR)/linux
	CGO_ENABLED=1 CC=$(LINUX_CC) GOOS=linux GOARCH=amd64 \
		$(GO) build -trimpath -ldflags "$(LDFLAGS_COMMON)" \
		-o $(DIST_DIR)/linux/chapar .
	@echo "Linux binary built: $(DIST_DIR)/linux/chapar"

.PHONY: build_windows
build_windows:
	@mkdir -p $(DIST_DIR)/windows
	CGO_ENABLED=1 CC=$(WINDOWS_CC) GOOS=windows GOARCH=amd64 \
		$(GO) build -trimpath -ldflags "$(LDFLAGS_WINDOWS)" \
		-o $(DIST_DIR)/windows/Chapar.exe .
	@echo "Windows binary built: $(DIST_DIR)/windows/Chapar.exe"

.PHONY: build_all
build_all: build_linux build_windows cli_all

# ---------------------------------------------------------------------------
# CLI Runner Targets
# ---------------------------------------------------------------------------

.PHONY: cli
cli:
	@mkdir -p $(DIST_DIR)
	CGO_ENABLED=0 $(GO) build -trimpath -o $(DIST_DIR)/chapar-cli ./cmd/chapar-cli

.PHONY: cli_linux
cli_linux:
	@mkdir -p $(DIST_DIR)/cli
	CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
		$(GO) build -trimpath -ldflags "$(LDFLAGS_COMMON)" \
		-o $(DIST_DIR)/cli/chapar-cli-linux-amd64 ./cmd/chapar-cli

.PHONY: cli_windows
cli_windows:
	@mkdir -p $(DIST_DIR)/cli
	CGO_ENABLED=0 GOOS=windows GOARCH=amd64 \
		$(GO) build -trimpath -ldflags "$(LDFLAGS_COMMON)" \
		-o $(DIST_DIR)/cli/chapar-cli-windows-amd64.exe ./cmd/chapar-cli

.PHONY: cli_all
cli_all: cli_linux cli_windows

# The chapar-cli archives a release ships, for every platform, in dist/cli.
.PHONY: cli_release
cli_release:
	./build/cli-release.sh $(TAG_NAME) $(DIST_DIR)/cli

# ---------------------------------------------------------------------------
# Release Packaging Targets (via Yoga CLI)
# ---------------------------------------------------------------------------

.PHONY: package_linux
package_linux:
	$(YOGA) package -os linux -version $(TAG_NAME)

.PHONY: package_windows
package_windows:
	CC=$(WINDOWS_CC) CGO_ENABLED=1 $(YOGA) package -os windows -arch amd64 -version $(TAG_NAME)

.PHONY: package_all
package_all: package_linux package_windows

# ---------------------------------------------------------------------------
# macOS Targets
# ---------------------------------------------------------------------------

# Unsigned (ad-hoc) DMGs for local testing.
.PHONY: build_macos
build_macos:
	$(YOGA) package -os darwin -arch amd64 -version $(TAG_NAME)
	$(YOGA) package -os darwin -arch arm64 -version $(TAG_NAME)

# Developer ID signed, notarized and stapled DMGs. Needs IDENTITY
# ("Developer ID Application: Name (TEAMID)") plus APPLE_ID, APPLE_TEAM_ID
# and APPLE_APP_SPECIFIC_PASSWORD (or NOTARY_KEYCHAIN_PROFILE).
.PHONY: build_macos_signed
build_macos_signed:
	@if [ -z "$(IDENTITY)" ]; then echo "ERROR: IDENTITY is not set"; exit 1; fi
	$(YOGA) package -os darwin -arch amd64 -version $(TAG_NAME) -build-number $(BUILD_NUMBER) -sign "$(IDENTITY)" -notarize
	$(YOGA) package -os darwin -arch arm64 -version $(TAG_NAME) -build-number $(BUILD_NUMBER) -sign "$(IDENTITY)" -notarize

# Universal, sandboxed, signed .pkg for App Store Connect.
.PHONY: build_appstore
build_appstore:
	@if [ -z "$(APPLE_TEAM_ID)" ]; then echo "ERROR: APPLE_TEAM_ID is not set"; exit 1; fi
	$(YOGA) package -os darwin -arch universal -format pkg \
		-version $(TAG_NAME) -build-number $(BUILD_NUMBER) \
		-sign "Apple Distribution: Mohsen Mirzakhani ($(APPLE_TEAM_ID))" \
		-installer-sign "3rd Party Mac Developer Installer: Mohsen Mirzakhani ($(APPLE_TEAM_ID))" \
		-entitlements build/appstore/entitlements.plist

.PHONY: upload_appstore
upload_appstore:
	@if [ -z "$(APPLE_ID)" ] || [ -z "$(APPLE_APP_SPECIFIC_PASSWORD)" ]; then \
		echo "ERROR: APPLE_ID and APPLE_APP_SPECIFIC_PASSWORD must be set"; exit 1; \
	fi
	xcrun altool --upload-app -f ./$(DIST_DIR)/darwin/chapar-macos-$(TAG_NAME)-universal.pkg -t macos -u "$(APPLE_ID)" -p "$(APPLE_APP_SPECIFIC_PASSWORD)" --verbose
