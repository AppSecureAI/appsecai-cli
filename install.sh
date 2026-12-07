#!/bin/bash
set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
VERSION="${APPSECAI_VERSION:-latest}"
GITHUB_REPO="${GITHUB_REPO:-AppSecureAI/appsecai-cli}"
INSTALL_DIR="/usr/local/bin"
INSTALL_PATH="${INSTALL_DIR}/appsecai"
LEGACY_INSTALL_PATH="${INSTALL_DIR}/appsecai-cli"
# Set APPSECAI_ALLOW_INSECURE=1 to bypass checksum verification (testing/dev only)
ALLOW_INSECURE="${APPSECAI_ALLOW_INSECURE:-0}"

# Validate the release tag before it can become part of a download URL.
validate_appsecai_version() {
  local candidate="$1"
  # Character ranges below must match ASCII only, whatever the caller's locale.
  local LC_ALL=C
  # Bound URLs and validation work; under the C locale this is a byte count.
  if [[ ${#candidate} -gt 128 ]]; then
    return 1
  fi
  local version_pattern='^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-([0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*))?$'

  if [[ "$candidate" == "latest" ]]; then
    return 0
  fi

  # Keep the input to SemVer's ASCII alphabet. This also rejects build
  # metadata and line breaks before Bash's regular expression is evaluated.
  case "$candidate" in
    *[!A-Za-z0-9.-]*|'')
      return 1
      ;;
  esac

  if [[ ! "$candidate" =~ $version_pattern ]]; then
    return 1
  fi

  # SemVer numeric prerelease identifiers may not contain leading zeroes.
  if [[ "$candidate" == *-* ]]; then
    local prerelease="${candidate#*-}"
    local -a prerelease_identifiers
    local identifier
    IFS='.' read -r -a prerelease_identifiers <<< "$prerelease"
    for identifier in "${prerelease_identifiers[@]}"; do
      if [[ "$identifier" =~ ^[0-9]+$ && "$identifier" == 0* && "$identifier" != "0" ]]; then
        return 1
      fi
    done
  fi

  return 0
}

if ! validate_appsecai_version "$VERSION"; then
  echo -e "${RED}Error: Invalid APPSECAI_VERSION.${NC}"
  echo "Use 'latest' or 'vMAJOR.MINOR.PATCH' with an optional SemVer prerelease suffix."
  exit 1
fi

# Detect OS and architecture
OS="$(uname -s)"
ARCH="$(uname -m)"

# Banner
echo -e "${BLUE}"
echo "╔═══════════════════════════════════╗"
echo "║   AppSecAI CLI Installer          ║"
echo "╚═══════════════════════════════════╝"
echo -e "${NC}"
echo ""

# Platform detection
case "$OS" in
  Darwin)
    OS_TYPE="macos"
    ;;
  Linux)
    OS_TYPE="linux"
    ;;
  *)
    echo -e "${RED}Error: Unsupported OS: $OS${NC}"
    echo "Currently supported: macOS, Linux"
    echo "Windows support coming soon."
    exit 1
    ;;
esac

case "$ARCH" in
  x86_64 | amd64)
    ARCH_TYPE="x64"
    ;;
  arm64 | aarch64)
    ARCH_TYPE="arm64"
    ;;
  *)
    echo -e "${RED}Error: Unsupported architecture: $ARCH${NC}"
    echo "Supported: x64, arm64"
    exit 1
    ;;
esac

# Explicit Linux ARM64 support check.
# Linux ARM64 artifacts are not yet published. Fail fast with clear guidance
# rather than letting the download attempt fail with a confusing 404 error.
if [ "$OS_TYPE" = "linux" ] && [ "$ARCH_TYPE" = "arm64" ]; then
  echo -e "${RED}Error: Linux ARM64 is not yet supported.${NC}"
  echo ""
  echo "Supported platforms:"
  echo "  macOS arm64 (Apple Silicon)"
  echo "  macOS x64   (Intel)"
  echo "  Linux x64"
  echo ""
  echo "Linux ARM64 support is planned for a future release."
  exit 1
fi

BINARY_NAME="appsecai-${OS_TYPE}-${ARCH_TYPE}"

echo "Detected system: ${OS_TYPE} ${ARCH_TYPE}"
echo ""

# Check the commands the installer runs before downloading anything, so a
# minimal system fails here with a clear message rather than later with a
# misleading verification error. Binary format checks read header bytes with
# od instead of file(1), which minimal Linux images often omit.
REQUIRED_COMMANDS="awk grep od tr"
if [ "$OS_TYPE" = "macos" ]; then
  REQUIRED_COMMANDS="$REQUIRED_COMMANDS otool codesign"
