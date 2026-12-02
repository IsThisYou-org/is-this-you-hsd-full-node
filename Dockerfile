# Handshake full node. hsd is fetched from upstream at build time.
# It is not stored in this repository.
#
# Pin (edit all three together when you bump hsd):
#   HSD_TAG            release tag
#   HSD_COMMIT         commit that tag points at
#   HSD_TARBALL_SHA256 sha256 of the GitHub tag archive
FROM alpine:3.24 AS builder

ARG HSD_TAG=v8.0.0
ARG HSD_COMMIT=9f013c1cb7f92edf94db69fbd69daf34adf655fb
ARG HSD_TARBALL_SHA256=1de0ebbbac6ca35d62353227176c7377203a82efbc27fdf08ad23dedb481ee28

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

# Check the tag archive, then check it is the same tree as HSD_COMMIT.
RUN set -eu \
    && curl -fsSL -o hsd-tag.tar.gz \
        "https://github.com/handshake-org/hsd/archive/refs/tags/${HSD_TAG}.tar.gz" \
    && echo "${HSD_TARBALL_SHA256}  hsd-tag.tar.gz" | sha256sum -c - \
    && curl -fsSL -o hsd-commit.tar.gz \
        "https://github.com/handshake-org/hsd/archive/${HSD_COMMIT}.tar.gz" \
    && mkdir -p check \
    && tar -xzf hsd-tag.tar.gz -C check \
    && tar -xzf hsd-commit.tar.gz -C check \
    && tag_dir="$(find check -mindepth 1 -maxdepth 1 -type d -name 'hsd-8*' | head -n 1)" \
    && commit_dir="$(find check -mindepth 1 -maxdepth 1 -type d -name "hsd-${HSD_COMMIT}*" | head -n 1)" \
    && test -n "${tag_dir}" \
    && test -n "${commit_dir}" \
    && diff -rq "${tag_dir}" "${commit_dir}" \
    && mv "${tag_dir}" /src/hsd \
    && rm -rf check hsd-tag.tar.gz hsd-commit.tar.gz \
    && grep -q '"version": "8.0.0"' /src/hsd/package.json \
    && printf 'tag=%s\ncommit=%s\nsha256=%s\n' \
        "${HSD_TAG}" "${HSD_COMMIT}" "${HSD_TARBALL_SHA256}" > /src/hsd/UPSTREAM

WORKDIR /src/hsd
RUN npm ci --omit=dev \
    && chmod 755 bin/*

WORKDIR /src
COPY compat /src/compat
COPY rd_bit_proxy /src/rd_bit_proxy
RUN cd /src/rd_bit_proxy \
    && make clean \
    && make ALL CFLAGS="-O2 -Wall -Wextra -Wshadow -pedantic -Wno-variadic-macros -Wnull-dereference -Wformat=2 -Wno-format-y2k -I/src/compat" \
    && strip -p rd_bit_proxy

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
