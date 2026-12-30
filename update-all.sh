#!/usr/bin/env bash
# Kali2Mac 1.2.0 - native macOS toolkit management.
# No target data or credentials are required.

set -Eeuo pipefail
IFS=$'\n\t'

TOOLKIT_NAME="Kali2Mac updater"
TOOLKIT_VERSION="1.2.0"

DEFAULT_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/kali2mac"
CONFIG_FILE="$DEFAULT_CONFIG_DIR/config.env"
FULL_HOMEBREW=0
SKIP_CASKS=0
SKIP_WORDLISTS=0
ASSUME_YES=0

INSTALL_DIR=""
BIN_DIR=""
CONFIG_DIR=""
PIPX_HOME=""
BREW_PREFIX=""
PYTHON_BIN=""
GEM_BIN=""
WORDLISTS_DIR=""
SECLISTS_DIR=""
ROCKYOU_FILE=""
ZAP_APP_PATH=""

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
  aircrack-ng bettercap ettercap hcxtools chisel-tunnel
)

CASKS=(
  android-platform-tools
  xquartz
  wireshark-app
  burp-suite
)

usage() {
  cat <<'EOF'
Kali2Mac updater

Usage:
  ./update-all.sh [options]

Options:
  --config PATH        Use a non-default toolkit configuration file
  --full-homebrew      Upgrade every Homebrew formula and cask on the Mac
  --skip-casks         Do not upgrade graphical applications or OWASP ZAP
  --skip-wordlists     Do not check Kali wordlist packages for updates
  --yes                Skip the initial confirmation
  -h, --help           Show this help

By default, only Homebrew components managed by this toolkit are upgraded.
Git repositories with local changes are reported and are not pulled.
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
  printf '[ERROR] Update stopped at line %s (exit code %s).\n' "$1" "$exit_code" >&2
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

parse_arguments() {
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --config)
        [ "$#" -ge 2 ] || die "--config requires a path."
        CONFIG_FILE=$(expand_path "$2")
        shift 2
        ;;
      --full-homebrew)
        FULL_HOMEBREW=1
        shift
        ;;
      --skip-casks)
        SKIP_CASKS=1
        shift
        ;;
      --skip-wordlists)
        SKIP_WORDLISTS=1
        shift
        ;;
      --yes)
        ASSUME_YES=1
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

load_configuration() {
  [ -f "$CONFIG_FILE" ] \
    || die "Configuration file not found. Run install.sh once before using the updater."

  # shellcheck disable=SC1090
  source "$CONFIG_FILE"
  ok "Loaded configuration: $CONFIG_FILE"

  : "${INSTALL_DIR:?INSTALL_DIR is missing from the configuration}"
  : "${BIN_DIR:?BIN_DIR is missing from the configuration}"
  : "${PIPX_HOME:?PIPX_HOME is missing from the configuration}"

  CONFIG_DIR="${CONFIG_DIR:-$DEFAULT_CONFIG_DIR}"
  BREW_PREFIX=${BREW_PREFIX:-$(brew --prefix)}
  PYTHON_BIN=${PYTHON_BIN:-$BREW_PREFIX/opt/python@3.12/bin/python3.12}
  GEM_BIN=${GEM_BIN:-$BREW_PREFIX/lib/ruby/gems/3.4.0/bin}
  WORDLISTS_DIR=${WORDLISTS_DIR:-$INSTALL_DIR/wordlists}
  SECLISTS_DIR=${SECLISTS_DIR:-$WORDLISTS_DIR/SecLists}
  ROCKYOU_FILE=${ROCKYOU_FILE:-$WORDLISTS_DIR/rockyou.txt}
  ZAP_APP_PATH=${ZAP_APP_PATH:-$HOME/Applications/ZAP.app}

  case "$PIPX_HOME" in
    *[[:space:]]*)
      die "PIPX_HOME contains whitespace. Run install.sh to migrate the tools to a safe path."
      ;;
  esac
}

