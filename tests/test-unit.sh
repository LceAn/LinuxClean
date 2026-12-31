#!/usr/bin/env bash
# shellcheck disable=SC1091,SC2034

set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../LinuxClean.sh
source "$ROOT_DIR/LinuxClean.sh"

TESTS=0

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
assert_eq() {
    local expected="$1" actual="$2" label="$3"
    TESTS=$((TESTS + 1))
    [[ "$actual" == "$expected" ]] || fail "$label: expected '$expected', got '$actual'"
}
assert_true() {
    local label="$1"
    shift
    TESTS=$((TESTS + 1))
    "$@" || fail "$label"
}
assert_false() {
    local label="$1"
    shift
    TESTS=$((TESTS + 1))
    if "$@"; then fail "$label"; fi
}

assert_eq '104857600' "$(size_to_bytes 100M)" '100M conversion'
assert_eq '1073741824' "$(size_to_bytes 1G)" '1G conversion'
assert_eq '528482304' "$(size_to_bytes 'Archived journals take up 504.0M.')" 'journal sentence conversion'
assert_eq '1.5 KiB' "$(human_bytes 1536)" 'human byte formatting'

assert_true '100M should be a valid journal size' validate_journal_size 100M
assert_true '1GB should be a valid journal size' validate_journal_size 1GB
assert_false 'plain numbers should not be valid journal sizes' validate_journal_size 100

MODE=''
JOURNAL_LIMIT=100M
parse_args --mode FULL --journal-size 1g
assert_eq 'full' "$MODE" 'mode normalization'
assert_eq '1G' "$JOURNAL_LIMIT" 'journal size normalization'
(
    parse_args --max-items 008 --keep-days 009
    [[ "$MAX_PREVIEW_ITEMS" == 8 && "$KEEP_DAYS" == 9 ]] || fail "leading zeroes must be decimal"
    parse_args --max-items 000 --keep-days 00
    [[ "$MAX_PREVIEW_ITEMS" == 0 && "$KEEP_DAYS" == 0 ]] || fail "zero must stay zero"
)
assert_false 'zero journal target is invalid' validate_journal_size 0M
assert_false 'all-zero journal target is invalid' validate_journal_size 000K


unset LC_ALL LANGUAGE
LANG=zh_CN.UTF-8
detect_language
assert_eq 'zh' "$CURRENT_LANG" 'Chinese locale detection'
LANG=C
detect_language
assert_eq 'en' "$CURRENT_LANG" 'English locale detection'

assert_eq 'Full' "$(mode_name)" 'English mode name'

tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT
truncate -s 123 "$tmp_dir/old-file"
truncate -s 456 "$tmp_dir/new-file"
truncate -s 789 "$tmp_dir/largest-old-file"
touch -d '10 days ago' "$tmp_dir/old-file"
touch -d '10 days ago' "$tmp_dir/largest-old-file"
KEEP_DAYS=7
MAX_PREVIEW_ITEMS=0
scan_old_files "$tmp_dir" 0
assert_eq '2' "$SCAN_COUNT" 'old file count'
assert_eq '912' "$SCAN_BYTES" 'old file bytes'

MAX_PREVIEW_ITEMS=1
preview=$(scan_old_files "$tmp_dir" 1)
assert_true 'preview should retain the largest candidate only' test "${preview#*"$tmp_dir/largest-old-file"}" != "$preview"
assert_false 'preview should drop smaller candidates beyond the limit' test "${preview#*"$tmp_dir/old-file"}" != "$preview"

lock_file="$tmp_dir/linuxclean.flock"
if command -v flock >/dev/null 2>&1; then
    flock "$lock_file" -c 'sleep 1' &
    lock_holder=$!
    sleep 0.1
    TESTS=$((TESTS + 1))
    if (DRY_RUN=0; LOCK_FILE="$lock_file"; setup_lock) >/dev/null 2>&1; then
        fail 'flock contention should reject a second process'
    fi
    wait "$lock_holder"
else
    mkdir "${lock_file}.d"
    TESTS=$((TESTS + 1))
    if (DRY_RUN=0; LOCK_FILE="$lock_file"; setup_lock) >/dev/null 2>&1; then
        fail 'fallback lock contention should reject a second process'
    fi
    rmdir "${lock_file}.d"
fi

assert_eq '6.1.0-20-amd64' "$(kernel_release_from_image_package linux-image-6.1.0-20-amd64)" 'signed image release'
assert_eq '6.8.0-52-generic' "$(kernel_release_from_image_package linux-image-unsigned-6.8.0-52-generic)" 'unsigned image release'
assert_false 'kernel metapackage must not produce a release' kernel_release_from_image_package linux-image-amd64

mapfile -t kernels < <(
    sorted_nonrunning_kernel_releases '6.1.0-20-amd64' \
        6.1.0-20-amd64 \
        6.1.0-18-amd64 \
        6.1.0-21-amd64 \
        6.1.0-19-amd64
)
assert_eq '3' "${#kernels[@]}" 'non-running kernel count'
assert_eq '6.1.0-18-amd64' "${kernels[0]}" 'kernel version sort start'
assert_eq '6.1.0-21-amd64' "${kernels[2]}" 'kernel version sort end'

