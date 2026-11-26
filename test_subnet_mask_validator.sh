#!/usr/bin/env bash
#
# Tests for subnet-mask-validator. Run with: bash test_subnet_mask_validator.sh
#
# Uses a tiny TAP-like harness. We deliberately avoid `set -e` around the
# assertions because we want to keep running after a failure and report the
# full picture; we track failures ourselves and exit non-zero at the end.

set -uo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=subnet_mask_validator.sh
. "$SCRIPT_DIR/subnet_mask_validator.sh"

TESTS_RUN=0
TESTS_FAILED=0

assert_eq() {
  local expected="$1"
  local actual="$2"
  local label="$3"
  TESTS_RUN=$((TESTS_RUN + 1))
  if [ "$expected" = "$actual" ]; then
    printf 'ok %d - %s\n' "$TESTS_RUN" "$label"
  else
    TESTS_FAILED=$((TESTS_FAILED + 1))
    printf 'not ok %d - %s\n' "$TESTS_RUN" "$label"
    printf '  expected: [%s]\n' "$expected"
    printf '  actual:   [%s]\n' "$actual"
  fi
}

# --- mask_to_cidr: happy path -------------------------------------------------

assert_eq "24" "$(subnet_mask_validator_mask_to_cidr 255.255.255.0)" "mask_to_cidr /24"
assert_eq "16" "$(subnet_mask_validator_mask_to_cidr 255.255.0.0)" "mask_to_cidr /16"
assert_eq "8"  "$(subnet_mask_validator_mask_to_cidr 255.0.0.0)" "mask_to_cidr /8"
assert_eq "32" "$(subnet_mask_validator_mask_to_cidr 255.255.255.255)" "mask_to_cidr /32"
assert_eq "0"  "$(subnet_mask_validator_mask_to_cidr 0.0.0.0)" "mask_to_cidr /0"
assert_eq "25" "$(subnet_mask_validator_mask_to_cidr 255.255.255.128)" "mask_to_cidr /25"
assert_eq "30" "$(subnet_mask_validator_mask_to_cidr 255.255.255.252)" "mask_to_cidr /30"

# --- mask_to_cidr: non-contiguous masks are rejected --------------------------

subnet_mask_validator_mask_to_cidr 255.0.255.0 >/dev/null 2>&1
assert_eq "1" "$?" "non-contiguous 255.0.255.0 rejected"

subnet_mask_validator_mask_to_cidr 0.255.0.0 >/dev/null 2>&1
assert_eq "1" "$?" "non-contiguous 0.255.0.0 rejected"

subnet_mask_validator_mask_to_cidr 255.255.254.1 >/dev/null 2>&1
assert_eq "1" "$?" "non-contiguous 255.255.254.1 rejected"

# --- mask_to_cidr: malformed input --------------------------------------------

subnet_mask_validator_mask_to_cidr "255.255.255" >/dev/null 2>&1
assert_eq "1" "$?" "three octets rejected"

subnet_mask_validator_mask_to_cidr "255.255.255.0.0" >/dev/null 2>&1
assert_eq "1" "$?" "five octets rejected"

subnet_mask_validator_mask_to_cidr "255.255.255.256" >/dev/null 2>&1
assert_eq "1" "$?" "octet above 255 rejected"

subnet_mask_validator_mask_to_cidr "255.255.255.01" >/dev/null 2>&1
assert_eq "1" "$?" "leading zero in octet rejected"

subnet_mask_validator_mask_to_cidr "255.255.255.-1" >/dev/null 2>&1
assert_eq "1" "$?" "negative octet rejected"

subnet_mask_validator_mask_to_cidr "" >/dev/null 2>&1
assert_eq "1" "$?" "empty string rejected"

subnet_mask_validator_mask_to_cidr "255.255.255.x" >/dev/null 2>&1
assert_eq "1" "$?" "non-numeric octet rejected"

# --- cidr_to_mask: happy path -------------------------------------------------

