# subnet-mask-validator

Validate IPv4 subnet masks and convert between CIDR prefix length and dotted-decimal notation, in pure Bash.

## Usage

```bash
. ./subnet_mask_validator.sh

subnet_mask_validator_mask_to_cidr 255.255.255.0
# 24

subnet_mask_validator_cidr_to_mask 26
# 255.255.255.192

subnet_mask_validator_validate 255.0.255.0
# invalid

subnet_mask_validator_split_cidr 192.168.1.0/24
# 192.168.1.0 24
```

Each function prints its result on stdout. The conversion and split functions return a non-zero exit status on malformed input; `subnet_mask_validator_validate` always returns 0 and prints `valid` or `invalid`.

## Why this exists

Shell scripts that configure interfaces, firewalls, or routes routinely need to turn a mask into a prefix length or vice versa, and there is no coreutils tool that does it. The usual workaround is to shell out to `ipcalc` or `python -c`, which drags in a dependency that may not exist on the target host. This library does the arithmetic with Bash builtins and integer arithmetic, so it runs anywhere Bash does.

The trade-off is that it only handles IPv4. IPv6 prefix handling is a different problem (no dotted-decimal masks, no 32-bit integer arithmetic) and trying to cover both in one small library would make neither correct.

## The awkward edge

A mask is only valid if its set bits are contiguous: `255.255.255.0` is a mask, `255.0.255.0` is not. That distinction is why `subnet_mask_validator_validate` exists separately from a plain dotted-decimal parser. Prefix `0` (`0.0.0.0`) and prefix `32` (`255.255.255.255`) are both accepted, since a default route and a host route are real configurations.

Octets with leading zeros are rejected (`255.255.255.01` is invalid), because a leading zero is ambiguous with octal notation and silently parsing it as decimal is a known source of bugs.

## API

- `subnet_mask_validator_mask_to_cidr MASK` — prints the prefix length `0`–`32`, or returns 1.
- `subnet_mask_validator_cidr_to_mask PREFIX` — prints the dotted-decimal mask, or returns 1.
- `subnet_mask_validator_validate MASK` — prints `valid` or `invalid`; always returns 0.
- `subnet_mask_validator_split_cidr CIDR` — prints `<address> <prefix>` for input like `10.0.0.0/8`, or returns 1. The address portion is split but not range-checked.

## Tests

```bash
bash test_subnet_mask_validator.sh
```

No dependencies beyond Bash and coreutils.