mapfile -t kernel_packages < <(
    printf '%s\n' \
        linux-image-6.1.0-18-amd64 \
        linux-headers-6.1.0-18-amd64 \
        linux-modules-6.1.0-18-amd64 \
        linux-modules-extra-6.1.0-18-amd64 \
        linux-image-6.1.0-20-amd64 \
        linux-image-amd64 |
        filter_kernel_packages_for_releases 6.1.0-18-amd64
)
assert_eq '4' "${#kernel_packages[@]}" 'kernel release package group count'
assert_eq 'linux-modules-extra-6.1.0-18-amd64' "${kernel_packages[3]}" 'kernel release package group end'

mapfile -t residual < <(
    printf '%s\n' \
        $'linux-image-6.1.0-10-amd64\tdeinstall ok config-files' \
        $'linux-headers-6.1.0-10-common\tdeinstall ok config-files' \
        $'linux-image-amd64\tdeinstall ok config-files' \
        $'nginx\tdeinstall ok config-files' \
        $'linux-image-6.1.0-20-amd64\tinstall ok installed' |
        filter_residual_kernel_packages
)
assert_eq '2' "${#residual[@]}" 'residual kernel filter count'
assert_eq 'linux-image-6.1.0-10-amd64' "${residual[0]}" 'residual image filter'
assert_eq 'linux-headers-6.1.0-10-common' "${residual[1]}" 'residual headers filter'

CUSTOM_JOURNAL=0
CUSTOM_KERNEL=0
clean_journal() { CUSTOM_JOURNAL=$((CUSTOM_JOURNAL + 1)); }
clean_old_kernels() { CUSTOM_KERNEL=$((CUSTOM_KERNEL + 1)); }
run_custom <<< $'4\n0' >/dev/null
assert_eq '1' "$CUSTOM_JOURNAL" 'custom journal selection'
assert_eq '0' "$CUSTOM_KERNEL" 'custom journal must not run kernel cleanup'
run_custom <<< $'5\n0' >/dev/null
assert_eq '1' "$CUSTOM_KERNEL" 'custom kernel selection'

DRY_RUN=1
assert_true 'dry-run confirmations should be automatic' confirm

# No privileged operations or system directories in JSON regression tests.
# Replacements are called indirectly via main and run_step in the sourced script.
# shellcheck disable=SC2329
(
    require_root() { :; }
    setup_logging() { fail "JSON must not open a log"; }
    setup_lock() { fail "JSON must not create a lock"; }
    clean_tmp() {
        [[ "$DRY_RUN" == 1 ]] || fail "missing dry-run"
        printf 'temporary files\n'
        add_estimate 912
    }
    clean_apt_cache() { add_estimate 110; }
    clean_user_cache() { add_estimate 48; }
    clean_journal() { add_estimate 0; }
    clean_old_kernels() { add_estimate 10; add_estimate 0; }
    DRY_RUN=0
    main --mode full --json --yes --keep-days 009 --language zh
) > "$tmp_dir/report.json"
python3 - "$tmp_dir/report.json" <<'PY'
import json, sys
with open(sys.argv[1]) as report:
    data = json.load(report)
assert data["mode"] == "full" and data["dry_run"] is True and data["keep_days"] == 9
assert data["estimated_bytes"] == 1080 and data["actions"] == 6
assert [row["category"] for row in data["steps"]] == ["tmp","apt_cache","user_cache","journal","kernels"]
assert sum(row["estimated_bytes"] for row in data["steps"]) == data["estimated_bytes"]
assert data["steps"][-1]["actions"] == 2 and data["incomplete_scans"] == 0
PY
TESTS=$((TESTS+1))

for arg in "--mode custom --json" "--json --mode quick --log-file foo" "--mode bogus --json" "--json"; do
    IFS=' ' read -r -a flags <<< "$arg"
    status=0
    (MODE=""; parse_args "${flags[@]}") >/dev/null 2>&1 || status=$?
    assert_eq 1 "$status" "reject $arg"
done
(
    mkdir "$tmp_dir/files"
    special="$tmp_dir/files/"$'white space\tquote"\nend'
    printf '12345' > "$special"
    touch -d '12 days ago' "$special"
    # This sentinel must stay unused unless a per-file subprocess regresses.
    # shellcheck disable=SC2329
    stat() { fail 'stat must not run per file'; }
    scan_old_files "$tmp_dir/files" 0
    assert_eq 5 "$SCAN_BYTES" "special filename"
    assert_eq 1 "$SCAN_COUNT" "special filename counted once"
    scan_old_files "$tmp_dir/missing" 0
    assert_eq 1 "$INCOMPLETE_SCANS" "missing directory reported"
)
TESTS=$((TESTS+3))

printf 'PASS: %d unit checks\n' "$TESTS"
