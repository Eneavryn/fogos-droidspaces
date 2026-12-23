# Compatibility summary (measured on validated builds, 2026-12)

Reference: actual stock modules from LineageOS 24.0-20261219-nightly-fogos
(60 modules, 4,292 recorded import CRCs; stock == local baseline build on
4,292/4,292). Detailed evidence is summarized here; full per-symbol lists
from the development workspace are not redistributed.

| Kernel | Exported symbols | CRCs changed vs stock | Stock modules compatible |
|---|---|---|---|
| Stock baseline (local rebuild) | 14,237 | — (reference) | 60/60 |
| Core DroidSpaces (+kABI patches) | 14,238 | 0 | 60/60 |
| Extended | 14,284 | 0 | 60/60 |
| **Sweet Spot** (Extended + FHANDLE + FW_LOADER_COMPRESS) | 14,284 | **0** | **60/60** |
| Final (Sweet Spot + CGROUP_PIDS + nftables) | 14,342 | 4,429 | 0/60 (900 mismatched imports) |

Feature isolation measured separately: FHANDLE/FW-compress alone = 0 changes;
`CGROUP_PIDS` alone = 4,433 changed; nftables set alone = 2,717 changed;
combined effect exactly additive (no interaction symbols).

Validation levels: Sweet Spot/Extended/Final are compiled and CRC-audited.
The core-modified lineage was reported booting on device (Dec 2026);
Sweet Spot boot test is still outstanding.
