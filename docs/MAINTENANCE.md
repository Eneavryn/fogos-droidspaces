# Maintaining FogOS DroidSpaces across LineageOS updates

1. Follow LineageOS Moto G34 (fogos) releases; obtain the new kernel source
   and record its exact commit (update `manifests/upstream-versions.yml`).
2. Check patch applicability: `scripts/apply-patches.sh` against the new tree.
   The kABI patch contexts are in `sched.h`/`user.h`; re-adapt if reserves moved.
3. Apply fragments in the established order (core → extended → standard)
   via `scripts/configure.sh`; resolve any new Kconfig dependency changes.
4. Build in the Compose builder (`docs/CONTAINER.md`).
5. Extract the **new release's actual stock modules** from its OTA package
   (payload → `vendor.img` `/lib/modules`, plus `vendor_boot` ramdisk copies).
6. Run the `__versions` CRC audit (`scripts/audit-stock-modules.py`) of those
   modules against the new build, and `scripts/abi-compare.py` against the
   previous validated build. A standard-profile update must show 0 changed CRCs
   among symbols the stock modules import.
7. Only then package (stock ramdisk + new Image), APatch-patch last, flash
   `boot` only, and run the DroidSpaces requirements check + container smoke
   tests (userns, NAT/IPv6, Docker-in-Alpine legacy backend, limits, overlay).
8. Keep the previous candidate's `Image`, `Module.symvers`, and resolved
   `.config` until the new one is boot-tested.

Known platform limits to re-check each cycle: WALT keeps `CFS_BANDWIDTH`
unavailable; idmapped mounts need kernel 5.12+; systemd ≥260 may need
DroidSpaces' backports on 5.4 kernels.
