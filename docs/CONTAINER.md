# Container build environment

Ubuntu 22.04 (OpenSSL 3.0.2) with the kernel build dependencies, defined by
`Dockerfile` + `compose.yaml`. The same files work with Docker Compose and
Podman Compose; Podman additionally needs the small override file
`compose.podman.yaml` (keep-id user mapping) so bind-mounted files keep your
host UID/GID.

## Lifecycle

```bash
cp .env.example .env   # set UID/GID and KERNEL_SRC to your kernel checkout

# Docker:
docker compose up -d --build
docker compose exec builder bash

# Podman:
podman compose -f compose.yaml -f compose.podman.yaml up -d --build
podman compose -f compose.yaml -f compose.podman.yaml exec builder bash

docker compose down    # add -f compose.podman.yaml for Podman; keeps volumes
```

`compose down` (without `-v`) stops the container but preserves the
`clang-cache` volume and your bind-mounted source/output directories.

## Volumes and mounts

| Mount | Purpose |
|---|---|
| `./` → `/workspace` | this repository (scripts, configs, patches) |
| `$KERNEL_SRC` → `/src/kernel` | your LineageOS kernel checkout (never committed here) |
| `$BUILD_OUT` → `/src/out` | build outputs (gitignored) |
| `clang-cache` volume → `/opt/clang-r596125` | provisioned Clang toolchain, persists across restarts |

## Toolchain provisioning

Clang is **not** baked into the image. Inside the builder, once:

```bash
./scripts/provision-toolchain.sh
```

It sparse-clones `clang-r596125` from
`android.googlesource.com/platform/prebuilts/clang/host/linux-x86`
(branch `main-kernel`, pinned commit `5e4b54aee3d36418fdcd9b2e3e86eca62a30f36c`)
into the volume and verifies the LLVM commit (`de03d430…`, clang 22.0.2).
Re-running it is a no-op. The volume survives `compose down` (without `-v`).

## Tested behaviour (2026-12-23; end-to-end retest 2026-12-25)

Podman 6.2.1 + podman-compose 1.6.0: image build, `up -d`, `exec bash`,
toolchain provisioning (pinned commit checked out, version verified),
configure run against a real kernel checkout, ownership of outputs
(host UID/GID preserved via keep-id), `down`/`up` persistence without
re-download — all passed.

End-to-end (2026-12-25): with the official Dec 19 `boot.img` supplied at
`input/boot.img`, a single `./start.sh` run inside the builder cloned the
pinned kernel, auto-detected its commit from the image banner, built the
Standard profile cleanly, and repacked `output/fogos-boot.img` —
independently verified (kernel section byte-identical to the built
`Image`, ramdisk byte-identical to stock, size = boot partition).

Docker: not installed on the development host, so the Docker path is
**untested** — `compose.yaml` intentionally uses only portable Compose
fields (no engine-specific extensions in the base file). Please report issues.

Known quirk found during testing: some Compose providers do not recreate
the container when only the image changes — use `--force-recreate` after
editing the Dockerfile if exec sessions show stale contents.
