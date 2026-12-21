# Handshake full node. hsd is fetched from upstream at build time.
# It is not stored in this repository.
#
# HSD_TAG is the release to build. It is required and defaults to v8.0.0.
# HSD_COMMIT and HSD_TARBALL_SHA256 are optional and default to empty.
# A set value is checked. An empty value skips that check.
#
# The pin for the release this repo ships is in hsd-pin.
# ./dkmk and CI pass those three values, so that build still checks both.
# Another release needs only the tag:
#
#   docker build --build-arg HSD_TAG=vX.Y.Z .
#
# dig is built from mini-dig. MINI_DIG_COMMIT is the pinned master commit.
# MINI_DIG_SHA256 is the sha256 of that commit archive.
FROM alpine:3.24 AS builder

ARG HSD_TAG=v8.0.0
ARG HSD_COMMIT=
ARG HSD_TARBALL_SHA256=
ARG MINI_DIG_COMMIT=ca29a0233b2be785a0f69e2de9e7e05dc6db4380
ARG MINI_DIG_SHA256=986b001268b4ca33b24aa554dd9f7eca54fd06e8f8b0e970358c001d684bd0c9

RUN apk add --no-cache \
        bash \
        ca-certificates \
        curl \
        findutils \
        g++ \
        gcc \
        gmp-dev \
        linux-headers \
        make \
        musl-dev \
        nodejs \
        npm \
        python3 \
        unbound-dev

WORKDIR /src