assert_eq "255.255.255.0"   "$(subnet_mask_validator_cidr_to_mask 24)" "cidr_to_mask 24"
assert_eq "255.255.0.0"     "$(subnet_mask_validator_cidr_to_mask 16)" "cidr_to_mask 16"
assert_eq "255.0.0.0"       "$(subnet_mask_validator_cidr_to_mask 8)"  "cidr_to_mask 8"
assert_eq "255.255.255.255" "$(subnet_mask_validator_cidr_to_mask 32)" "cidr_to_mask 32"
assert_eq "0.0.0.0"         "$(subnet_mask_validator_cidr_to_mask 0)"  "cidr_to_mask 0"
assert_eq "255.255.255.128" "$(subnet_mask_validator_cidr_to_mask 25)" "cidr_to_mask 25"
assert_eq "255.255.255.252" "$(subnet_mask_validator_cidr_to_mask 30)" "cidr_to_mask 30"
assert_eq "128.0.0.0"       "$(subnet_mask_validator_cidr_to_mask 1)"  "cidr_to_mask 1"
assert_eq "255.255.255.254" "$(subnet_mask_validator_cidr_to_mask 31)" "cidr_to_mask 31"

# --- cidr_to_mask: out of range -----------------------------------------------

subnet_mask_validator_cidr_to_mask 33 >/dev/null 2>&1
assert_eq "1" "$?" "prefix 33 rejected"

subnet_mask_validator_cidr_to_mask "" >/dev/null 2>&1
assert_eq "1" "$?" "empty prefix rejected"

subnet_mask_validator_cidr_to_mask "-1" >/dev/null 2>&1
assert_eq "1" "$?" "negative prefix rejected"

subnet_mask_validator_cidr_to_mask "abc" >/dev/null 2>&1
assert_eq "1" "$?" "non-numeric prefix rejected"

subnet_mask_validator_cidr_to_mask "024" >/dev/null 2>&1
assert_eq "1" "$?" "leading-zero prefix rejected"

# --- round trip ---------------------------------------------------------------

for p in 0 1 7 8 15 16 23 24 25 30 31 32; do
  m=$(subnet_mask_validator_cidr_to_mask "$p")
  back=$(subnet_mask_validator_mask_to_cidr "$m")
  assert_eq "$p" "$back" "round trip prefix $p"
done

# --- validate -----------------------------------------------------------------

assert_eq "valid"   "$(subnet_mask_validator_validate 255.255.255.0)" "validate contiguous"
assert_eq "invalid" "$(subnet_mask_validator_validate 255.0.255.0)" "validate non-contiguous"
assert_eq "invalid" "$(subnet_mask_validator_validate 1.2.3.4)"     "validate arbitrary address"
assert_eq "invalid" "$(subnet_mask_validator_validate not-a-mask)"  "validate garbage"

# --- split_cidr ---------------------------------------------------------------

assert_eq "192.168.1.0 24" "$(subnet_mask_validator_split_cidr 192.168.1.0/24)" "split_cidr basic"
assert_eq "10.0.0.0 8"     "$(subnet_mask_validator_split_cidr 10.0.0.0/8)"     "split_cidr /8"

subnet_mask_validator_split_cidr "192.168.1.0" >/dev/null 2>&1
assert_eq "1" "$?" "split_cidr without slash rejected"

subnet_mask_validator_split_cidr "192.168.1.0/33" >/dev/null 2>&1
assert_eq "1" "$?" "split_cidr with prefix 33 rejected"

subnet_mask_validator_split_cidr "192.168.1.0/" >/dev/null 2>&1
assert_eq "1" "$?" "split_cidr with empty prefix rejected"

# --- summary ------------------------------------------------------------------

printf '\n1..%d\n' "$TESTS_RUN"
if [ "$TESTS_FAILED" -eq 0 ]; then
  printf '# all %d tests passed\n' "$TESTS_RUN"
  exit 0
else
  printf '# %d of %d tests failed\n' "$TESTS_FAILED" "$TESTS_RUN"
  exit 1
fi