fi
missing_commands=""
for required_command in $REQUIRED_COMMANDS; do
  if ! command -v "$required_command" &> /dev/null; then
    missing_commands="${missing_commands} ${required_command}"
  fi
done
if [ -n "$missing_commands" ]; then
  echo -e "${RED}Error: Missing required command(s):${missing_commands}${NC}"
  echo "Install them with your system package manager, then run the installer again."
  if [ "$OS_TYPE" = "macos" ]; then
    echo "  otool and codesign: xcode-select --install"
  else
    echo "  od and tr are part of coreutils:"
    echo "    Debian/Ubuntu: apt-get install coreutils"
    echo "    Fedora/RHEL:   dnf install coreutils"
    echo "    Alpine:        apk add coreutils"
  fi
  exit 1
fi

# Security: Validate URL uses HTTPS (except localhost for testing)
validate_https() {
  local url="$1"

  # Allow localhost/127.0.0.1 for local testing
  if echo "$url" | grep -qE '^https?://(localhost|127\.0\.0\.1)'; then
    return 0
  fi

  # Require HTTPS for all other URLs
  if ! echo "$url" | grep -qE '^https://'; then
    echo -e "${RED}Error: HTTPS required for security${NC}"
    echo "URL: $url"
    echo "Only HTTPS URLs are allowed (HTTP is insecure)"
    exit 1
  fi
}

# Set download URLs
if [ "$VERSION" = "latest" ]; then
  DOWNLOAD_URL="https://github.com/${GITHUB_REPO}/releases/latest/download/${BINARY_NAME}"
  CHECKSUM_URL="https://github.com/${GITHUB_REPO}/releases/latest/download/checksums.txt"
else
  DOWNLOAD_URL="https://github.com/${GITHUB_REPO}/releases/download/${VERSION}/${BINARY_NAME}"
  CHECKSUM_URL="https://github.com/${GITHUB_REPO}/releases/download/${VERSION}/checksums.txt"
fi

# Validate URLs are secure
validate_https "$DOWNLOAD_URL"
validate_https "$CHECKSUM_URL"

# Check for curl or wget
if command -v curl &> /dev/null; then
  DOWNLOADER="curl"
elif command -v wget &> /dev/null; then
  DOWNLOADER="wget"
else
  echo -e "${RED}Error: curl or wget is required${NC}"
  echo "Install with: brew install curl  (macOS)"
  echo "           or: apt-get install curl  (Linux)"
  exit 1
fi

# Download binary
echo -e "${BLUE}→${NC} Downloading appsecai CLI..."
TMP_FILE="/tmp/appsecai-$$"
# Clean only paths created by this invocation, including destination staging.
STAGING_DIR=""
STAGING_USES_SUDO=0
cleanup_install() {
  rm -f "$TMP_FILE" "${TMP_CHECKSUM:-}"
  if [ -n "$STAGING_DIR" ]; then
    if [ "$STAGING_USES_SUDO" -eq 1 ]; then
      sudo rm -f "$STAGING_DIR/appsecai"
      sudo rmdir "$STAGING_DIR"
    else
      rm -f "$STAGING_DIR/appsecai"
      rmdir "$STAGING_DIR"
    fi
  fi
}
trap cleanup_install EXIT

if [ "$DOWNLOADER" = "curl" ]; then
  if ! curl -fsSL "$DOWNLOAD_URL" -o "$TMP_FILE"; then
    echo -e "${RED}Error: Download failed${NC}"
    echo "URL: $DOWNLOAD_URL"
    exit 1
  fi
else
  if ! wget -q "$DOWNLOAD_URL" -O "$TMP_FILE"; then
    echo -e "${RED}Error: Download failed${NC}"
    echo "URL: $DOWNLOAD_URL"
    exit 1
  fi
fi

# Verify download
if [ ! -f "$TMP_FILE" ] || [ ! -s "$TMP_FILE" ]; then
  echo -e "${RED}Error: Downloaded file is empty or missing${NC}"
  exit 1
fi