# Download the tag archive. Check the hash and the commit when those
# build args are set. Skipped checks are recorded as unverified.
RUN set -eu; \
    if [ -z "${HSD_TAG}" ]; then \
      echo "HSD_TAG is required" >&2; \
      exit 1; \
    fi; \
    curl -fsSL -o hsd-tag.tar.gz \
      "https://github.com/handshake-org/hsd/archive/refs/tags/${HSD_TAG}.tar.gz"; \
    if [ -n "${HSD_TARBALL_SHA256}" ]; then \
      echo "${HSD_TARBALL_SHA256}  hsd-tag.tar.gz" | sha256sum -c -; \
      sha_note=${HSD_TARBALL_SHA256}; \
    else \
      sha_note=unverified; \
    fi; \
    mkdir -p tag-src; \
    tar -xzf hsd-tag.tar.gz -C tag-src; \
    set -- tag-src/*/; \
    if [ "$#" -ne 1 ] || [ ! -d "$1" ]; then \
      echo "tag archive should contain one top-level directory" >&2; \
      exit 1; \
    fi; \
    tag_dir=${1%/}; \
    if [ -n "${HSD_COMMIT}" ]; then \
      curl -fsSL -o hsd-commit.tar.gz \
        "https://github.com/handshake-org/hsd/archive/${HSD_COMMIT}.tar.gz"; \
      mkdir -p commit-src; \
      tar -xzf hsd-commit.tar.gz -C commit-src; \
      set -- commit-src/*/; \
      if [ "$#" -ne 1 ] || [ ! -d "$1" ]; then \
        echo "commit archive should contain one top-level directory" >&2; \
        exit 1; \
      fi; \
      commit_dir=${1%/}; \
      diff -rq "${tag_dir}" "${commit_dir}"; \
      commit_note=${HSD_COMMIT}; \
    else \
      commit_note=unverified; \
    fi; \
    mv "${tag_dir}" /src/hsd; \
    rm -rf tag-src commit-src hsd-tag.tar.gz hsd-commit.tar.gz; \
    hsd_version=${HSD_TAG#v}; \
    node -e 'const p=require("/src/hsd/package.json"); if (p.version !== process.argv[1]) { console.error("expected package.json version " + process.argv[1] + ", found " + p.version); process.exit(1); }' "${hsd_version}"; \
    printf 'tag=%s\ncommit=%s\nsha256=%s\n' \
      "${HSD_TAG}" "${commit_note}" "${sha_note}" > /src/hsd/UPSTREAM

WORKDIR /src/hsd
RUN npm ci --omit=dev \
    && chmod 755 bin/*

# node-gyp leaves object files, static libraries, and makefiles in each
# module's build directory. A .node file stays unless its parent
# directory is named obj.target.
COPY scripts/clean-native-build.js /tmp/clean-native-build.js
RUN node /tmp/clean-native-build.js /src/hsd/node_modules \
    && rm -f /tmp/clean-native-build.js

WORKDIR /src
COPY compat /src/compat
COPY rd_bit_proxy /src/rd_bit_proxy
RUN cd /src/rd_bit_proxy \
    && make clean \
    && make ALL CFLAGS="-O2 -Wall -Wextra -Wshadow -pedantic -Wno-variadic-macros -Wnull-dereference -Wformat=2 -Wno-format-y2k -I/src/compat" \
    && strip -p rd_bit_proxy

# Download the pinned mini-dig commit archive, check the hash, and compile dig.
RUN set -eu; \
    curl -fsSL -o mini-dig.tar.gz \
      "https://github.com/james-stevens/mini-dig/archive/${MINI_DIG_COMMIT}.tar.gz"; \
    echo "${MINI_DIG_SHA256}  mini-dig.tar.gz" | sha256sum -c -; \
    mkdir -p mini-dig-src; \
    tar -xzf mini-dig.tar.gz -C mini-dig-src; \
    set -- mini-dig-src/*/; \
    if [ "$#" -ne 1 ] || [ ! -d "$1" ]; then \
      echo "mini-dig archive should contain one top-level directory" >&2; \
      exit 1; \
    fi; \
    mv "${1%/}" /src/mini-dig; \
    rm -rf mini-dig-src mini-dig.tar.gz; \
    cd /src/mini-dig; \
    make clean; \
    make ALL; \
    strip -p dig

FROM alpine:3.24

RUN apk add --no-cache nodejs su-exec \
    && rm -rf /run /tmp \
    && ln -s /dev/shm /run \
    && ln -s /dev/shm /tmp \
    && mkdir -p /usr/local/etc /opt/data \
    && addgroup -g 850 -S hsd \
    && adduser -u 850 -S -D -H -h /opt/data/hsd -G hsd -s /bin/sh hsd

# /usr/bin must come first. hsd ships bin/node, and that name would
# hide Alpine's node if this directory were first on PATH.
ENV PATH="/usr/bin:/usr/local/hsd/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/sbin:/bin" \
    HOME=/opt/data/hsd

COPY --from=builder /src/hsd/bin /usr/local/hsd/bin
COPY --from=builder /src/hsd/lib /usr/local/hsd/lib
COPY --from=builder /src/hsd/node_modules /usr/local/hsd/node_modules
COPY --from=builder /src/hsd/package.json /usr/local/hsd/package.json
COPY --from=builder /src/hsd/UPSTREAM /usr/local/hsd/UPSTREAM
COPY --from=builder /src/rd_bit_proxy/rd_bit_proxy /usr/local/bin/rd_bit_proxy
COPY --from=builder /src/mini-dig/dig /usr/local/bin/dig

COPY bin/ /usr/local/bin/
COPY inittab /etc/inittab
COPY root_cron /etc/crontabs/root
RUN chmod 755 /usr/local/bin/start_up /usr/local/bin/start_syslog \
        /usr/local/bin/start_hsd /usr/local/bin/start_rd_bit_proxy \
        /usr/local/bin/start_cron /usr/local/bin/start_shutdown \
        /usr/local/bin/cron_job /usr/local/bin/dig /usr/local/bin/rd_bit_proxy \
    && chmod 600 /etc/crontabs/root

VOLUME ["/opt/data"]
EXPOSE 53/tcp 53/udp 5349/tcp 5349/udp 5350/tcp 5350/udp 12038/tcp

COPY build.txt /usr/local/etc/build.txt
CMD ["/usr/local/bin/start_up"]
