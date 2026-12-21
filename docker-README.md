# is-this-you-hsd-full-node

Read-only Alpine 3.24 image for a Handshake full node.

`hsd` v8.0.0 is the default. It is downloaded from upstream at build time and is not stored in the git repo. A build with this repo's `./dkmk` also checks the pinned commit and sha256. The image keeps the compiled bcrypto, bdb, goosig, and unbound addons and omits the rest of each node-gyp build directory. `dig` is built from pinned [mini-dig](https://github.com/james-stevens/mini-dig).

Full notes: <https://github.com/IsThisYou-org/is-this-you-hsd-full-node>

## Quick start

Mount a volume on `/opt/data`. The chain lives in `/opt/data/hsd`. The first sync is large (tens of GB).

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

## Another release

Build a different hsd tag with one build arg. Create `build.txt` first. The Dockerfile copies it. Pass `HSD_COMMIT` or `HSD_TARBALL_SHA256` as well when you want that check. Otherwise it is skipped.

```sh
date +%Y%m%d.%H%M > build.txt
docker build --build-arg HSD_TAG=vX.Y.Z -t is-this-you-hsd-full-node .
```

## Ports

| Port | Role |
| --- | --- |
| 53 | Proxy. `RD=0` goes to port 5349. `RD=1` goes to port 5350. |
| 5349 | Authoritative Handshake DNS |
| 5350 | Handshake resolver |
| 12038 | hsd peers |

## Environment

| Variable | Effect |
| --- | --- |
| `SYSLOG_SERVER` | Forward syslog to `<host[:port]>`. |
| `SYSLOG_STDOUT` | `Y` writes syslog to stdout. |
| `HSD_LOG_LEVEL` | Default `info`. |
| `HSD_ADDITIONAL_PARAMS` | Replaces the default `--no-sig0 --no-wallet`. |

Logs otherwise go to `/opt/data/logs/messages`.

`hsd` runs as user `hsd`. The proxy binds port 53, then drops to `daemon`.