prepend_path() {
  if [ -d "$1" ]; then
    PATH="$1:$PATH"
  fi
}

configure_runtime_environment() {
  eval "$(brew shellenv)"
  BREW_PREFIX=$(brew --prefix)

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
  prepend_path "$GEM_BIN"
  prepend_path "$BIN_DIR"

  export PATH
  export PIPX_HOME
  export PIPX_BIN_DIR="$BIN_DIR"
  export PIPX_MAN_DIR="$HOME/.local/share/man"
  export KALI_PYTHON="$PYTHON_BIN"
  export WORDLISTS="$WORDLISTS_DIR"
  export ROCKYOU="$ROCKYOU_FILE"
  export SECLISTS="$SECLISTS_DIR"
}

start_log() {
  local log_directory="$INSTALL_DIR/evidence"
  local log_file

  mkdir -p "$log_directory"
  log_file="$log_directory/kali2mac-update-$(date '+%Y%m%d-%H%M%S').log"
  exec > >(tee -a "$log_file") 2>&1
  log "Update log: $log_file"
}

check_environment() {
  local brew_path=""

  [ "$(uname -s)" = "Darwin" ] || die "This updater only supports macOS."
  [ "$(id -u)" -ne 0 ] || die "Run as a normal user, not with sudo."

  if command -v brew >/dev/null 2>&1; then
    brew_path=$(command -v brew)
  elif [ -x /opt/homebrew/bin/brew ]; then
    brew_path=/opt/homebrew/bin/brew
  elif [ -x /usr/local/bin/brew ]; then
    brew_path=/usr/local/bin/brew
  else
    die "Homebrew is missing. Run install.sh first."
  fi

  eval "$("$brew_path" shellenv)"
  command -v git >/dev/null 2>&1 || die "Git is missing. Run install.sh first."
  command -v curl >/dev/null 2>&1 || die "curl is missing. Run install.sh first."
}

