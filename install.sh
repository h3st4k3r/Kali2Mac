#!/usr/bin/env bash
# Kali2Mac 1.2.0 - native macOS toolkit management.
# No target data or credentials are required.

set -Eeuo pipefail
IFS=$'\n\t'

TOOLKIT_NAME="Kali2Mac"
TOOLKIT_VERSION="1.2.0"

DEFAULT_INSTALL_DIR="$HOME/Security"
DEFAULT_BIN_DIR="$HOME/.local/bin"
DEFAULT_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/kali2mac"
DEFAULT_PIPX_HOME="$HOME/.local/share/pipx"

INSTALL_DIR="$DEFAULT_INSTALL_DIR"
BIN_DIR="$DEFAULT_BIN_DIR"
CONFIG_DIR="$DEFAULT_CONFIG_DIR"
PIPX_HOME="$DEFAULT_PIPX_HOME"

ASSUME_YES=0
CHECK_ONLY=0
FORCE=0
SKIP_CASKS=0
SKIP_WORDLISTS=0
WITH_WFUZZ=0

BREW_PREFIX=""
PYTHON_BIN=""
GEM_BIN=""
WORDLISTS_DIR=""
SECLISTS_DIR=""
ROCKYOU_FILE=""
ZAP_APP_PATH="$HOME/Applications/ZAP.app"

FORMULAE=(
  bash grep coreutils findutils gnu-sed gnu-tar gawk make
  git git-lfs wget curl jq yq ripgrep fd tree tmux watch rsync
  sevenzip xz zstd ca-certificates openssl@3 sqlite pkgconf
  python@3.12 pipx ruby@3.4 rust go
  nmap masscan rustscan arp-scan socat mtr iperf3 bind whois
  openvpn ntp openldap samba krb5 freerdp proxychains-ng sshuttle tor
  ffuf gobuster feroxbuster nikto sqlmap nuclei httpx amass
  subfinder naabu katana testssl sslscan
  hashcat john-jumbo hydra pwntools radare2 ghidra binwalk yara exiftool
  jadx apktool semgrep trivy grype
  aircrack-ng bettercap ettercap hcxtools
)

CASKS=(
  android-platform-tools
  xquartz
  wireshark-app
  burp-suite
)

usage() {
  cat <<'EOF'
Kali2Mac installer

Usage:
  ./install.sh [options]

Options:
  --install-dir PATH   Toolkit data and source root (default: $HOME/Security)
  --bin-dir PATH       Executable directory (default: $HOME/.local/bin)
  --check              Run prerequisite checks without changing the system
  --yes                Accept installer confirmations where possible
  --force              Reinstall or refresh existing managed content
  --skip-casks         Skip graphical applications, XQuartz and OWASP ZAP
  --skip-wordlists     Skip RockYou and Kali SecLists installation
  --with-wfuzz         Try the optional Wfuzz installation from upstream
  -h, --help           Show this help

The installer is designed for Apple Silicon and Intel macOS systems. Ligolo-ng
is the managed tunnelling tool.
EOF
}

log() {
  printf '[INFO] %s\n' "$*"
}

ok() {
  printf '[OK]   %s\n' "$*"
}

warn() {
  printf '[WARN] %s\n' "$*" >&2
}

die() {
  printf '[ERROR] %s\n' "$*" >&2
  exit 1
}

section() {
  printf '\n== %s ==\n' "$*"
}

on_error() {
  local exit_code=$?
  printf '[ERROR] Installation stopped at line %s (exit code %s).\n' "$1" "$exit_code" >&2
  exit "$exit_code"
}

trap 'on_error "$LINENO"' ERR

