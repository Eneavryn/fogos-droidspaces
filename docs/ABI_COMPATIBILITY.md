# ABI compatibility — methodology and measured results

Compatibility here means: the stock LineageOS modules (built against the
stock kernel) load on the custom kernel under `CONFIG_MODVERSIONS=y`.
A module loads iff for **every** symbol it imports, the candidate kernel's
`Module.symvers` CRC equals the CRC recorded in the module's own
`__versions` section. Two traps, both learned the hard way:

1. **`module_layout` is invisible to `nm --undefined-only`** but present in
   every module's `__versions`. Proxies based on undefined-symbol lists
   undercount breakage (an early analysis said 55/60 modules break with the
   final config; the authoritative count is 60/60).
2. **Vermagic equality proves nothing**: with MODVERSIONS, `same_magic()`
   in this kernel skips the release token, so `-dirty` suffixes don't
   matter — only CRCs do. Always audit recorded CRCs
   (`scripts/audit-stock-modules.py`).

## Measured results (actual OTA modules, 4,292 recorded imports)

Stock modules match our locally built baseline on 4,292/4,292 CRCs,
validating the reference. Against candidates:

| Candidate | Changed CRCs vs baseline | Stock modules compatible |
|---|---|---|
| Core (6 options + kABI patches) | 0 | 60/60 |
| Extended | 0 | 60/60 |
| **Sweet Spot** (Extended + FHANDLE + FW_LOADER_COMPRESS) | **0** | **60/60** |
| Final (sweet spot + CGROUP_PIDS + nftables) | 4,429 | 0/60 (900 mismatched imports) |

Feature isolation (each measured by building, not by inspection alone):
FHANDLE + firmware compression: 0 changed. `CGROUP_PIDS` alone: 4,433
changed, 55/60 broken by proxy count (60/60 by `module_layout`).
nftables set alone: 2,717 changed, 47/60 broken. Combined effect is
exactly additive (0 interaction symbols beyond the union).

Mechanisms: `CGROUP_PIDS` grows `CGROUP_SUBSYS_COUNT`, resizing
`css_set`/`cgroup` subsys arrays; nf_tables reshapes net-namespace types.
Both propagate into thousands of genksyms CRCs. No KABI padding patch
exists for either (unlike SYSVIPC/POSIX_MQUEUE, which this project patches
into existing `ANDROID_KABI_RESERVE` slots).

**Rule:** never enable an option whose CRC impact hasn't been measured
with a build + `scripts/abi-compare.py` + `scripts/audit-stock-modules.py`
run against the actual stock modules of the target LineageOS release.
