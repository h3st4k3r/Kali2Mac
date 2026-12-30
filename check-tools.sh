#!/usr/bin/env bash
# Kali2Mac 1.2.0 - read-only inventory. No network requests or file writes.
set -euo pipefail

SHOW_PATHS=0
SKIP_CASKS=0
SKIP_WORDLISTS=0
MISSING=0
AVAILABLE=0
OPTIONAL_MISSING=0
CONFIG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/kali2mac/config.env"

usage() {
  cat <<'HELP'
Kali2Mac 1.2.0 inventory
Usage: ./check-tools.sh [options]
  --paths          Display local executable paths (hidden by default)
  --config PATH    Read the specified locally generated config.env
  --skip-casks     Do not report graphical applications
  --skip-wordlists Do not check dictionaries
  -h, --help       Show this help
Checks command availability and local files only. Does not execute tools,
contact external services, install packages or create reports.
Exit 0: required checks passed; 1: missing required items; 2: usage error.
HELP
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --paths) SHOW_PATHS=1; shift ;;
    --config) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; CONFIG_FILE=$2; shift 2 ;;
    --skip-casks) SKIP_CASKS=1; shift ;;
    --skip-wordlists) SKIP_WORDLISTS=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) printf '[ERROR] Unknown option: %s\n' "$1" >&2; exit 2 ;;
  esac
done

[ "$(uname -s)" = Darwin ] || { printf '[ERROR] macOS only.\n' >&2; exit 2; }

# Use only the toolkit's own configuration; do not read login profiles or credentials.
INSTALL_DIR=${KALI_INSTALL_DIR:-$HOME/Security}
BIN_DIR=${KALI_BIN_DIR:-$HOME/.local/bin}
BREW_PREFIX=${KALI_BREW_PREFIX:-}
GEM_BIN=${KALI_GEM_BIN:-}
WORDLISTS_DIR=""
SECLISTS_DIR=""
ROCKYOU_FILE=""
ZAP_APP_PATH="$HOME/Applications/ZAP.app"
if [ -f "$CONFIG_FILE" ]; then
  # shellcheck disable=SC1090
  source "$CONFIG_FILE"
fi
WORDLISTS_DIR=${WORDLISTS_DIR:-$INSTALL_DIR/wordlists}
SECLISTS_DIR=${SECLISTS_DIR:-$WORDLISTS_DIR/SecLists}
ROCKYOU_FILE=${ROCKYOU_FILE:-$WORDLISTS_DIR/rockyou.txt}
if [ -z "$BREW_PREFIX" ]; then
  case "$(uname -m)" in arm64) BREW_PREFIX=/opt/homebrew ;; *) BREW_PREFIX=/usr/local ;; esac
fi
PATH="$BIN_DIR:${GEM_BIN:+$GEM_BIN:}$BREW_PREFIX/bin:$BREW_PREFIX/sbin:$BREW_PREFIX/opt/ruby@3.4/bin:$BREW_PREFIX/opt/grep/libexec/gnubin:$BREW_PREFIX/opt/openldap/bin:$BREW_PREFIX/opt/krb5/bin:$BREW_PREFIX/opt/bind/bin:$BREW_PREFIX/opt/bind/sbin:$PATH"
export PATH

report() {
  local label=$1 result=$2 detail=${3:-} required=${4:-1}
  if [ "$result" = yes ]; then
    AVAILABLE=$((AVAILABLE + 1))
    printf '[OK]       %-30s' "$label"
    if [ "$SHOW_PATHS" -eq 1 ] && [ -n "$detail" ]; then printf ' %s' "$detail"; fi
    printf '\n'
  elif [ "$required" -eq 1 ]; then
    MISSING=$((MISSING + 1))
    printf '[MISSING]  %s\n' "$label"
  else
    OPTIONAL_MISSING=$((OPTIONAL_MISSING + 1))
    printf '[OPTIONAL] %s not found\n' "$label"
  fi
}

check_command() {
  local tool=$1 required=${2:-1} location
  if location=$(command -v "$tool" 2>/dev/null); then
    report "$tool" yes "$location" "$required"
  else
    report "$tool" no '' "$required"
  fi
}

check_file() {
  local label=$1 path=$2 required=${3:-1}
  if [ -f "$path" ] || [ -d "$path" ]; then
    report "$label" yes "$path" "$required"
  else
    report "$label" no '' "$required"
  fi
}

printf 'Kali2Mac 1.2.0 - local inventory\n\n'
# Core checks reflect the installer verification; other commands are informative.
for tool in brew pipx grep egrep ggrep git curl jq nmap masscan rustscan ffuf gobuster feroxbuster sqlmap nuclei httpx hashcat john zip2john pfx2john openvpn ntpdate smbclient rpcclient ldapsearch ldapmodify kinit tor bettercap ettercap nxc certipy impacket-GetNPUsers impacket-GetUserSPNs impacket-secretsdump impacket-ntlmrelayx bloodhound-ce-python bloodhound-python ldapdomaindump bloodyAD pypykatz enum4linux-ng wafw00f evil-winrm kerbrute ligolo-proxy ligolo-agent; do
  check_command "$tool"
done
for tool in arp-scan socat mtr iperf3 dig whois xfreerdp proxychains4 sshuttle nikto naabu katana subfinder amass testssl sslscan hydra pwntools r2 ghidra binwalk yara exiftool jadx apktool semgrep trivy grype aircrack-ng wfuzz uploadserver name-that-hash; do
  check_command "$tool" 0
done
# Check the tunnel package's own executable instead of an unrelated LLDB command.
check_file chisel-tunnel "$BREW_PREFIX/opt/chisel-tunnel/bin/chisel" 0

if [ "$SKIP_CASKS" -eq 0 ]; then
  check_file 'OWASP ZAP' "$ZAP_APP_PATH" 0
  check_command zap 0
  check_file 'Burp Suite' /Applications/Burp\ Suite.app 0
  check_file Wireshark /Applications/Wireshark.app 0
  check_command adb 0
fi
if [ "$SKIP_WORDLISTS" -eq 0 ]; then
  check_file RockYou "$ROCKYOU_FILE"
  check_file 'SecLists/Usernames' "$SECLISTS_DIR/Usernames"
  check_file 'SecLists/Passwords' "$SECLISTS_DIR/Passwords"
fi
for binary in ligolo-agent-linux-amd64 ligolo-agent-windows-amd64.exe kerbrute-linux-amd64 kerbrute-windows-amd64.exe; do
  check_file "$binary" "$INSTALL_DIR/bin/$binary"
done
printf '\nAvailable: %d | Missing required: %d | Optional not found: %d\n' "$AVAILABLE" "$MISSING" "$OPTIONAL_MISSING"
[ "$MISSING" -eq 0 ]