expand_path() {
  case "$1" in
    "~") printf '%s\n' "$HOME" ;;
    "~/"*) printf '%s/%s\n' "$HOME" "${1#\~/}" ;;
    /*) printf '%s\n' "$1" ;;
    *) printf '%s/%s\n' "$PWD" "$1" ;;
  esac
}

confirm() {
  local prompt=$1
  local reply

  if [ "$ASSUME_YES" -eq 1 ]; then
    return 0
  fi

  printf '%s [y/N] ' "$prompt"
  read -r reply
  case "$reply" in
    y|Y|yes|YES) return 0 ;;
    *) return 1 ;;
  esac
}

prepend_path() {
  if [ -d "$1" ]; then
    PATH="$1:$PATH"
  fi
}

parse_arguments() {
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --install-dir)
        [ "$#" -ge 2 ] || die "--install-dir requires a path."
        INSTALL_DIR=$(expand_path "$2")
        shift 2
        ;;
      --bin-dir)
        [ "$#" -ge 2 ] || die "--bin-dir requires a path."
        BIN_DIR=$(expand_path "$2")
        shift 2
        ;;
      --check)
        CHECK_ONLY=1
        shift
        ;;
      --yes)
        ASSUME_YES=1
        shift
        ;;
      --force)
        FORCE=1
        shift
        ;;
      --skip-casks)
        SKIP_CASKS=1
        shift
        ;;
      --with-wfuzz)
        WITH_WFUZZ=1
        shift
        ;;
      --skip-wordlists)
        SKIP_WORDLISTS=1
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        die "Unknown option: $1"
        ;;
    esac
  done

  WORDLISTS_DIR="$INSTALL_DIR/wordlists"
  SECLISTS_DIR="$WORDLISTS_DIR/SecLists"
  ROCKYOU_FILE="$WORDLISTS_DIR/rockyou.txt"
}

print_requirements() {
  cat <<'EOF'
Required before installation:
  - macOS 12 or newer on Apple Silicon or Intel
  - An administrator account for XQuartz, Wireshark and networking components
  - Xcode Command Line Tools
  - Internet access to GitHub, Homebrew and the Kali package mirror
  - At least 12 GiB of free disk space (more is recommended)

The installer can install Homebrew when it is missing. Xcode Command Line
Tools require Apple's interactive installer and may require a rerun afterwards.
EOF
}

check_prerequisites() {
  local failures=0
  local warnings=0
  local architecture
  local available_kb
  local required_kb=$((12 * 1024 * 1024))

  section "Prerequisite check"

  if [ "$(uname -s 2>/dev/null || true)" = "Darwin" ]; then
    ok "macOS detected: $(sw_vers -productVersion 2>/dev/null || printf 'unknown')"
  else
    warn "This installer only supports macOS."
    failures=$((failures + 1))
  fi

  architecture=$(uname -m 2>/dev/null || true)
  case "$architecture" in
    arm64|x86_64) ok "Supported architecture: $architecture" ;;
    *)
      warn "Unsupported architecture: ${architecture:-unknown}"
      failures=$((failures + 1))
      ;;
  esac

  if xcode-select -p >/dev/null 2>&1; then
    ok "Xcode Command Line Tools detected."
  else
    warn "Xcode Command Line Tools are missing."
    failures=$((failures + 1))
  fi

  if command -v brew >/dev/null 2>&1 || [ -x /opt/homebrew/bin/brew ] || [ -x /usr/local/bin/brew ]; then
    ok "Homebrew detected."
  else
    warn "Homebrew is missing and will need to be installed."
    warnings=$((warnings + 1))
  fi

  available_kb=$(df -Pk "$HOME" 2>/dev/null | awk 'NR == 2 {print $4}')
  if [ -n "$available_kb" ] && [ "$available_kb" -ge "$required_kb" ]; then
    ok "At least 12 GiB of free disk space is available."
  else
    warn "Less than 12 GiB may be available. The full wordlist set is large."
    warnings=$((warnings + 1))
  fi

  if /usr/bin/curl -fsSI --max-time 10 https://github.com >/dev/null 2>&1; then
    ok "GitHub is reachable."
  else
    warn "GitHub could not be reached. Check DNS, VPN and proxy settings."
    failures=$((failures + 1))
  fi

  if /usr/bin/curl -fsSI --max-time 10 https://formulae.brew.sh >/dev/null 2>&1; then
    ok "Homebrew services are reachable."
  else
    warn "Homebrew services could not be reached."
    failures=$((failures + 1))
  fi

  if [ "$SKIP_WORDLISTS" -eq 0 ]; then
    if /usr/bin/curl -fsSI --max-time 10 https://http.kali.org/kali/pool/main/ >/dev/null 2>&1; then
      ok "Kali package mirror is reachable."
    else
      warn "The Kali package mirror could not be reached."
      failures=$((failures + 1))
    fi
  fi

  printf '[INFO] Prerequisite result: %s failure(s), %s warning(s).\n' "$failures" "$warnings"
  return "$failures"
}

ensure_command_line_tools() {
  if xcode-select -p >/dev/null 2>&1; then
    return
  fi

  warn "Xcode Command Line Tools are required."
  xcode-select --install >/dev/null 2>&1 || true
  die "Complete the Apple installation dialog, then run install.sh again."
}

ensure_homebrew() {
  local brew_path=""

  if command -v brew >/dev/null 2>&1; then
    brew_path=$(command -v brew)
  elif [ -x /opt/homebrew/bin/brew ]; then
    brew_path=/opt/homebrew/bin/brew
  elif [ -x /usr/local/bin/brew ]; then
    brew_path=/usr/local/bin/brew
  fi

  if [ -z "$brew_path" ]; then
    confirm "Homebrew is missing. Install it now?" || die "Homebrew is required."
    /bin/bash -c "$(/usr/bin/curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

    if [ -x /opt/homebrew/bin/brew ]; then
      brew_path=/opt/homebrew/bin/brew
    elif [ -x /usr/local/bin/brew ]; then
      brew_path=/usr/local/bin/brew
    else
      die "Homebrew installation completed but brew was not found."
    fi
  fi

  eval "$("$brew_path" shellenv)"
  BREW_PREFIX=$(brew --prefix)
  ok "Homebrew prefix: $BREW_PREFIX"
}

configure_runtime_environment() {
  BREW_PREFIX=${BREW_PREFIX:-$(brew --prefix)}

  prepend_path "$BREW_PREFIX/opt/whois/bin"
  prepend_path "$BREW_PREFIX/opt/bind/bin"
  prepend_path "$BREW_PREFIX/opt/bind/sbin"
  prepend_path "$BREW_PREFIX/opt/openldap/bin"
  prepend_path "$BREW_PREFIX/opt/krb5/bin"
  prepend_path "$BREW_PREFIX/opt/sqlite/bin"
  prepend_path "$BREW_PREFIX/opt/openssl@3/bin"
  prepend_path "$BREW_PREFIX/opt/curl/bin"
  prepend_path "$BREW_PREFIX/opt/make/libexec/gnubin"
  prepend_path "$BREW_PREFIX/opt/gnu-tar/libexec/gnubin"
  prepend_path "$BREW_PREFIX/opt/gnu-sed/libexec/gnubin"
  prepend_path "$BREW_PREFIX/opt/gawk/libexec/gnubin"
  prepend_path "$BREW_PREFIX/opt/findutils/libexec/gnubin"
  prepend_path "$BREW_PREFIX/opt/coreutils/libexec/gnubin"
  prepend_path "$BREW_PREFIX/opt/grep/libexec/gnubin"
  prepend_path "$BREW_PREFIX/opt/git/bin"
  prepend_path "$BREW_PREFIX/opt/rust/bin"
  prepend_path "$BREW_PREFIX/opt/ruby@3.4/bin"
  prepend_path "$BREW_PREFIX/sbin"
  prepend_path "$BREW_PREFIX/bin"
  prepend_path "$HOME/go/bin"
  prepend_path "$BIN_DIR"

  PYTHON_BIN="$BREW_PREFIX/opt/python@3.12/bin/python3.12"

  export PATH
  export PIPX_HOME
  export PIPX_BIN_DIR="$BIN_DIR"
  export PIPX_MAN_DIR="$HOME/.local/share/man"
  export KALI_PYTHON="$PYTHON_BIN"
  export WORDLISTS="$WORDLISTS_DIR"
  export ROCKYOU="$ROCKYOU_FILE"
  export SECLISTS="$SECLISTS_DIR"
}

replace_plain_john() {
  if ! brew list --formula john >/dev/null 2>&1; then
    return
  fi

  warn "The non-jumbo John formula conflicts with john-jumbo."
  confirm "Replace the plain John formula with john-jumbo?" || die "john-jumbo is required."
  brew uninstall john
}

install_formulae() {
  local missing=()
  local formula

  section "Homebrew command-line tools"
  replace_plain_john

  for formula in "${FORMULAE[@]}"; do
    if ! brew list --formula "$formula" >/dev/null 2>&1; then
      missing[${#missing[@]}]="$formula"
    fi
  done

  if [ "${#missing[@]}" -eq 0 ]; then
    ok "All required Homebrew formulae are already installed."
    return
  fi

  log "Installing ${#missing[@]} missing Homebrew formulae."
  brew install "${missing[@]}"
}

# Chisel tunnel is distinct from the LLDB package also named chisel.
install_optional_formulae() {
  section "Optional Homebrew tools"
  if brew list --formula chisel-tunnel >/dev/null 2>&1; then
    ok "chisel-tunnel is already installed."
  elif brew list --formula chisel >/dev/null 2>&1 || brew list --formula foundry >/dev/null 2>&1; then
    warn "chisel-tunnel conflicts with an existing formula; no packages were removed."
  elif ! brew install chisel-tunnel; then
    warn "Optional chisel-tunnel installation failed."
  fi
}

cask_app_path() {
  case "$1" in
    android-platform-tools) printf '%s\n' "" ;;
    xquartz) printf '%s\n' "/Applications/Utilities/XQuartz.app" ;;
    wireshark-app) printf '%s\n' "/Applications/Wireshark.app" ;;
    burp-suite) printf '%s\n' "/Applications/Burp Suite.app" ;;
    *) printf '%s\n' "" ;;
  esac
}

install_casks() {
  local cask
  local app_path

  if [ "$SKIP_CASKS" -eq 1 ]; then
    warn "Graphical applications were skipped."
    return
  fi

  section "Homebrew graphical applications"
  for cask in "${CASKS[@]}"; do
    if brew list --cask "$cask" >/dev/null 2>&1; then
      ok "$cask is already installed."
      continue
    fi

    app_path=$(cask_app_path "$cask")
    if [ -n "$app_path" ] && [ -e "$app_path" ]; then
      warn "$cask was not installed because $app_path already exists."
      continue
    fi

    if ! brew install --cask "$cask"; then
      warn "$cask could not be installed. Continue manually if it is required."
    fi
  done
}

write_zap_command() {
  local zap_script="$ZAP_APP_PATH/Contents/Java/zap.sh"
  local wrapper

  [ -x "$zap_script" ] || die "The OWASP ZAP command was not found at $zap_script"
  wrapper=$(mktemp "${TMPDIR:-/tmp}/kali2mac-zap.XXXXXX")
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$zap_script" > "$wrapper"
  chmod 0755 "$wrapper"
  mv "$wrapper" "$BIN_DIR/zap"
}

install_zap_release() (
  local api_url="https://api.github.com/repos/zaproxy/zaproxy/releases/latest"
  local release_json
  local version
  local architecture_suffix
  local asset_name
  local download_url
  local expected_sha256
  local actual_sha256
  local temporary_root
  local disk_image
  local mount_point
  local mounted=0

  release_json=$(curl -fsSL --retry 3 "$api_url")
  version=$(jq -er '.tag_name | ltrimstr("v")' <<< "$release_json")

  case "$(uname -m)" in
    arm64) architecture_suffix="_aarch64" ;;
    x86_64) architecture_suffix="" ;;
    *) die "Unsupported architecture for OWASP ZAP: $(uname -m)" ;;
  esac

  asset_name="ZAP_${version}${architecture_suffix}.dmg"
  download_url=$(jq -er --arg name "$asset_name" \
    '.assets[] | select(.name == $name) | .browser_download_url' \
    <<< "$release_json")
  expected_sha256=$(jq -er --arg name "$asset_name" \
    '.assets[] | select(.name == $name) | .digest
     | select(startswith("sha256:")) | sub("^sha256:"; "")' \
    <<< "$release_json")

  temporary_root=$(mktemp -d "${TMPDIR:-/tmp}/kali2mac-zap.XXXXXX")
  disk_image="$temporary_root/$asset_name"
  mount_point="$temporary_root/mount"
  mkdir -p "$mount_point"

  cleanup_zap_install() {
    if [ "$mounted" -eq 1 ]; then
      hdiutil detach "$mount_point" >/dev/null 2>&1 || true
    fi
    rm -rf "$temporary_root"
  }
  trap cleanup_zap_install EXIT

  curl -fL --retry 3 "$download_url" -o "$disk_image"
  actual_sha256=$(shasum -a 256 "$disk_image" | awk '{print $1}')
  [ "$actual_sha256" = "$expected_sha256" ] \
    || die "OWASP ZAP checksum verification failed."

  hdiutil attach -nobrowse -readonly -mountpoint "$mount_point" \
    "$disk_image" >/dev/null
  mounted=1
  [ -d "$mount_point/ZAP.app" ] || die "ZAP.app was not found in $asset_name"

  case "$ZAP_APP_PATH" in
    "$HOME/Applications/ZAP.app") ;;
    *) die "Refusing to replace an unexpected OWASP ZAP path: $ZAP_APP_PATH" ;;
  esac

  mkdir -p "$HOME/Applications" "$INSTALL_DIR/config"
  # Stage before replacing the existing application; restore on rename failure.
  local staged backup
  staged=$(mktemp -d "$HOME/Applications/.kali2mac-zap.XXXXXX")
  backup="$staged/previous.app"
  if ! /usr/bin/ditto "$mount_point/ZAP.app" "$staged/new.app"; then
    rm -rf "$staged"
    die "Unable to stage OWASP ZAP; existing installation was not changed."
  fi
  if [ -e "$ZAP_APP_PATH" ]; then
    if ! mv "$ZAP_APP_PATH" "$backup"; then
      rm -rf "$staged"
      die "Unable to move the existing OWASP ZAP application."
    fi
  fi
  if ! mv "$staged/new.app" "$ZAP_APP_PATH"; then
    if [ -e "$backup" ]; then
      mv "$backup" "$ZAP_APP_PATH" || die "Restore the application manually from $backup."
    fi
    rm -rf "$staged"
    die "Unable to replace OWASP ZAP."
  fi
  rm -rf "$staged"
  printf '%s\n' "$version" > "$INSTALL_DIR/config/zap.version"
  write_zap_command
  ok "OWASP ZAP $version installed at $ZAP_APP_PATH"
)

install_zap() {
  if [ "$SKIP_CASKS" -eq 1 ]; then
    warn "OWASP ZAP installation was skipped."
    return
  fi

  section "OWASP ZAP"
  if [ -d "$ZAP_APP_PATH" ] && [ "$FORCE" -eq 0 ]; then
    write_zap_command
    ok "OWASP ZAP is already installed at $ZAP_APP_PATH"
    return
  fi

  install_zap_release
}

create_directories() {
  section "Directory layout"
  mkdir -p \
    "$BIN_DIR" \
    "$INSTALL_DIR/bin" \
    "$INSTALL_DIR/src" \
    "$INSTALL_DIR/config" \
    "$INSTALL_DIR/vpn" \
    "$INSTALL_DIR/wordlists/custom" \
    "$INSTALL_DIR/workspaces" \
    "$INSTALL_DIR/evidence" \
    "$INSTALL_DIR/tools/windows" \
    "$INSTALL_DIR/tools/powershell" \
    "$INSTALL_DIR/tools/pivoting" \
    "$CONFIG_DIR" \
    "$PIPX_HOME" \
    "$HOME/.local/share/man"

  ok "Installation root: $INSTALL_DIR"
  ok "Executable directory: $BIN_DIR"
}

pipx_package_installed() {
  pipx list --json 2>/dev/null | jq -e --arg package "$1" '.venvs[$package] != null' >/dev/null 2>&1
}

pipx_install_package() {
  local package=$1
  local specification=$2

  if pipx_package_installed "$package" && [ "$FORCE" -eq 0 ]; then
    ok "pipx package already installed: $package"
    return
  fi

  if pipx_package_installed "$package"; then
    pipx uninstall "$package"
  fi

  pipx install --python "$PYTHON_BIN" "$specification"
}

install_python_tools() {
  local krb5_prefix

  section "Isolated Python tools"
  [ -x "$PYTHON_BIN" ] || die "Python 3.12 was not found at $PYTHON_BIN"
  command -v pipx >/dev/null 2>&1 || die "pipx is not available after Homebrew installation."

  # A space-free PIPX_HOME prevents invalid macOS shebangs under
  # ~/Library/Application Support/pipx.
  pipx_install_package impacket impacket
  pipx_install_package netexec "git+https://github.com/Pennyw0rth/NetExec"
  pipx_install_package certipy-ad certipy-ad
  pipx_install_package bloodhound bloodhound
  pipx_install_package bloodhound-ce bloodhound-ce
  pipx_install_package ldapdomaindump ldapdomaindump

  krb5_prefix=$(brew --prefix krb5)
  if ! pipx_package_installed bloodyad || [ "$FORCE" -eq 1 ]; then
    if pipx_package_installed bloodyad; then
      pipx uninstall bloodyad
    fi
    LDFLAGS="-L$krb5_prefix/lib" \
    CPPFLAGS="-I$krb5_prefix/include" \
    PKG_CONFIG_PATH="$krb5_prefix/lib/pkgconfig" \
      pipx install --python "$PYTHON_BIN" bloodyAD
  else
    ok "pipx package already installed: bloodyad"
  fi

  pipx_install_package pypykatz pypykatz
  pipx_install_package enum4linux-ng "git+https://github.com/cddmp/enum4linux-ng"
  pipx_install_package wafw00f wafw00f
  pipx_install_package uploadserver uploadserver
  pipx_install_package name-that-hash name-that-hash
}

# Wfuzz's published PyPI metadata is incompatible with recent pip releases.
# Use the upstream source and keep the legacy setuptools requirement isolated.
install_optional_wfuzz() {
  [ "$WITH_WFUZZ" -eq 1 ] || return 0
  section "Optional Wfuzz"
  if pipx_install_package wfuzz "git+https://github.com/xmendez/wfuzz.git" &&
     pipx inject --force wfuzz 'setuptools<81' &&
     "$BIN_DIR/wfuzz" --version >/dev/null 2>&1; then
    ok "Wfuzz startup check passed."
  else
    warn "Optional Wfuzz installation or startup check failed."
  fi
}

install_evil_winrm() {
  section "Evil-WinRM"
  prepend_path "$BREW_PREFIX/opt/ruby@3.4/bin"
  export PATH

  command -v ruby >/dev/null 2>&1 || die "Homebrew Ruby 3.4 is not available."
  GEM_BIN=$(ruby -e 'print Gem.bindir')
  prepend_path "$GEM_BIN"
  export PATH

  if gem list --installed --exact evil-winrm >/dev/null 2>&1 && [ "$FORCE" -eq 0 ]; then
    ok "evil-winrm is already installed."
  else
    gem install evil-winrm --no-document
  fi
}

ensure_repository() {
  local url=$1
  local destination=$2

  if [ -d "$destination/.git" ]; then
    ok "Repository already present: $destination"
    return
  fi

  if [ -e "$destination" ]; then
    die "$destination exists but is not a Git repository."
  fi

  git clone --depth 1 "$url" "$destination"
}

build_ligolo() {
  local repository="$INSTALL_DIR/src/ligolo-ng"
  local build_id

  section "Ligolo-ng"
  ensure_repository https://github.com/nicocha30/ligolo-ng "$repository"
  build_id=$(git -C "$repository" rev-parse HEAD)

  (
    cd "$repository"
    go mod download
    CGO_ENABLED=0 go build -trimpath \
      -ldflags "-s -w -X main.build=$build_id -buildid=$build_id" \
      -o "$BIN_DIR/ligolo-proxy" ./cmd/proxy
    CGO_ENABLED=0 go build -trimpath \
      -ldflags "-s -w -X main.build=$build_id -buildid=$build_id" \
      -o "$BIN_DIR/ligolo-agent" ./cmd/agent
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath \
      -ldflags "-s -w -X main.build=$build_id -buildid=$build_id" \
      -o "$INSTALL_DIR/bin/ligolo-agent-linux-amd64" ./cmd/agent
    CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build -trimpath \
      -ldflags "-s -w -X main.build=$build_id -buildid=$build_id" \
      -o "$INSTALL_DIR/bin/ligolo-agent-windows-amd64.exe" ./cmd/agent
  )
}

build_kerbrute() {
  local repository="$INSTALL_DIR/src/kerbrute"
  local package="github.com/ropnop/kerbrute"
  local commit
  local build_date
  local go_version
  local ldflags

  section "Kerbrute"
  ensure_repository https://github.com/ropnop/kerbrute "$repository"

  commit=$(git -C "$repository" rev-parse --short HEAD)
  build_date=$(date '+%m/%d/%y')
  go_version=$(go version | awk '{print $3}')
  ldflags="-s -w -X $package/util.GitCommit=$commit -X $package/util.BuildDate=$build_date -X $package/util.GoVersion=$go_version -X $package/util.Version=dev"

  (
    cd "$repository"
    go mod download
    CGO_ENABLED=0 go build -trimpath -ldflags "$ldflags" \
      -o "$BIN_DIR/kerbrute" .
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags "$ldflags" \
      -o "$INSTALL_DIR/bin/kerbrute-linux-amd64" .
    CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build -trimpath -ldflags "$ldflags" \
      -o "$INSTALL_DIR/bin/kerbrute-windows-amd64.exe" .
  )
}

latest_kali_package() {
  local index_url=$1
  local pattern=$2

  curl -fsSL "$index_url" \
    | grep -Eo 'href="[^"]+\.deb"' \
    | sed 's/^href="//; s/"$//' \
    | grep -E "$pattern" \
    | sort -V \
    | tail -n 1
}

extract_debian_package() {
  local package_url=$1
  local destination=$2
  local package_file="$destination/package.deb"
  local data_archive

  mkdir -p "$destination"
  curl -fL "$package_url" -o "$package_file"
  (
    cd "$destination"
    ar -x "$package_file"
  )
  data_archive=$(find "$destination" -maxdepth 1 -name 'data.tar.*' -print -quit)
  [ -n "$data_archive" ] || die "No data archive was found in $package_file"
  tar -xf "$data_archive" -C "$destination"
}

safe_wordlist_link() {
  local target=$1
  local link_path=$2

  if [ -L "$link_path" ]; then
    ln -sfn "$target" "$link_path"
  elif [ -e "$link_path" ]; then
    warn "Not replacing existing non-symlink path: $link_path"
  else
    ln -s "$target" "$link_path"
  fi
}

write_wordlist_versions() {
  local rockyou_package=$1
  local seclists_package=$2
  local version_file="$INSTALL_DIR/config/wordlists.versions"
  local temporary

  temporary=$(mktemp "${TMPDIR:-/tmp}/kali2mac-wordlists.XXXXXX")
  {
    printf 'ROCKYOU_PACKAGE=%q\n' "$rockyou_package"
    printf 'SECLISTS_PACKAGE=%q\n' "$seclists_package"
  } > "$temporary"
  mv "$temporary" "$version_file"
}

install_wordlists() {
  local rockyou_index="https://http.kali.org/kali/pool/main/w/wordlists/"
  local seclists_index="https://http.kali.org/kali/pool/main/s/seclists/"
  local version_file="$INSTALL_DIR/config/wordlists.versions"
  local rockyou_package
  local seclists_package
  local installed_rockyou_package="unknown"
  local installed_seclists_package="unknown"
  local ROCKYOU_PACKAGE=""
  local SECLISTS_PACKAGE=""
  local temporary_root
  local rockyou_source
  local seclists_source

  if [ "$SKIP_WORDLISTS" -eq 1 ]; then
    warn "Wordlist installation was skipped."
    return
  fi

  section "Kali wordlists"
  mkdir -p "$WORDLISTS_DIR" "$WORDLISTS_DIR/custom"

  if [ -f "$version_file" ]; then
    # shellcheck disable=SC1090
    source "$version_file"
    installed_rockyou_package=${ROCKYOU_PACKAGE:-unknown}
    installed_seclists_package=${SECLISTS_PACKAGE:-unknown}
  fi

  rockyou_package=$(latest_kali_package "$rockyou_index" '^wordlists_[^/]+_all\.deb$')
  seclists_package=$(latest_kali_package "$seclists_index" '^seclists_[^/]+_all\.deb$')
  [ -n "$rockyou_package" ] || die "Could not determine the latest Kali wordlists package."
  [ -n "$seclists_package" ] || die "Could not determine the latest Kali SecLists package."

  temporary_root=$(mktemp -d "${TMPDIR:-/tmp}/kali2mac-wordlists.XXXXXX")

  if [ ! -f "$ROCKYOU_FILE" ] || [ "$FORCE" -eq 1 ]; then
    extract_debian_package "$rockyou_index$rockyou_package" "$temporary_root/rockyou"
    rockyou_source="$temporary_root/rockyou/usr/share/wordlists/rockyou.txt.gz"
    [ -f "$rockyou_source" ] || die "rockyou.txt.gz was not found in the Kali package."
    cp "$rockyou_source" "$WORDLISTS_DIR/rockyou.txt.gz"
    gzip -dc "$WORDLISTS_DIR/rockyou.txt.gz" > "$ROCKYOU_FILE"
    installed_rockyou_package=$rockyou_package
  else
    ok "RockYou already exists."
  fi

  if [ ! -d "$SECLISTS_DIR" ] || [ "$FORCE" -eq 1 ]; then
    extract_debian_package "$seclists_index$seclists_package" "$temporary_root/seclists"
    seclists_source="$temporary_root/seclists/usr/share/seclists"
    [ -d "$seclists_source" ] || die "SecLists was not found in the Kali package."
    mkdir -p "$SECLISTS_DIR"
    rsync -a "$seclists_source/" "$SECLISTS_DIR/"
    installed_seclists_package=$seclists_package
  else
    ok "SecLists already exists."
  fi

  safe_wordlist_link "$SECLISTS_DIR/Usernames" "$WORDLISTS_DIR/users"
  safe_wordlist_link "$SECLISTS_DIR/Passwords" "$WORDLISTS_DIR/passwords"
  safe_wordlist_link "$SECLISTS_DIR/Discovery/Web-Content" "$WORDLISTS_DIR/web"
  safe_wordlist_link "$SECLISTS_DIR/Discovery/DNS" "$WORDLISTS_DIR/dns"

  write_wordlist_versions "$installed_rockyou_package" "$installed_seclists_package"
  rm -rf "$temporary_root"
}

create_compatibility_commands() {
  local john_run
  local pfx_wrapper

  section "Kali-compatible command names"
  john_run="$(brew --prefix john-jumbo)/share/john"

  [ -e "$john_run/zip2john" ] || die "zip2john was not found under john-jumbo."
  [ -f "$john_run/pfx2john.py" ] || die "pfx2john.py was not found under john-jumbo."

  ln -sfn "$john_run/zip2john" "$BIN_DIR/zip2john"

  pfx_wrapper=$(mktemp "${TMPDIR:-/tmp}/pfx2john.XXXXXX")
  printf '#!/bin/sh\nexec "%s" "%s" "$@"\n' \
    "$PYTHON_BIN" "$john_run/pfx2john.py" > "$pfx_wrapper"
  chmod 0755 "$pfx_wrapper"
  mv "$pfx_wrapper" "$BIN_DIR/pfx2john"

  [ -e "$BIN_DIR/GetNPUsers.py" ] || die "GetNPUsers.py was not exposed by pipx."
  [ -e "$BIN_DIR/GetUserSPNs.py" ] || die "GetUserSPNs.py was not exposed by pipx."
  [ -e "$BIN_DIR/secretsdump.py" ] || die "secretsdump.py was not exposed by pipx."

  ln -sfn "$BIN_DIR/GetNPUsers.py" "$BIN_DIR/impacket-GetNPUsers"
  ln -sfn "$BIN_DIR/GetUserSPNs.py" "$BIN_DIR/impacket-GetUserSPNs"
  ln -sfn "$BIN_DIR/secretsdump.py" "$BIN_DIR/impacket-secretsdump"
  if [ -e "$BIN_DIR/ntlmrelayx.py" ]; then
    ln -sfn "$BIN_DIR/ntlmrelayx.py" "$BIN_DIR/impacket-ntlmrelayx"
  fi
}

write_config() {
  local config_file="$CONFIG_DIR/config.env"
  local temporary

  section "Configuration"
  mkdir -p "$CONFIG_DIR"
  temporary=$(mktemp "${TMPDIR:-/tmp}/kali2mac-config.XXXXXX")
  {
    printf '# Generated by Kali2Mac %s\n' "$TOOLKIT_VERSION"
    printf 'INSTALL_DIR=%q\n' "$INSTALL_DIR"
    printf 'BIN_DIR=%q\n' "$BIN_DIR"
    printf 'CONFIG_DIR=%q\n' "$CONFIG_DIR"
    printf 'PIPX_HOME=%q\n' "$PIPX_HOME"
    printf 'BREW_PREFIX=%q\n' "$BREW_PREFIX"
    printf 'PYTHON_BIN=%q\n' "$PYTHON_BIN"
    printf 'GEM_BIN=%q\n' "$GEM_BIN"
    printf 'WORDLISTS_DIR=%q\n' "$WORDLISTS_DIR"
    printf 'SECLISTS_DIR=%q\n' "$SECLISTS_DIR"
    printf 'ROCKYOU_FILE=%q\n' "$ROCKYOU_FILE"
    printf 'ZAP_APP_PATH=%q\n' "$ZAP_APP_PATH"
  } > "$temporary"
  mv "$temporary" "$config_file"
  chmod 0600 "$config_file"
  ok "Configuration written to $config_file"
}

write_shell_profile() {
  local profile="$HOME/.zprofile"
  local temporary
  local marker_start='# >>> Kali2Mac MACOS TOOLKIT >>>'
  local marker_end='# <<< Kali2Mac MACOS TOOLKIT <<<'

  temporary=$(mktemp "${TMPDIR:-/tmp}/kali2mac-zprofile.XXXXXX")
  touch "$profile"

  awk -v start="$marker_start" -v end="$marker_end" '
    $0 == start { skip = 1; next }
    $0 == end { skip = 0; next }
    !skip { print }
  ' "$profile" > "$temporary"

  {
    printf '\n%s\n' "$marker_start"
    printf 'export KALI_INSTALL_DIR=%q\n' "$INSTALL_DIR"
    printf 'export KALI_BIN_DIR=%q\n' "$BIN_DIR"
    printf 'export KALI_BREW_PREFIX=%q\n' "$BREW_PREFIX"
    printf 'export KALI_PYTHON=%q\n' "$PYTHON_BIN"
    printf 'export KALI_GEM_BIN=%q\n' "$GEM_BIN"
    printf 'export PIPX_HOME=%q\n' "$PIPX_HOME"
    printf 'export PIPX_BIN_DIR=%q\n' "$BIN_DIR"
    printf 'export PIPX_MAN_DIR=%q\n' "$HOME/.local/share/man"
    printf 'export WORDLISTS=%q\n' "$WORDLISTS_DIR"
    printf 'export ROCKYOU=%q\n' "$ROCKYOU_FILE"
    printf 'export SECLISTS=%q\n' "$SECLISTS_DIR"
    printf 'export ZAP_APP=%q\n' "$ZAP_APP_PATH"
    printf '%s\n' 'export PATH="$KALI_BIN_DIR:$KALI_GEM_BIN:$KALI_BREW_PREFIX/opt/ruby@3.4/bin:$KALI_BREW_PREFIX/opt/rust/bin:$KALI_BREW_PREFIX/opt/git/bin:$KALI_BREW_PREFIX/opt/curl/bin:$KALI_BREW_PREFIX/opt/grep/libexec/gnubin:$KALI_BREW_PREFIX/opt/coreutils/libexec/gnubin:$KALI_BREW_PREFIX/opt/findutils/libexec/gnubin:$KALI_BREW_PREFIX/opt/gawk/libexec/gnubin:$KALI_BREW_PREFIX/opt/gnu-sed/libexec/gnubin:$KALI_BREW_PREFIX/opt/gnu-tar/libexec/gnubin:$KALI_BREW_PREFIX/opt/make/libexec/gnubin:$KALI_BREW_PREFIX/opt/openldap/bin:$KALI_BREW_PREFIX/opt/krb5/bin:$KALI_BREW_PREFIX/opt/openssl@3/bin:$KALI_BREW_PREFIX/opt/sqlite/bin:$KALI_BREW_PREFIX/opt/bind/bin:$KALI_BREW_PREFIX/opt/bind/sbin:$KALI_BREW_PREFIX/opt/whois/bin:$KALI_BREW_PREFIX/bin:$KALI_BREW_PREFIX/sbin:$HOME/go/bin:$PATH"'
    printf '%s\n' "$marker_end"
  } >> "$temporary"

  mv "$temporary" "$profile"
  ok "Shell environment updated in $profile"
}

verify_command() {
  local command_name=$1
  if command -v "$command_name" >/dev/null 2>&1; then
    printf '[OK]      %-28s %s\n' "$command_name" "$(command -v "$command_name")"
    return 0
  fi

  printf '[MISSING] %s\n' "$command_name"
  return 1
}

final_verification() {
  local command_name
  local failures=0
  local commands=(
    grep egrep ggrep git curl jq
    nmap masscan rustscan ffuf gobuster feroxbuster sqlmap nuclei httpx
    hashcat john zip2john pfx2john
    openvpn ntpdate smbclient rpcclient ldapsearch ldapmodify kinit tor
    bettercap ettercap
    nxc certipy impacket-GetNPUsers impacket-GetUserSPNs impacket-secretsdump impacket-ntlmrelayx
    bloodhound-ce-python bloodhound-python ldapdomaindump bloodyAD pypykatz
    enum4linux-ng wafw00f evil-winrm kerbrute ligolo-proxy ligolo-agent
  )

  if [ "$SKIP_CASKS" -eq 0 ]; then
    commands[${#commands[@]}]=zap
  fi

  section "Final verification"
  hash -r

  for command_name in "${commands[@]}"; do
    if ! verify_command "$command_name"; then
      failures=$((failures + 1))
    fi
  done

  for command_name in \
    impacket-GetNPUsers \
    impacket-GetUserSPNs \
    impacket-secretsdump \
    impacket-ntlmrelayx
  do
    if ! "$BIN_DIR/$command_name" -h >/dev/null 2>&1; then
      warn "$command_name exists but its execution smoke test failed."
      failures=$((failures + 1))
    else
      ok "$command_name execution smoke test passed."
    fi
  done

  [ -x "$INSTALL_DIR/bin/ligolo-agent-linux-amd64" ] || failures=$((failures + 1))
  [ -f "$INSTALL_DIR/bin/ligolo-agent-windows-amd64.exe" ] || failures=$((failures + 1))
  [ -x "$INSTALL_DIR/bin/kerbrute-linux-amd64" ] || failures=$((failures + 1))
  [ -f "$INSTALL_DIR/bin/kerbrute-windows-amd64.exe" ] || failures=$((failures + 1))

  if [ "$SKIP_WORDLISTS" -eq 0 ]; then
    [ -f "$ROCKYOU_FILE" ] || failures=$((failures + 1))
    [ -d "$SECLISTS_DIR/Usernames" ] || failures=$((failures + 1))
    [ -d "$SECLISTS_DIR/Passwords" ] || failures=$((failures + 1))
  fi

  # Check the crypto dependency in Impacket's own isolated Python environment.
  if ! "$PIPX_HOME/venvs/impacket/bin/python" -c 'from Cryptodome.Hash import MD4; assert MD4.new(b"abc").hexdigest() == "a448017aaf21d8525fc10ae87aa6729d"' >/dev/null 2>&1; then
    warn "Impacket MD4 dependency check failed; repair the isolated pipx environment."
    failures=$((failures + 1))
  else
    ok "Impacket MD4 dependency check passed."
  fi

  if [ "$failures" -gt 0 ]; then
    warn "Verification completed with $failures failure(s)."
    return 1
  fi

  ok "All managed command-line tools passed verification."
}

main() {
  parse_arguments "$@"

  printf '%s %s\n\n' "$TOOLKIT_NAME" "$TOOLKIT_VERSION"
  print_requirements

  if [ "$CHECK_ONLY" -eq 1 ]; then
    if check_prerequisites; then
      exit 0
    else
      exit 1
    fi
  fi

  [ "$(uname -s)" = Darwin ] || die "This installer only supports macOS."
  [ "$(id -u)" -ne 0 ] || die "Run as a normal user, not with sudo."
  case "$PIPX_HOME" in *[[:space:]]*) die "PIPX_HOME must not contain whitespace." ;; esac
  ensure_command_line_tools
  check_prerequisites || die "Resolve the failed prerequisite checks and retry."
  confirm "Continue with the full toolkit installation?" || die "Installation cancelled."

  ensure_homebrew
  create_directories
  install_formulae
  install_optional_formulae
  configure_runtime_environment
  git lfs install
  install_casks
  install_zap
  install_python_tools
  install_optional_wfuzz
  install_evil_winrm
  build_ligolo
  build_kerbrute
  install_wordlists
  create_compatibility_commands
  write_config
  write_shell_profile
  final_verification

  printf '\nInstallation completed. Start a new login shell with:\n'
  printf '  exec zsh -l\n'
}

main "$@"
