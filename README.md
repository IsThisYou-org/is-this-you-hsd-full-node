# is-this-you-hsd-full-node

A read-only Alpine container for a Handshake full node.

`hsd` is **not** stored in this repo. The image downloads a pinned release from [handshake-org/hsd](https://github.com/handshake-org/hsd) and builds it.

The image also runs:

- `rd_bit_proxy` on port 53. It splits queries by the RD bit.
- `dig`, built from [mini-dig](https://github.com/james-stevens/mini-dig)
- a daily cron job that sometimes runs `hsd-rpc compacttree`

Licence: MIT.

## What is pinned

| Pin | Value |
| --- | --- |
| hsd tag | `v8.0.0` |
| hsd commit | `9f013c1cb7f92edf94db69fbd69daf34adf655fb` |
| hsd tag archive sha256 | `1de0ebbbac6ca35d62353227176c7377203a82efbc27fdf08ad23dedb481ee28` |
| mini-dig commit | `ca29a0233b2be785a0f69e2de9e7e05dc6db4380` |
| mini-dig archive sha256 | `986b001268b4ca33b24aa554dd9f7eca54fd06e8f8b0e970358c001d684bd0c9` |

`v8.0.0` is the latest stable release. Master is a development version (`8.99.0`). It is not used.

The pin is [`hsd-pin`](hsd-pin). `./dkmk` and CI pass it as `HSD_TAG`, `HSD_COMMIT`, and `HSD_TARBALL_SHA256`, so that build checks the sha256 and checks the tag archive matches that commit.

`HSD_TAG` is required. Its Dockerfile default is `v8.0.0`, the same tag as the pin. `HSD_COMMIT` and `HSD_TARBALL_SHA256` default to empty. An empty value skips that check. A skipped check is recorded as `unverified` in `/usr/local/hsd/UPSTREAM`.

`MINI_DIG_COMMIT` and `MINI_DIG_SHA256` default to the mini-dig pin in the Dockerfile. The build checks that archive hash.

## Ports

| Port | Role |
| --- | --- |
| 53/udp and 53/tcp | `rd_bit_proxy` |
| 5349/udp and 5349/tcp | hsd authoritative DNS (`RD=0`) |
| 5350/udp and 5350/tcp | hsd resolver (`RD=1`) |
| 12038/tcp | hsd peer port |
| 12037/tcp | hsd HTTP API. Localhost only. Not published by `dkrun`. |

`dig +norec` means `RD=0`. `dig +rec` means `RD=1`. `RD=1` is the default for this `dig` when you pass `@server`.

## Data

The root filesystem is read-only. `/run` and `/tmp` point at `/dev/shm`.

Persistent data is the `/opt/data` volume.

| Path | Use |
| --- | --- |
| `/opt/data/hsd` | chain data |
| `/opt/data/logs/messages` | syslog, unless you set a syslog env var |

The first start has to sync the chain. On one machine that took about 48 hours and about 80 GB. After `hsd-rpc compacttree`, disk use dropped to about 43 GB.

## Build

`build.txt` is created at build time. It is gitignored. Do not commit it.

```sh
./dkmk
```

That writes `build.txt`, then builds the pinned release and checks its commit and archive hash.

A clean rebuild:

```sh
./dkmk --no-cache
```

`docker build` on its own uses the Dockerfile defaults. The default tag is built, and the commit and hash checks are skipped.

`npm ci` compiles bcrypto, bdb, goosig, and unbound. The image keeps each module's compiled addon and removes the rest of that module's node-gyp build directory. A `.node` file stays when its parent directory is not named `obj.target`.

| Module | Kept file |
| --- | --- |
| bcrypto | `node_modules/bcrypto/build/Release/bcrypto.node` |
| bdb | `node_modules/bdb/build/Release/leveldown.node` |
| goosig | `node_modules/goosig/build/Release/goosig.node` |
| unbound | `node_modules/unbound/build/Release/node_unbound.node` |

## Build another release

Pass `HSD_TAG`. That is the only build arg you need to change:

```sh
./dkmk --build-arg HSD_TAG=vX.Y.Z
```

The same flag works with `docker build`. Create `build.txt` first. The Dockerfile copies it.

```sh
date +%Y%m%d.%H%M > build.txt
docker build --build-arg HSD_TAG=vX.Y.Z -t is-this-you-hsd-full-node .
```

The commit and archive checks are skipped, because those values belong to the pin. `/usr/local/hsd/UPSTREAM` records `unverified` for each skipped check. The image still checks that `package.json` has the tag with the leading `v` removed (`vX.Y.Z` expects version `X.Y.Z`).

To check a different release, pass its commit and tag-archive sha256 as well:

```sh
./dkmk \
  --build-arg HSD_TAG=vX.Y.Z \
  --build-arg HSD_COMMIT=<commit> \
  --build-arg HSD_TARBALL_SHA256=<sha256>
```

If you set any of those three, `./dkmk` forwards only the values you passed. Leave `HSD_COMMIT` or `HSD_TARBALL_SHA256` empty to skip that check.

## Run

`./dkrun` is the local wrapper. It publishes DNS on `192.168.1.145` and mounts `/opt/data/handshake-full-node`.

Give the container a writable `/opt/data` volume and some shared memory. Port 53 needs to bind as root, then the proxy drops to `daemon`.

```sh
docker run -d --name hsd \
  --read-only \
  --shm-size=256m \
  -v hsd-data:/opt/data \
  -p 53:53/udp -p 53:53/tcp \
  -p 5349:5349/udp -p 5350:5350/udp \
  -p 12038:12038 \
  is-this-you-hsd-full-node
```

`./dktst` is `./dkrun` with a shell instead of init.

## Environment

| Variable | Effect |
| --- | --- |
| `SYSLOG_SERVER` | `<host[:port]>`. Forward syslog. Checked first. |
| `SYSLOG_STDOUT` | Set to `Y` to write syslog to stdout. |
| `HSD_LOG_LEVEL` | hsd log level. Default `info`. |
| `HSD_ADDITIONAL_PARAMS` | Extra `hsd` arguments. |

If neither syslog variable is set, logs go to `/opt/data/logs/messages`.

`HSD_ADDITIONAL_PARAMS` **replaces** the default `--no-sig0 --no-wallet`. If you still want those, put them in the value yourself.

v8.0.0 needs `--chain-migrate=4 --wallet-migrate=7` the first time an older chain is opened. `start_hsd` always passes them.

## Processes

busybox init is PID 1. `inittab` respawns one script per service. Each script ends with `exec`.

| Script | Runs |
| --- | --- |
| `start_syslog` | `syslogd` |
| `start_hsd` | `hsd` as user `hsd`, via `su-exec` |
| `start_rd_bit_proxy` | port 53 proxy |
| `start_cron` | `crond` |

A failed start runs `sleep` with a distinct number so you can see it in `ps`.

| Sleep | Meaning |
| --- | --- |
| 1001 | hsd could not start |
| 1002 | `rd_bit_proxy` binary is missing |
| 1003 | log directory could not be created |

Cron runs `cron_job` at 03:00, 04:00, and 05:00 UTC. The job runs `hsd-rpc compacttree` about 1 time in 100, so about once a month.

## dig

The image builds `dig` from [mini-dig](https://github.com/james-stevens/mini-dig). The builder downloads the pinned commit archive, checks the sha256, compiles with Alpine's `gcc` and `make`, and installs `/usr/local/bin/dig`.

```sh
dig -s 1.1.1.1 example.com A
dig @127.0.0.1 +norec .
```

## Bump hsd

1. Pick a stable release tag from [hsd releases](https://github.com/handshake-org/hsd/releases). Skip release candidates.
2. Note the commit the tag points at.
3. Download the GitHub tag archive and take its sha256:

```sh
curl -fsSL -o hsd.tar.gz \
  https://github.com/handshake-org/hsd/archive/refs/tags/vX.Y.Z.tar.gz
sha256sum hsd.tar.gz
```

4. Put the tag, commit, and sha256 in [`hsd-pin`](hsd-pin).
5. Set `ARG HSD_TAG` in the Dockerfile to that same tag.
6. Update the table in this file.
7. If the release notes change the migrate numbers, edit `bin/start_hsd`.
8. Run `./dkmk --no-cache`.

No patches are applied. The owner's hsd patches are already in upstream.

## CI

GitHub Actions builds the pinned release, checks the binaries and the compiled native modules, and runs a live test. It also builds that same tag with no commit or hash, and checks that those two are recorded as `unverified`. It does not push to Docker Hub.

`push_to_docker` and `push_to_repo` are local publish scripts. CI does not run them.