upgrade_homebrew() {
  local installed_formulae=()
  local installed_casks=()
  local item

  section "Homebrew"
  brew update

  if [ "$FULL_HOMEBREW" -eq 1 ]; then
    log "Upgrading every installed Homebrew formula."
    brew upgrade
  else
    for item in "${FORMULAE[@]}"; do
      if brew list --formula "$item" >/dev/null 2>&1; then
        installed_formulae[${#installed_formulae[@]}]="$item"
      fi
    done

    if [ "${#installed_formulae[@]}" -gt 0 ]; then
      log "Upgrading toolkit formulae and their required dependencies."
      brew upgrade "${installed_formulae[@]}"
    fi
  fi

  if [ "$SKIP_CASKS" -eq 1 ]; then
    warn "Cask upgrades were skipped."
    return
  fi

  if [ "$FULL_HOMEBREW" -eq 1 ]; then
    if ! brew upgrade --cask --greedy; then
      warn "One or more casks could not be upgraded."
    fi
    return
  fi

  for item in "${CASKS[@]}"; do
    if brew list --cask "$item" >/dev/null 2>&1; then
      installed_casks[${#installed_casks[@]}]="$item"
    fi
  done

  if [ "${#installed_casks[@]}" -gt 0 ]; then
    if ! brew upgrade --cask --greedy "${installed_casks[@]}"; then
      warn "One or more toolkit casks could not be upgraded."
    fi
  fi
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

update_zap() (
  local api_url="https://api.github.com/repos/zaproxy/zaproxy/releases/latest"
  local release_json
  local version
  local current_version=""
  local architecture_suffix
  local asset_name
  local download_url
  local expected_sha256
  local actual_sha256
  local temporary_root
  local disk_image
  local mount_point
  local mounted=0

  if [ "$SKIP_CASKS" -eq 1 ]; then
    warn "OWASP ZAP update was skipped."
    return
  fi

  section "OWASP ZAP"
  if [ ! -d "$ZAP_APP_PATH" ]; then
    warn "OWASP ZAP is not installed at $ZAP_APP_PATH. Run install.sh to add it."
    return
  fi

  release_json=$(curl -fsSL --retry 3 "$api_url")
  version=$(jq -er '.tag_name | ltrimstr("v")' <<< "$release_json")
  if [ -f "$INSTALL_DIR/config/zap.version" ]; then
    current_version=$(< "$INSTALL_DIR/config/zap.version")
  elif [ -f "$ZAP_APP_PATH/Contents/Info.plist" ]; then
    current_version=$(/usr/libexec/PlistBuddy \
      -c 'Print :CFBundleShortVersionString' \
      "$ZAP_APP_PATH/Contents/Info.plist" 2>/dev/null || true)
  fi

  if [ "$current_version" = "$version" ]; then
    write_zap_command
    ok "OWASP ZAP $version is current."
    return
  fi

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

  cleanup_zap_update() {
    if [ "$mounted" -eq 1 ]; then
      hdiutil detach "$mount_point" >/dev/null 2>&1 || true
    fi
    rm -rf "$temporary_root"
  }
  trap cleanup_zap_update EXIT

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
  ok "OWASP ZAP updated to $version."
)

pipx_package_installed() {
  pipx list --json 2>/dev/null | jq -e --arg package "$1" '.venvs[$package] != null' >/dev/null 2>&1
}

upgrade_python_tools() {
  local krb5_prefix

  section "pipx applications"
  command -v pipx >/dev/null 2>&1 || die "pipx is missing. Run install.sh first."

  krb5_prefix=$(brew --prefix krb5)
  export LDFLAGS="-L$krb5_prefix/lib"
  export CPPFLAGS="-I$krb5_prefix/include"
  export PKG_CONFIG_PATH="$krb5_prefix/lib/pkgconfig"

  if ! pipx upgrade-all; then
    warn "pipx upgrade-all reported at least one failure."
  fi

  # VCS installations need a reinstall to resolve the newest remote commit.
  if pipx_package_installed netexec; then
    pipx reinstall netexec
  fi
  if pipx_package_installed enum4linux-ng; then
    pipx reinstall enum4linux-ng
  fi
  if pipx_package_installed wfuzz; then
    if ! pipx inject --force wfuzz 'setuptools<81' || ! "$BIN_DIR/wfuzz" --version >/dev/null 2>&1; then
      warn "Optional Wfuzz startup check failed."
    fi
  fi
}

upgrade_evil_winrm() {
  section "Ruby gems"
  prepend_path "$BREW_PREFIX/opt/ruby@3.4/bin"
  export PATH

  if gem list --installed --exact evil-winrm >/dev/null 2>&1; then
    gem update evil-winrm --no-document
  else
    warn "evil-winrm is not installed under Homebrew Ruby 3.4."
  fi
}

repository_is_clean() {
  [ -z "$(git -C "$1" status --porcelain --untracked-files=normal)" ]
}

update_repository() {
  local repository=$1

  if [ ! -d "$repository/.git" ]; then
    warn "Repository is missing: $repository"
    return 1
  fi

  if ! repository_is_clean "$repository"; then
    warn "Local changes detected; pull skipped: $repository"
    return 2
  fi

  if ! git -C "$repository" fetch --prune --tags; then
    warn "Fetch failed; rebuild skipped: $repository"
    return 3
  fi

  if ! git -C "$repository" pull --ff-only; then
    warn "Fast-forward pull failed; rebuild skipped: $repository"
    return 3
  fi
}

build_ligolo() {
  local repository="$INSTALL_DIR/src/ligolo-ng"
  local build_id

  [ -d "$repository/.git" ] || return 0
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

  [ -d "$repository/.git" ] || return 0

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

update_source_repositories() {
  section "Git repositories and Go builds"

  if update_repository "$INSTALL_DIR/src/ligolo-ng"; then
    build_ligolo
  else
    warn "Ligolo-ng was not rebuilt."
  fi

  if update_repository "$INSTALL_DIR/src/kerbrute"; then
    build_kerbrute
  else
    warn "Kerbrute was not rebuilt."
  fi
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

  mkdir -p "$INSTALL_DIR/config"
  temporary=$(mktemp "${TMPDIR:-/tmp}/kali2mac-wordlists.XXXXXX")
  {
    printf 'ROCKYOU_PACKAGE=%q\n' "$rockyou_package"
    printf 'SECLISTS_PACKAGE=%q\n' "$seclists_package"
  } > "$temporary"
  mv "$temporary" "$version_file"
}

update_wordlists() {
  local rockyou_index="https://http.kali.org/kali/pool/main/w/wordlists/"
  local seclists_index="https://http.kali.org/kali/pool/main/s/seclists/"
  local version_file="$INSTALL_DIR/config/wordlists.versions"
  local current_rockyou=""
  local current_seclists=""
  local latest_rockyou
  local latest_seclists
  local temporary_root
  local rockyou_source
  local seclists_source

  if [ "$SKIP_WORDLISTS" -eq 1 ]; then
    warn "Wordlist updates were skipped."
    return
  fi

  section "Kali wordlists"
  if [ -f "$version_file" ]; then
    # shellcheck disable=SC1090
    source "$version_file"
    current_rockyou=${ROCKYOU_PACKAGE:-}
    current_seclists=${SECLISTS_PACKAGE:-}
  fi

  latest_rockyou=$(latest_kali_package "$rockyou_index" '^wordlists_[^/]+_all\.deb$')
  latest_seclists=$(latest_kali_package "$seclists_index" '^seclists_[^/]+_all\.deb$')
  [ -n "$latest_rockyou" ] || die "Could not determine the latest Kali wordlists package."
  [ -n "$latest_seclists" ] || die "Could not determine the latest Kali SecLists package."

  temporary_root=$(mktemp -d "${TMPDIR:-/tmp}/kali2mac-wordlists.XXXXXX")
  mkdir -p "$WORDLISTS_DIR" "$WORDLISTS_DIR/custom"

  if [ "$latest_rockyou" != "$current_rockyou" ] || [ ! -f "$ROCKYOU_FILE" ]; then
    log "Updating RockYou from $latest_rockyou"
    extract_debian_package "$rockyou_index$latest_rockyou" "$temporary_root/rockyou"
    rockyou_source="$temporary_root/rockyou/usr/share/wordlists/rockyou.txt.gz"
    [ -f "$rockyou_source" ] || die "rockyou.txt.gz was not found in the Kali package."
    cp "$rockyou_source" "$WORDLISTS_DIR/rockyou.txt.gz"
    gzip -dc "$WORDLISTS_DIR/rockyou.txt.gz" > "$ROCKYOU_FILE"
  else
    ok "RockYou is current."
  fi

  if [ "$latest_seclists" != "$current_seclists" ] || [ ! -d "$SECLISTS_DIR" ]; then
    log "Updating SecLists from $latest_seclists"
    extract_debian_package "$seclists_index$latest_seclists" "$temporary_root/seclists"
    seclists_source="$temporary_root/seclists/usr/share/seclists"
    [ -d "$seclists_source" ] || die "SecLists was not found in the Kali package."
    mkdir -p "$SECLISTS_DIR"
    rsync -a "$seclists_source/" "$SECLISTS_DIR/"
  else
    ok "SecLists is current."
  fi

  safe_wordlist_link "$SECLISTS_DIR/Usernames" "$WORDLISTS_DIR/users"
  safe_wordlist_link "$SECLISTS_DIR/Passwords" "$WORDLISTS_DIR/passwords"
  safe_wordlist_link "$SECLISTS_DIR/Discovery/Web-Content" "$WORDLISTS_DIR/web"
  safe_wordlist_link "$SECLISTS_DIR/Discovery/DNS" "$WORDLISTS_DIR/dns"

  write_wordlist_versions "$latest_rockyou" "$latest_seclists"
  rm -rf "$temporary_root"
}

refresh_compatibility_commands() {
  local john_run
  local wrapper

  section "Compatibility commands"
  john_run="$(brew --prefix john-jumbo)/share/john"
  [ -e "$john_run/zip2john" ] || die "zip2john is missing from john-jumbo."
  [ -f "$john_run/pfx2john.py" ] || die "pfx2john.py is missing from john-jumbo."

  ln -sfn "$john_run/zip2john" "$BIN_DIR/zip2john"
  wrapper=$(mktemp "${TMPDIR:-/tmp}/pfx2john.XXXXXX")
  printf '#!/bin/sh\nexec "%s" "%s" "$@"\n' \
    "$PYTHON_BIN" "$john_run/pfx2john.py" > "$wrapper"
  chmod 0755 "$wrapper"
  mv "$wrapper" "$BIN_DIR/pfx2john"

  if [ -e "$BIN_DIR/GetNPUsers.py" ]; then
    ln -sfn "$BIN_DIR/GetNPUsers.py" "$BIN_DIR/impacket-GetNPUsers"
  fi
  if [ -e "$BIN_DIR/GetUserSPNs.py" ]; then
    ln -sfn "$BIN_DIR/GetUserSPNs.py" "$BIN_DIR/impacket-GetUserSPNs"
  fi
  if [ -e "$BIN_DIR/secretsdump.py" ]; then
    ln -sfn "$BIN_DIR/secretsdump.py" "$BIN_DIR/impacket-secretsdump"
  fi
  if [ -e "$BIN_DIR/ntlmrelayx.py" ]; then
    ln -sfn "$BIN_DIR/ntlmrelayx.py" "$BIN_DIR/impacket-ntlmrelayx"
  fi
}

update_tool_data() {
  section "Tool data"
  git lfs install

  if command -v nuclei >/dev/null 2>&1; then
    nuclei -update-templates
  fi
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
  local failures=0
  local command_name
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

  if [ "$SKIP_CASKS" -eq 0 ] && [ -d "$ZAP_APP_PATH" ]; then
    commands[${#commands[@]}]=zap
  fi

  section "Verification"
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
    if command -v "$command_name" >/dev/null 2>&1 \
      && ! "$command_name" -h >/dev/null 2>&1; then
      warn "$command_name exists but its execution smoke test failed."
      failures=$((failures + 1))
    fi
  done

  # Check the crypto dependency in Impacket's own isolated Python environment.
  if ! "$PIPX_HOME/venvs/impacket/bin/python" -c 'from Cryptodome.Hash import MD4; assert MD4.new(b"abc").hexdigest() == "a448017aaf21d8525fc10ae87aa6729d"' >/dev/null 2>&1; then
    warn "Impacket MD4 dependency check failed; repair the isolated pipx environment."
    failures=$((failures + 1))
  else
    ok "Impacket MD4 dependency check passed."
  fi

  if [ "$failures" -gt 0 ]; then
    warn "Update verification completed with $failures failure(s)."
    return 1
  fi

  ok "All managed command-line tools passed verification."
}

main() {
  parse_arguments "$@"
  printf '%s %s\n' "$TOOLKIT_NAME" "$TOOLKIT_VERSION"

  check_environment
  load_configuration
  configure_runtime_environment
  mkdir -p "$INSTALL_DIR/tools/pivoting"
  start_log

  printf '[INFO] Installation root: %s\n' "$INSTALL_DIR"
  printf '[INFO] pipx home: %s\n' "$PIPX_HOME"
  confirm "Update all managed tools, dependencies, repositories and data?" || die "Update cancelled."

  upgrade_homebrew
  configure_runtime_environment
  update_zap
  upgrade_python_tools
  upgrade_evil_winrm
  update_source_repositories
  update_wordlists
  refresh_compatibility_commands
  update_tool_data
  final_verification

  printf '\nUpdate completed successfully.\n'
}

main "$@"