# ---------------------------------------------------------------------------
# Checksum verification — runs BEFORE any execution of the downloaded binary.
# Fail closed by default: missing file, missing entry, or missing tool all
# abort installation. Set APPSECAI_ALLOW_INSECURE=1 to bypass (dev/CI only).
# ---------------------------------------------------------------------------
allow_insecure_warning() {
  echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo -e "${RED}⚠  SECURITY WARNING — INSECURE OVERRIDE  ⚠${NC}"
  echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo -e "${YELLOW}APPSECAI_ALLOW_INSECURE=1 is set.${NC}"
  echo -e "${YELLOW}Binary integrity is NOT being verified.${NC}"
  echo -e "${YELLOW}This override is for testing/development only.${NC}"
  echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo ""
}

echo -e "${BLUE}→${NC} Downloading checksums..."
TMP_CHECKSUM="/tmp/appsecai-checksums-$$"
checksum_download_ok=1

if [ "$DOWNLOADER" = "curl" ]; then
  if ! curl -fsSL "$CHECKSUM_URL" -o "$TMP_CHECKSUM" 2>/dev/null; then
    checksum_download_ok=0
  fi
else
  if ! wget -q "$CHECKSUM_URL" -O "$TMP_CHECKSUM" 2>/dev/null; then
    checksum_download_ok=0
  fi
fi

if [ "$checksum_download_ok" -eq 0 ] || [ ! -f "$TMP_CHECKSUM" ] || [ ! -s "$TMP_CHECKSUM" ]; then
  if [ "$ALLOW_INSECURE" = "1" ]; then
    allow_insecure_warning
  else
    echo -e "${RED}Error: Checksum file could not be downloaded.${NC}"
    echo "This may indicate a network issue or an incomplete release."
    echo ""
    echo "To bypass (not recommended, testing/dev only):"
    echo "  APPSECAI_ALLOW_INSECURE=1 bash <installer>"
    rm -f "$TMP_FILE" "$TMP_CHECKSUM"
    exit 1
  fi
else
  echo -e "${BLUE}→${NC} Verifying checksum..."
  expected_checksum=$(grep "${BINARY_NAME}" "$TMP_CHECKSUM" 2>/dev/null | awk '{print $1}' || true)

  if [ -z "$expected_checksum" ]; then
    if [ "$ALLOW_INSECURE" = "1" ]; then
      allow_insecure_warning
    else
      echo -e "${RED}Error: No checksum entry found for ${BINARY_NAME} in checksums.txt.${NC}"
      echo ""
      echo "To bypass (not recommended, testing/dev only):"
      echo "  APPSECAI_ALLOW_INSECURE=1 bash <installer>"
      rm -f "$TMP_FILE" "$TMP_CHECKSUM"
      exit 1
    fi
  else
    if command -v shasum &> /dev/null; then
      actual_checksum=$(shasum -a 256 "$TMP_FILE" | awk '{print $1}')
    elif command -v sha256sum &> /dev/null; then
      actual_checksum=$(sha256sum "$TMP_FILE" | awk '{print $1}')
    else
      if [ "$ALLOW_INSECURE" = "1" ]; then
        allow_insecure_warning
        actual_checksum=""
      else
        echo -e "${RED}Error: Neither shasum nor sha256sum found. Cannot verify binary integrity.${NC}"
        echo "Install shasum (macOS) or sha256sum (Linux) before installing."
        echo ""
        echo "To bypass (not recommended, testing/dev only):"
        echo "  APPSECAI_ALLOW_INSECURE=1 bash <installer>"
        rm -f "$TMP_FILE" "$TMP_CHECKSUM"
        exit 1
      fi
    fi

    if [ -n "$actual_checksum" ]; then
      if [ "$expected_checksum" = "$actual_checksum" ]; then
        echo -e "${GREEN}  ✓ Checksum verified${NC}"
      else
        echo -e "${RED}Error: Checksum verification failed${NC}"
        echo "Expected: $expected_checksum"
        echo "Actual:   $actual_checksum"
        rm -f "$TMP_FILE" "$TMP_CHECKSUM"
        exit 1
      fi
    fi
  fi
  rm -f "$TMP_CHECKSUM"
fi

# ---------------------------------------------------------------------------
# Binary format and signature validation — after checksum, before install,
# no execution of the downloaded file.
# ---------------------------------------------------------------------------
# Print the first N bytes of a file as lowercase hex with no separators.
read_header_hex() {
  local path="$1"
  local byte_count="$2"
  od -An -tx1 -v -N "$byte_count" "$path" | tr -d ' \t\n' | tr 'ABCDEF' 'abcdef'
}

report_format_error() {
  local message="$1"
  local header_hex="$2"
  echo -e "${RED}Error: ${message}${NC}"
  if [ -n "$header_hex" ]; then
    echo "Details: file starts with bytes ${header_hex:0:40}"
  else
    echo "Details: file is empty"
  fi
  exit 1
}

