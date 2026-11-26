#!/usr/bin/env bash
#
# subnet-mask-validator
#
# Validates IPv4 subnet masks and converts between CIDR prefix length and
# dotted-decimal notation. Bash-only, coreutils + builtins, no other tools.
#
# Design decision: a "valid" mask is a contiguous run of 1 bits followed by a
# contiguous run of 0 bits (RFC 950 / classless addressing). Non-contiguous
# masks such as 255.0.255.0 are rejected, because they are not usable as
# subnet masks even though they are syntactically dotted-decimal.
#
# CIDR prefix lengths are 0..32 inclusive. Prefix 0 (0.0.0.0) and prefix 32
# (255.255.255.255) are both accepted: a /0 default route and a /32 host route
# are real, valid configurations.

# Convert a dotted-decimal mask into a CIDR prefix length.
#
# Prints the prefix length (0..32) on stdout and returns 0 on success.
# Prints nothing and returns 1 for anything that is not a valid contiguous
# IPv4 subnet mask.
#
# We accept exactly four decimal octets, each 0..255, with no leading zeros
# beyond a single "0" (so "01" is rejected). Leading zeros are ambiguous with
# octal and are a classic source of parsing bugs, so we forbid them.
subnet_mask_validator_mask_to_cidr() {
  local mask="$1"
  local IFS='.'
  # shellcheck disable=SC2206
  local octets=($mask)
  unset IFS

  if [ "${#octets[@]}" -ne 4 ]; then
    return 1
  fi

  local o
  for o in "${octets[@]}"; do
    case "$o" in
      ''|*[!0-9]*) return 1 ;;
    esac
    # Reject leading zeros ("01", "00") but allow a bare "0".
    if [ "${#o}" -gt 1 ] && [ "${o#0}" != "$o" ]; then
      return 1
    fi
    if [ "$o" -gt 255 ]; then
      return 1
    fi
  done

  local n0="${octets[0]}"
  local n1="${octets[1]}"
  local n2="${octets[2]}"
  local n3="${octets[3]}"

  # Build the 32-bit value as a decimal integer. Bash arithmetic is 64-bit on
  # every platform we care about, so this stays exact.
  local value=$(( (n0 << 24) | (n1 << 16) | (n2 << 8) | n3 ))

  # A contiguous mask satisfies ~value == (2^(32-prefix) - 1). Equivalently,
  # value + (value ^ (value - 1)) == 2^32 - 1 for the low-bit trick, but the
  # clearest check is: the low bits below the highest set bit must all be set.
  #
  # Handle the all-zero mask (prefix 0) explicitly, since the usual
  # "value & (value + 1)" test treats 0 as a special case.
  if [ "$value" -eq 0 ]; then
    printf '%s\n' 0
    return 0
  fi

  # value + 1 must be a power of two exactly when value is a contiguous run of
  # low-order 1 bits... but our mask is a contiguous run of HIGH-order 1 bits.
  # Invert: the complement (~value within 32 bits) is a run of low-order 1 bits.
  local inv=$(( (~value) & 0xFFFFFFFF ))
  if [ $(( inv & (inv + 1) )) -ne 0 ]; then
    return 1
  fi

  # Count the number of set bits in the mask. Because the mask is contiguous,
  # that count is exactly the prefix length.
  local count=0
  local i
  for i in 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31; do
    if [ $(( (value >> i) & 1 )) -eq 1 ]; then
      count=$((count + 1))
    fi
  done

  printf '%s\n' "$count"
  return 0
}

# Convert a CIDR prefix length into dotted-decimal mask notation.
#
# Prints the mask on stdout and returns 0 on success. Returns 1 if the prefix
# is not an integer in 0..32.
subnet_mask_validator_cidr_to_mask() {
  local prefix="$1"

  case "$prefix" in
    ''|*[!0-9]*) return 1 ;;
  esac
  if [ "${#prefix}" -gt 1 ] && [ "${prefix#0}" != "$prefix" ]; then
    return 1
  fi
  if [ "$prefix" -gt 32 ]; then
    return 1
  fi

  # Build the mask as a 32-bit integer. A prefix of 0 means 0x00000000; a
  # prefix of 32 means 0xFFFFFFFF. Guard the shift by 32 because bash's <<
  # is undefined for shift counts >= the word size on some builds.
  local value
  if [ "$prefix" -eq 0 ]; then
    value=0
  else
    value=$(( (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF ))
  fi

  local n0=$(( (value >> 24) & 0xFF ))
  local n1=$(( (value >> 16) & 0xFF ))
  local n2=$(( (value >> 8) & 0xFF ))
  local n3=$(( value & 0xFF ))

  printf '%s.%s.%s.%s\n' "$n0" "$n1" "$n2" "$n3"
  return 0
}

# Validate a dotted-decimal mask. Prints "valid" or "invalid" on stdout.
#
# Always returns 0; this is a predicate for humans and scripts that only want
# the verdict, not an exit status. Use subnet_mask_validator_mask_to_cidr for
# a status-code interface.
subnet_mask_validator_validate() {
  if subnet_mask_validator_mask_to_cidr "$1" >/dev/null 2>&1; then
    printf '%s\n' valid
  else
    printf '%s\n' invalid
  fi
  return 0
}

# Convenience: convert a CIDR suffix (e.g. "192.168.1.0/24") into the address
# and prefix. Prints "<address> <prefix>" on stdout, returns 1 on malformed
# input. The address itself is not range-checked here; this function only
# splits and validates the prefix.
subnet_mask_validator_split_cidr() {
  local cidr="$1"
  local addr="${cidr%%/*}"
  local prefix="${cidr##*/}"

  if [ "$addr" = "$cidr" ] || [ -z "$prefix" ]; then
    return 1
  fi

  case "$prefix" in
    ''|*[!0-9]*) return 1 ;;
  esac
  if [ "${#prefix}" -gt 1 ] && [ "${prefix#0}" != "$prefix" ]; then
    return 1
  fi
  if [ "$prefix" -gt 32 ]; then
    return 1
  fi

  printf '%s %s\n' "$addr" "$prefix"
  return 0
}
