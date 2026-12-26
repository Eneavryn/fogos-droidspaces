# SPDX-License-Identifier: MIT
# FogOS DroidSpaces builder image.
# Reproduces the validated local builder environment (Ubuntu 22.04, OpenSSL 3.0.2)
# without embedding the Clang toolchain or any kernel source: both are mounted
# or provisioned into caches at run time (see compose.yaml / scripts/provision-toolchain.sh).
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
      curl \
      e2fsprogs \
      erofs-utils \
      p7zip-full \
 && rm -rf /var/lib/apt/lists/*

# Non-root builder user. UID/GID are overridable at build time to match the host caller;
# with rootless Podman, also use the compose.podman.yaml override (userns keep-id).
RUN groupadd --force --gid "${GID}" builder \
 && useradd --uid "${UID}" --gid builder --create-home --shell /bin/bash builder || true

USER builder
WORKDIR /workspace
CMD ["sleep", "infinity"]
