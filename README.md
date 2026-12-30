# Kali2Mac

**Version 1.2.0**

A curated Kali-style security toolkit for native macOS.

Kali2Mac installs and maintains a practical selection of command-line tools,
wordlists and compiled utilities commonly used in Kali Linux workflows. It is
not a complete Kali Linux port or a replacement for a Kali virtual machine.

The installer is designed for both Apple Silicon and Intel Macs. The original Apple Silicon setup was validated on macOS 26. Version 1.2.0 has
undergone static syntax checks and requires a fresh macOS integration test on
both Apple Silicon and Intel.

The default toolkit root is `$HOME/Security`, but it can be changed at install
time. User-facing commands are exposed through `$HOME/.local/bin` by default.

Ligolo-ng is the managed tunnelling tool. Chisel tunnel is an optional Homebrew
component. This project does not require personal host or assessment data.

> Use these tools only on systems and networks for which you have explicit
> authorization.

## 1. Requirements before running the installer

Prepare the following first:

- macOS 12 or newer on Apple Silicon (`arm64`) or Intel (`x86_64`).
- An administrator account. Some Homebrew casks and network components can ask
  for the macOS administrator password.
- Xcode Command Line Tools.
- Internet access to GitHub, Homebrew and `http.kali.org`.
- At least 12 GiB of free disk space. More space is recommended because the
  complete SecLists collection is large.
- A normal interactive terminal. Do not run the entire script with `sudo`.

Install the Xcode Command Line Tools if necessary:

```bash
xcode-select --install
```

Finish the Apple installation dialog before continuing. Homebrew does not have
to be installed beforehand; `install.sh` can install it with your confirmation.

The installer can check the requirements without changing the Mac:

```bash
chmod +x install.sh update-all.sh check-tools.sh
./install.sh --check
```

Resolve every reported `[WARN]` associated with a failed requirement before
starting the full installation.

## 2. Quick installation

Clone the repository and run the installer:

```bash
git clone https://github.com/h3st4k3r/Kali2Mac.git
cd Kali2Mac
chmod +x install.sh update-all.sh check-tools.sh
./install.sh --check
./install.sh
exec zsh -l
```

The script displays the requirements, runs the checks and asks for confirmation
before installing anything. It is idempotent: existing managed formulae,
applications, repositories and files are reused unless `--force` is selected.

The default layout is:

```text
$HOME/Security/                    Toolkit data and source root
$HOME/.local/bin/                  User-facing commands
$HOME/.local/share/pipx/           Isolated Python applications
$HOME/.config/kali2mac/             Persistent installer configuration
$HOME/Applications/ZAP.app/        User-local OWASP ZAP application
```

### Custom installation directory

Use an absolute path or a path relative to the current directory:

```bash
./install.sh --install-dir "$HOME/OffensiveSecurity"
```

The executable directory can be customized independently:

```bash
./install.sh \
  --install-dir "$HOME/OffensiveSecurity" \
  --bin-dir "$HOME/bin/security"
```

The selected values are saved in
`$HOME/.config/kali2mac/config.env` by default. If `XDG_CONFIG_HOME` is set,
its value is used instead of `$HOME/.config`. The updater reads the same file,
so the paths do not have to be entered again.

### Installer options

| Option | Effect |
| --- | --- |
| `--install-dir PATH` | Changes the toolkit data and source root. |
| `--bin-dir PATH` | Changes the directory that exposes executables. |
| `--check` | Performs read-only prerequisite checks and exits. |
| `--yes` | Accepts the toolkit's own confirmations where possible. macOS or Homebrew may still request input. |
| `--force` | Reinstalls isolated applications and refreshes managed content. |
| `--skip-casks` | Skips graphical applications, XQuartz and OWASP ZAP. |
| `--skip-wordlists` | Skips RockYou and SecLists. |
| `--with-wfuzz` | Attempts optional Wfuzz installation from upstream Git, in pipx. |
| `-h`, `--help` | Displays command help. |

## 3. What is installed

### Base environment and build dependencies

- Bash, GNU grep, GNU coreutils, GNU findutils, GNU sed, GNU tar, GNU awk and
  GNU make.