validate_binary_format() {
  local file="$1"

  echo -e "${BLUE}→${NC} Validating binary format..."

  if [ ! -f "$file" ] || [ ! -s "$file" ]; then
    echo -e "${RED}Error: Downloaded binary missing during validation${NC}"
    exit 1
  fi

  # Both headers are little-endian on the supported platforms; 64 bytes
  # covers the ELF64 and Mach-O 64-bit headers.
  local header_hex
  if ! header_hex=$(read_header_hex "$file" 64); then
    echo -e "${RED}Error: Could not read the downloaded binary header with od${NC}"
    exit 1
  fi

  case "${OS_TYPE}-${ARCH_TYPE}" in
    linux-x64)
      # ELF magic 7f 45 4c 46, class 02 (64-bit), data 01 (little-endian),
      # e_type 02 00 (executable) or 03 00 (position-independent executable).
      if [ "${header_hex:0:12}" != "7f454c460201" ]; then
        report_format_error "Downloaded file is not a Linux x64 ELF executable" "$header_hex"
      fi
      case "${header_hex:32:4}" in
        0200 | 0300) ;;
        *) report_format_error "Downloaded file is not a Linux x64 ELF executable" "$header_hex" ;;
      esac
      # e_machine 3e 00 (x86-64).
      if [ "${header_hex:36:4}" != "3e00" ]; then
        report_format_error "Downloaded file architecture mismatch (expected x64)" "$header_hex"
      fi
      ;;
    macos-arm64 | macos-x64)
      # Mach-O 64-bit magic cf fa ed fe, filetype 02 00 00 00 (MH_EXECUTE).
      if [ "${header_hex:0:8}" != "cffaedfe" ] || [ "${header_hex:24:8}" != "02000000" ]; then
        report_format_error "Downloaded file is not a macOS Mach-O executable" "$header_hex"
      fi
      # cputype 0c 00 00 01 (arm64) or 07 00 00 01 (x86-64).
      local expected_cpu_type="07000001"
      if [ "$ARCH_TYPE" = "arm64" ]; then
        expected_cpu_type="0c000001"
      fi
      if [ "${header_hex:8:8}" != "$expected_cpu_type" ]; then
        report_format_error "Downloaded file architecture mismatch (expected ${ARCH_TYPE})" "$header_hex"
      fi
      ;;
    *)
      echo -e "${RED}Error: No binary format check for ${OS_TYPE} ${ARCH_TYPE}${NC}"
      exit 1
      ;;
  esac

  if [ "$OS_TYPE" = "macos" ]; then
    local load_commands
    if ! load_commands=$(otool -l "$file" 2>&1); then
      echo -e "${RED}Error: otool could not read the downloaded macOS binary${NC}"
      echo "Install the Xcode Command Line Tools with: xcode-select --install"
      echo "Details: $load_commands"
      exit 1
    fi
    case "$load_commands" in
      *LC_CODE_SIGNATURE*) ;;
      *)
        echo -e "${RED}Error: Downloaded macOS binary is missing LC_CODE_SIGNATURE${NC}"
        echo "This indicates a malformed/tampered artifact and it may be killed at launch."
        exit 1
        ;;
    esac
    if ! codesign -dv --verbose=2 "$file" >/dev/null 2>&1; then
      echo -e "${RED}Error: Downloaded macOS binary has an invalid/unreadable code signature${NC}"
      echo "This indicates a malformed artifact and it may not execute."
      exit 1
    fi
  fi

  echo -e "${GREEN}✓ Binary format validated${NC}"
}

