FROM ghcr.io/flipstone/primport:v0.1.0.0@sha256:ec80b351fc89eafe6f9be54bfd6420a6bc194a1a3068ee4ae22c6baa7f3e6118 AS primport

# Docker Hardened Images node (Community tier). Pinned to an exact node
# version plus digest; Dependabot bumps both together. Pulling requires
# `docker login dhi.io` (Docker Hub credentials).
FROM dhi.io/node:26.15.1-2-debian13-dev@sha256:556eb9e431a38e749fe1a7110883bcd1eede3346f9b707e6d8aa11e2b97df6f6

LABEL org.opencontainers.image.source="https://github.com/flipstone/purescript-tools"

# The DHI base sets en_US.UTF-8; keep the C.UTF-8 locale the previous
# image had so downstream builds see no change.
ENV LANG="C.UTF-8" LANGUAGE="C.UTF-8" LC_ALL="C.UTF-8"

# DEBIAN_FRONTEND=noninteractive is baked into the DHI base as a persistent
# ENV; restore it if this ever moves off DHI.
#
# The trailing ldconfig is the same workaround haskell-tools carries: the
# DHI base ships without /etc/ld.so.cache and apt does not regenerate it,
# so anything probing libraries via `ldconfig -p` would see an empty cache.
RUN apt-get update \
    && apt-get install -qq -y --no-install-recommends \
        ca-certificates curl git openssh-client \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    && ldconfig

RUN mkdir -p ~/.ssh/ && ssh-keyscan -t ed25519 github.com >> ~/.ssh/known_hosts

# The toolchain -- including the npm version itself -- is declared in
# package.json and locked in package-lock.json, so Dependabot tracks every
# tool the same way it tracks the base image. It is installed as an ordinary
# project under /opt and its .bin directory put first on PATH; the pinned npm
# therefore shadows the one bundled with node.
WORKDIR /opt/purescript-tools
COPY package.json package-lock.json .npmrc ./
RUN npm ci --omit=dev --no-audit --no-fund \
    && npm cache clean --force
ENV PATH="/opt/purescript-tools/node_modules/.bin:$PATH"

# The image tag embeds the PureScript version, which scripts/build-image.sh
# reads from package.json and passes in here. Refuse to build an image whose
# installed compiler disagrees with the version its tag will claim.
ARG PURS_VERSION
RUN test -n "$PURS_VERSION" \
    && test "$(purs --version)" = "$PURS_VERSION" \
    || { echo "purs --version is '$(purs --version)' but PURS_VERSION is '$PURS_VERSION'"; exit 1; }

COPY --from=primport /opt/primport/primport /usr/local/bin/primport
# Fails the build if the base image ever drops libgmp.
RUN primport --version

WORKDIR /