- Git, Git LFS, curl, wget, jq, yq, ripgrep, fd, tree, tmux, watch and rsync.
- 7-Zip, xz, zstd, OpenSSL, SQLite, pkg-config and CA certificates.
- Python 3.12, pipx, Ruby 3.4, Rust and Go.

Homebrew GNU grep is placed before the system grep tools in the managed shell
environment. This provides `grep`, `egrep` and `ggrep` from Homebrew.
GNU grep may describe `egrep` as obsolete and recommend `grep -E`; that warning
is expected, and the compatibility command remains available.

### Network, VPN, tunnelling and remote access

- Nmap, Masscan, RustScan, arp-scan, socat, mtr and iperf3.
- BIND utilities, whois, OpenVPN, NTP, OpenLDAP, Samba and Kerberos tools.
- FreeRDP, proxychains-ng, sshuttle and Tor.
- Optional Chisel tunnel (`chisel-tunnel` formula); conflicting packages are never removed automatically.
- Bettercap and Ettercap for network inspection and interception.
- Ligolo-ng proxy and agent compiled for the host Mac.
- Ligolo-ng agents cross-compiled for Linux amd64 and Windows amd64.

The managed sources are the official
[Ligolo-ng repository](https://github.com/nicocha30/ligolo-ng) and
[Kerbrute repository](https://github.com/ropnop/kerbrute).

Tor is installed but is not started automatically. Run it in the foreground
with `tor`, or explicitly enable the background service with
`brew services start tor`.

### Web and service assessment

- ffuf, Gobuster, Feroxbuster, Nikto, sqlmap and testssl.sh.
- Nuclei, ProjectDiscovery HTTPX, Amass, Subfinder, Naabu and Katana.
- SSLScan, wafw00f and Python Upload Server.
- Optional Wfuzz (`--with-wfuzz`), installed from upstream source in an isolated environment. The published PyPI metadata is incompatible with modern pip; the compatibility constraint `setuptools<81` applies only to the Wfuzz environment.
- OWASP ZAP, installed from its official architecture-specific macOS release.
- Burp Suite Community Edition is installed as a graphical application unless
  casks are skipped.

ZAP is installed under `$HOME/Applications/ZAP.app` and exposed as `zap` in the
configured executable directory. It is not installed through the Homebrew
[`zap` cask](https://formulae.brew.sh/cask/zap) because that cask is scheduled
to be disabled on September 1, 2026.
The downloaded disk image is verified against the SHA-256 digest published in
the official GitHub release metadata before the application is replaced.

### Active Directory and Windows

- NetExec (`nxc`), Impacket, Certipy, BloodHound CE collector and the legacy
  BloodHound Python collector.
- ldapdomaindump, BloodyAD, pypykatz, enum4linux-ng and Evil-WinRM.
- Kerbrute compiled for the host Mac and cross-compiled for Linux amd64 and
  Windows amd64.
- Kali-compatible aliases for `impacket-GetNPUsers`,
  `impacket-GetUserSPNs`, `impacket-secretsdump` and `impacket-ntlmrelayx`.

### Passwords, reversing, mobile and supporting tools

- Hashcat, John the Ripper Jumbo, Hydra and pwntools.
- `zip2john` and a Python-backed `pfx2john` wrapper.
- Radare2, Ghidra, Binwalk, YARA and ExifTool.
- JADX, Apktool and Android platform tools.
- Semgrep, Trivy and Grype.
- Aircrack-ng and hcxtools.
- Wireshark, XQuartz and Burp Suite as optional Homebrew casks.

### Wordlists

The script downloads the current Kali `wordlists` and `seclists` packages,
extracts them without installing Debian packages and creates this layout:

```text
$INSTALL_DIR/wordlists/rockyou.txt
$INSTALL_DIR/wordlists/rockyou.txt.gz
$INSTALL_DIR/wordlists/SecLists/
$INSTALL_DIR/wordlists/users      -> SecLists/Usernames
$INSTALL_DIR/wordlists/passwords  -> SecLists/Passwords
$INSTALL_DIR/wordlists/web        -> SecLists/Discovery/Web-Content
$INSTALL_DIR/wordlists/dns        -> SecLists/Discovery/DNS
$INSTALL_DIR/wordlists/custom/
```

The complete Kali SecLists tree is retained, including its username, password,
discovery, fuzzing, payload, web-shell and pattern collections. These shell
variables are added to the login environment:

```bash
echo "$WORDLISTS"
echo "$ROCKYOU"
echo "$SECLISTS"
```

## 4. Generated directory structure

The selected installation root contains:

```text
bin/               Cross-compiled Linux and Windows binaries
config/            Wordlist package-version metadata
evidence/          Timestamped updater logs
src/               Managed Git repositories
tools/pivoting/    Space for user-managed tunnelling utilities
tools/powershell/  Space for PowerShell transfer tools
tools/windows/     Space for Windows transfer tools
vpn/               Place for your own OpenVPN profiles
wordlists/         RockYou, SecLists and custom lists
workspaces/        Assessment workspaces
```

No credentials, VPN profiles, targets or engagement data are embedded in these
files. Store `.ovpn` profiles in the `vpn` directory if that matches your own
workflow.

## 5. Updating everything later

Run the updater from this project directory:

```bash
./update-all.sh
```

It uses the saved configuration and performs the following operations:

1. Updates Homebrew metadata and upgrades the formulae managed by this toolkit.
2. Upgrades the managed Homebrew casks unless they are skipped.
3. Checks the official OWASP ZAP release, verifies its published SHA-256 digest
   and updates the user-local application when necessary.
4. Upgrades all applications in the configured pipx environment.
5. Reinstalls Git-based NetExec and enum4linux-ng packages from their current
   upstream revisions.
6. Updates Evil-WinRM under Homebrew Ruby 3.4.
7. Fast-forwards clean Ligolo-ng and Kerbrute repositories and rebuilds every
   host and cross-compiled binary.
8. Checks the Kali mirror and refreshes RockYou or SecLists when its package
   version changes.
9. Refreshes compatibility commands, Git LFS state and Nuclei templates.
10. Runs command and Impacket execution checks.

Update logs are written to:

```text
$INSTALL_DIR/evidence/kali2mac-update-YYYYMMDD-HHMMSS.log
```

Repositories containing local changes are not pulled. The updater reports the
path and continues without overwriting the changes.

### Updater options

| Option | Effect |
| --- | --- |
| `--config PATH` | Reads a non-default generated configuration file. |
| `--full-homebrew` | Upgrades every Homebrew formula and cask on the Mac, not only toolkit components. |
| `--skip-casks` | Skips all graphical application upgrades, including OWASP ZAP. |
| `--skip-wordlists` | Skips the Kali package checks and wordlist refresh. |
| `--yes` | Skips the updater's initial confirmation. |
| `-h`, `--help` | Displays command help. |

The normal, limited update is recommended:

```bash
./update-all.sh
```

Use the broader Homebrew mode only when you intentionally want to update every
Homebrew-managed package on the machine:

```bash
./update-all.sh --full-homebrew
```

Run `install.sh` again when a future version of this project adds a new tool;
the updater upgrades existing components but does not expand the manifest.

### Migrating from 1.0.0 or 1.1.0

After updating the project source, rerun `./install.sh` before using the updater.
If the original installation used custom `--install-dir` or `--bin-dir` options,
pass the same paths again. Do not use `--force` unless a reinstall is required.
Use `--with-wfuzz` if you want the optional Wfuzz installation. Existing personal
files and Git repositories are not intentionally replaced by the migration.

The updater maintains Chisel tunnel and Wfuzz only if they are already installed.
It does not install missing optional applications.

## 6. Important migration for an existing pipx setup

Some pipx versions on macOS use a default environment under
`$HOME/Library/Application Support/pipx`. The space in `Application Support`
can produce invalid shebangs for scripts exposed by some packages. A command can
therefore exist in `$HOME/.local/bin` but fail with `bad interpreter`.

This toolkit deliberately sets:

```text
PIPX_HOME=$HOME/.local/share/pipx
```

Run `install.sh` once even if most Homebrew packages are already installed. It
will populate the safe pipx environment and then verify that an Impacket command
actually starts. Existing virtual environments under the old location are not
deleted automatically.

Do not run `update-all.sh` before the installer has created its configuration.
The updater refuses an unconfigured or whitespace-containing `PIPX_HOME` rather
than silently maintaining broken command wrappers.

## 7. Verification

After installation and `exec zsh -l`, useful checks include:

```bash
command -v egrep ggrep openvpn tor bettercap ettercap zap
command -v go ruby nxc certipy evil-winrm
command -v zip2john pfx2john
command -v impacket-GetNPUsers impacket-GetUserSPNs impacket-secretsdump
command -v bloodhound-ce-python ligolo-proxy kerbrute

impacket-GetNPUsers -h >/dev/null && echo "Impacket execution: OK"
test -f "$ROCKYOU" && echo "RockYou: OK"
test -d "$SECLISTS/Usernames" && echo "SecLists usernames: OK"
```

The installer and updater also check Impacket's MD4 implementation using a
public test vector within its isolated Python environment. They do not enable
OpenSSL legacy providers globally or modify system Python.

For a read-only inventory without network requests or tool execution:

```bash
./check-tools.sh
./check-tools.sh --paths
./check-tools.sh --skip-casks --skip-wordlists
```

The default output omits local filesystem paths. `--paths` shows them only in the
local terminal. No report is uploaded or saved. The inventory checks command
availability and local files, not actual assessment behaviour or package versions.
Missing optional tools do not cause a nonzero exit status.

The installer and updater both run their own final verification. The installer
returns a non-zero status if a required command, compiled binary or wordlist is
missing.

## 8. Troubleshooting

### `pipx: command not found`

Start a new login shell and retry:

```bash
exec zsh -l
```

If the installation stopped before the profile was configured, locate Homebrew
and rerun the installer:

```bash
eval "$(/opt/homebrew/bin/brew shellenv)"  # Apple Silicon
# eval "$(/usr/local/bin/brew shellenv)"   # Intel, use this instead
./install.sh
```

### GitHub clone fails with a LibreSSL connection error

Check the VPN, proxy, DNS and network connection, then retry the installer. The
managed environment prefers Homebrew Git and its current certificate bundle
after those packages have been installed.

### Evil-WinRM reports that Ruby is too old

Do not install it with Apple's system Ruby. The installer uses Homebrew Ruby
3.4 and adds its gem executable directory to the managed `PATH`.

### `go: command not found`

Rerun `install.sh`. Go is a declared Homebrew build dependency and is installed
before Ligolo-ng or Kerbrute is compiled.

### NetExec reports a missing `netexec` symlink

On a case-insensitive macOS filesystem, the `NetExec` and `netexec` application
names can collide. Use the supported `nxc` command. The verification requires
`nxc`, not the optional `netexec` alias.

### XQuartz or a graphical tool is not immediately available

Finish any macOS installer prompts and start a new login session. Some XQuartz
environment changes only take effect after logging out and back in.

### macOS blocks the first OWASP ZAP launch

Open `$HOME/Applications/ZAP.app` once from Finder. If macOS blocks it, use the
explicit approval offered under **System Settings > Privacy & Security**. The
installer does not disable Gatekeeper or remove quarantine attributes.

## 9. Re-running safely

- A normal rerun installs missing components and keeps existing managed content.
- `--force` recreates pipx applications and refreshes managed wordlists.
- The installer never deletes the older default pipx directory automatically.
- The updater never resets Git repositories or overwrites local repository
  changes.
- Personal wordlists under `wordlists/custom` are not deleted by either script.


## 10. Release notes: 1.2.0

- Includes the 1.1.0 changes: Tor, Ettercap, OWASP ZAP and ZAP SHA-256 verification.
- Stages a replacement ZAP application before removing the existing copy.
- Adds optional Chisel tunnel, optional Wfuzz and a `tools/pivoting` directory.
- Adds local inventory and isolated Impacket dependency/startup checks.
- Rejects privileged execution of the installer and updater.
- Retains the original isolated pipx, Homebrew, GNU tools, wordlists and native/cross-compiled utilities.

PassTheCert and other proposed additions are not included in the managed manifest
until their packaging and macOS compatibility are independently validated. The
installation continues to resolve upstream packages dynamically; this is not a
fully version-pinned or reproducible build.
