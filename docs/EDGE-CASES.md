# Edge cases and build-environment traps

Hard-won details from the builds (2026-12). Kept separate so future builds
don't rediscover them. KernelSU-Next-specific traps (hook modes, manager
UAPI pairing, shallow-clone versioning, LKM-on-5.4 issues) live in
[`kernelsu-next/README.md`](../kernelsu-next/README.md).

## General build traps

- New scripts created by tooling may be committed mode 0644: invoke via
  `bash script.sh` or `chmod +x` before committing (git preserves the bit).
- `--no-install-recommends` apt installs can omit `ca-certificates`
  (git HTTPS then fails TLS verification) — include it explicitly.
- Podman Compose providers may not recreate a container when only the
  image changed: use `--force-recreate` after Dockerfile edits.
- Keep-id mapping (`userns_mode: keep-id:uid=…,gid=…`) is required on
  rootless Podman or bind-mounted outputs are owned by subuids on the host.
- Bind-mount *every* host path a container script touches, including
  sibling repositories: a public-repo fragment path that exists on the
  host but is not bind-mounted fails inside the container with a
  misleading "merge file does not exist" from `merge_config.sh`.
