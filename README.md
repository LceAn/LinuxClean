# LinuxClean

[![Shell CI](https://github.com/LceAn/LinuxClean/actions/workflows/ci.yml/badge.svg)](https://github.com/LceAn/LinuxClean/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

English · [简体中文](README.zh-CN.md)

LinuxClean is a conservative, scriptable maintenance tool for Debian/Ubuntu-like Linux systems. It reports the machine state, previews eligible files, asks before destructive actions, and supports unattended jobs through explicit command-line options.

Leading zeroes in `--max-items` and `--keep-days` are decimal. For example, `008` means eight. A journal size must be positive and include a unit.

## Read-only JSON preview

```bash
sudo bash LinuxClean.sh --mode standard --keep-days 14 --json
```

`--json` always implies dry-run, including with `--yes`. Choose `quick`, `standard` or `full`. Stdout contains one schema-1 object with byte estimates, action counts and a `steps` array. Check `incomplete_scans` for interrupted file walks. No file names are emitted. Estimates are logical sizes and may differ from space actually released. Interactive modes and `--log-file` are rejected. Parsing the report in the test suite requires Python 3. The tool itself needs no JSON library.

## Highlights

- Quick, standard, full, and custom cleanup modes.
- `--dry-run` preview with no filesystem or package changes.
- Size-sorted candidates and reclaim estimates, using a memory-bounded Top-N preview capped at 20 files by default.
- Age-based cleanup for `/tmp` and user caches (7 days by default), protecting fresh/active files.
- APT cache cleanup through `apt-get clean`.
- systemd journal vacuuming with a validated size target.
- Release-aware old-kernel detection that protects both the running kernel and the newest fallback, and groups matching image, modules, and headers packages.
- Handles root plus regular local users, or one selected user with `--user`.
- English/Chinese output, automatic locale detection, optional log file, lock, color control, and useful exit codes.
- Independent journal and kernel choices in custom mode, plus stale-lock-safe concurrency control with `flock`.

## Requirements

- Bash 4.3+ (Bash 5 recommended)
- Root privileges (`sudo` or a root shell)
- Optional tools are detected at runtime: `apt-get`, `dpkg-query`, `journalctl`, `flock`, `nproc`, and `free`.

## Usage

```bash
chmod +x LinuxClean.sh

# Interactive menu
sudo ./LinuxClean.sh

# Safe preview first
sudo ./LinuxClean.sh --mode standard --keep-days 14 --dry-run

# Show only the 10 largest file candidates
sudo ./LinuxClean.sh --mode full --dry-run --max-items 10

# Unattended daily job
sudo ./LinuxClean.sh --mode quick --yes --log-file /var/log/linuxclean.log

# Full cleanup with a larger journal retention limit
sudo ./LinuxClean.sh --mode full --journal-size 1G
```

### Options

| Option | Meaning |
| --- | --- |
| `-m, --mode MODE` | `quick`, `standard`, `full`, or `custom` |
| `-y, --yes` | Skip confirmations (use with a reviewed mode) |
| `--dry-run` | Print candidates/commands without changing anything |
| `--keep-days N` | Remove only files older than N days; default `7` |
| `--max-items N` | Show at most N file candidates in dry-run; default `20`, `0` hides item details |
| `--journal-size SIZE` | Journal target such as `100M` or `1G`; default `100M` |
| `--user USER` | Limit cache cleanup to one local user |
| `--language en\|zh` | Override locale detection |
| `--no-color` | Disable ANSI colors |
| `--log-file FILE` | Append plain-text output to FILE with a timestamped header |
| `-h, --help` / `-V, --version` | Show help/version |

If stdin is not a terminal, `--mode` is required. This prevents a scheduled job from hanging at an interactive prompt.

## Safety model

LinuxClean deliberately avoids broad recursive deletion:

1. `/tmp` and `~/.cache` files are removed only when older than `--keep-days`; empty directories are removed afterwards.
2. APT is cleaned through its package-manager command rather than deleting package files directly.
3. The running kernel and newest fallback kernel are protected. Meta packages and unversioned package names are not candidates.
4. Every destructive mode prompts by default. Review `--dry-run` output before using `--yes` in automation.
5. A process lock prevents two cleanup jobs from running at the same time.

The tool does not remove documents, photos, application data, databases, or arbitrary paths outside the cleanup targets.

## Testing

Run the local smoke tests:

```bash
./test-i18n.sh
bash tests/test-unit.sh
bash -n LinuxClean.sh
```

GitHub Actions runs Bash syntax, ShellCheck, unit, CLI/i18n, and full dry-run checks. The v3.0 baseline was also checked on a Debian 11 host (`5.10.0-32-amd64`) without changing it; see [test-report.md](test-report.md) for the exact v3.1 validation boundary.

## Project structure

```
LinuxClean/
├── LinuxClean.sh            # Main cleanup script
├── test-i18n.sh             # CLI and i18n smoke tests
├── tests/test-unit.sh       # Unit tests for pure helpers
├── .github/workflows/ci.yml # Syntax, ShellCheck, unit and dry-run checks
├── CHANGELOG.md
├── ROADMAP.md
├── test-report.md
├── LICENSE
├── README.md                # English documentation
└── README.zh-CN.md          # Simplified Chinese documentation
```

## Documentation

- [CHANGELOG.md](CHANGELOG.md) — changelog (Chinese)
- [ROADMAP.md](ROADMAP.md) — future plans
- [test-report.md](test-report.md) — validation notes

## License

MIT — see [LICENSE](LICENSE).