# Validate and set permissions after install
validate_and_set_permissions() {
  local file="$1"
  local expected_perms="755"

  echo -e "${BLUE}→${NC} Setting binary permissions..."

  # Set explicit permissions and ownership
  if command -v sudo &> /dev/null && [ "$(id -u)" != "0" ]; then
    sudo chown root:$([ "$OS_TYPE" = "macos" ] && echo "wheel" || echo "root") "$file" 2>/dev/null || true
    sudo chmod "$expected_perms" "$file"
  else
    chmod "$expected_perms" "$file"
  fi

  # Verify permissions
  local actual_perms
  if [ "$OS_TYPE" = "macos" ]; then
    actual_perms=$(stat -f '%p' "$file" 2>/dev/null | tail -c 4)
  else
    actual_perms=$(stat -c '%a' "$file" 2>/dev/null)
  fi

  actual_perms=${actual_perms#0}

  if [ "$actual_perms" != "$expected_perms" ]; then
    echo -e "${YELLOW}Warning: Binary has unexpected permissions: $actual_perms${NC}"
    echo -e "${YELLOW}Expected: $expected_perms (rwxr-xr-x)${NC}"
    echo ""
    echo "To fix manually:"
    echo "  sudo chmod $expected_perms $file"
    return 1
  fi

  echo -e "${GREEN}✓ Permissions validated: $actual_perms${NC}"
  return 0
}

install_binary() {
  local tmp_file="$1"
  local install_path="$2"

  echo -e "${BLUE}→${NC} Installing to ${INSTALL_DIR}..."

  if [ -w "$INSTALL_DIR" ]; then
    mv "$tmp_file" "$install_path" && chmod 755 "$install_path"
    ln -sf "$install_path" "$LEGACY_INSTALL_PATH"
  else
    echo -e "${YELLOW}  Requesting sudo access to install to ${INSTALL_DIR}${NC}"
    if sudo mv "$tmp_file" "$install_path" && \
       sudo chmod 755 "$install_path" && \
       sudo ln -sf "$install_path" "$LEGACY_INSTALL_PATH"; then
      echo -e "${GREEN}  ✓ Installed successfully${NC}"
    else
      echo -e "${RED}Error: Installation failed${NC}"
      rm -f "$tmp_file"
      exit 1
    fi
  fi
}

# Integrity verified above — now safe to validate format and install
validate_binary_format "$TMP_FILE"
# Stage on the destination filesystem: /tmp may be mounted noexec.
# A private directory avoids collisions and preserves the current installation
# until the candidate passes its smoke check. Execute as the invoking user.
if [ -w "$INSTALL_DIR" ]; then
  STAGING_DIR=$(mktemp -d "$INSTALL_DIR/.appsecai-install.XXXXXX")
  cp "$TMP_FILE" "$STAGING_DIR/appsecai"
  chmod 755 "$STAGING_DIR/appsecai"
else
  STAGING_USES_SUDO=1
  STAGING_DIR=$(sudo mktemp -d "$INSTALL_DIR/.appsecai-install.XXXXXX")
  sudo cp "$TMP_FILE" "$STAGING_DIR/appsecai"
  sudo chmod 755 "$STAGING_DIR" "$STAGING_DIR/appsecai"
fi
STAGED_BINARY="$STAGING_DIR/appsecai"
if [ "$OS_TYPE" = "macos" ]; then
  if [ "$STAGING_USES_SUDO" -eq 1 ]; then
    sudo xattr -d com.apple.quarantine "$STAGED_BINARY" 2>/dev/null || true
  else
    xattr -d com.apple.quarantine "$STAGED_BINARY" 2>/dev/null || true
  fi
fi
echo -e "${BLUE}→${NC} Running install-time smoke check..."
smoke_output=""
if ! smoke_output=$("$STAGED_BINARY" --help 2>&1); then
  echo -e "${RED}Error: Downloaded binary failed smoke check (--help)${NC}"
  echo "Output:"
  echo "$smoke_output"
  rm -f "$TMP_FILE"
  exit 1
fi
install_binary "$STAGED_BINARY" "$INSTALL_PATH"

# Validate permissions immediately after install
validate_and_set_permissions "$INSTALL_PATH"

# Remove quarantine attribute on macOS (prevents Gatekeeper warning)
if [ "$OS_TYPE" = "macos" ]; then
  xattr -d com.apple.quarantine "$INSTALL_PATH" 2>/dev/null || true
fi

# Verify installation
if [ -x "$INSTALL_PATH" ]; then
  VERSION_OUTPUT=$("$INSTALL_PATH" --version 2>&1 || echo "unknown")

  echo ""
  echo -e "${GREEN}╔═══════════════════════════════════╗${NC}"
  echo -e "${GREEN}║  ✓ Installation successful!      ║${NC}"
  echo -e "${GREEN}╚═══════════════════════════════════╝${NC}"
  echo ""
  echo -e "${BLUE}Version:${NC} ${VERSION_OUTPUT}"
  echo ""
  echo -e "${BLUE}Get started:${NC}"
  echo "  appsecai login"
  echo "  appsecai submit <file> -r owner/repo -b main"
  echo ""
  echo -e "${BLUE}Documentation:${NC} https://docs.appsecai.io"
  echo -e "${BLUE}Support:${NC} support@appsecai.io"
  echo ""
else
  echo -e "${RED}Error: Installation failed - binary not executable${NC}"
  exit 1
fi
