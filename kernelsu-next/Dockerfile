# SPDX-License-Identifier: MIT
# FogOS DroidSpaces builder image for the OPTIONAL KernelSU-Next variant.
# Same validated base (Ubuntu 22.04, OpenSSL 3.0.2) and dependencies as the
# project-root ../Dockerfile; duplicated here so the kernelsu-next/ tree is
# self-contained. Keep the package list in sync with ../Dockerfile.
FROM ubuntu:22.04

ARG UID=1000
ARG GID=1000

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      build-essential \
      ca-certificates \
      bc \
      flex \
      bison \
      libssl-dev \
      libelf-dev \
      openssl \
      python3 \
      python3-dev \
      git \
      rsync \
      cpio \
      xz-utils \
      zstd \
      lz4 \
      kmod \
      perl \
      libncurses-dev \
      m4 \
      binutils-aarch64-linux-gnu \
 && rm -rf /var/lib/apt/lists/*

# Non-root builder user. UID/GID are overridable at build time to match the host caller;
# with rootless Podman, also use the project-root compose.podman.yaml override (keep-id).
RUN groupadd --force --gid "${GID}" builder \
 && useradd --uid "${UID}" --gid builder --create-home --shell /bin/bash builder || true

USER builder
WORKDIR /workspace
CMD ["sleep", "infinity"]
