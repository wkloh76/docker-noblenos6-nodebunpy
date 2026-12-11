# Docker Deploy Noble NodeBunPy

![Static Badge](https://img.shields.io/badge/License-Mulan_PSL_v2-_)
![Static Badge](https://img.shields.io/badge/NodeJS-V24.24.0-_)
![Static Badge](https://img.shields.io/badge/BunJS-V1.4.5-_)
![Static Badge](https://img.shields.io/badge/ElectronJS-V42.4.1-_)
![Static Badge](https://img.shields.io/badge/Python3-Latest-__?style=flat)
![Static Badge](https://img.shields.io/badge/OS-Ubunut_24.04-_?style=flat)

## Overview

A multi-runtime Docker image designed to deploy projects built with **Node.js**, **Bun**, or **Python 3** under root access. The image uses a Ubuntu 24.04 base to support Electron deb packaging with `electron-builder`, and manages services via `docker-entrypoint.sh` instead of s6-overlay.

The primary framework supported is **OricommJS** / **OricommJS_v2**, which renders HTML statements to the browser. Other frameworks may work with minor `docker-compose.yml` adjustments.

## Features

- **Multi-runtime**: Switch between Node.js, Bun, and Python 3 via environment variables
- **Root access**: Designed for deployments requiring root privileges
- **No s6-overlay**: Uses a pure `docker-entrypoint.sh` approach for service management
- **Electron support**: Ubuntu base enables `electron-builder` deb package creation
- **uv**: Fast Python package manager installed to `/usr/local/bin`, used for virtualenv and dependency installs
- **pnpm**: The dependency installer the entrypoint uses, installed globally next to `npm` and `bun` and pinned by the `PNPM_VERSION` build arg (default `12.29.0`)
- **Prebuilt helper**: The `helper` binary is downloaded from the Gitea package registry instead of being compiled from source at build time
- **Combined build & deploy**: `docker-compose.yml` handles both image building and container deployment. The build service is behind the `build` profile, so `docker compose up -d` starts only the deploy container

## Stack

| Component      | Version      |
|----------------|--------------|
| Node.js        | v24.24.0     |
| Bun            | v1.4.5       |
| Electron       | v42.4.1      |
| Python 3       | Latest       |
| uv             | Latest       |
| pnpm           | v12.29.0     |
| Base OS        | Ubuntu 24.04 |

## Quick Start

```bash
# 1. Copy environment file, then set ARG3, HELPER_BASE_URL, GITEA_USER and GITEA_PASS
cp .env.example .env

# 2. Build the image — versions and registry credentials are read from .env
./build.sh

# 3. Deploy the container
docker compose up -d
```

The build service sits behind the `build` profile, so `docker compose up -d` starts only
`nodebun_deploy`, and plain `docker compose build` builds nothing. The compose equivalent of
`build.sh` is `docker compose --profile build build`; the helper download needs the registry
credential as a build secret, so export it first:

```bash
export GITEA_CRED="${GITEA_USER}:${GITEA_PASS}"   # from .env
docker compose --profile build build
```

## Environment Variables

### Build Arguments (`.env`)

| Variable | Description                          | Example         |
|----------|--------------------------------------|-----------------|
| `IMG`    | Image name                           | `noblenos6-nodebunpy-deploy` |
| `TAG`    | Node.js version                      | `24.24.0`       |
| `ARG1`   | Bun version                          | `1.4.5`         |
| `ARG3`   | Helper binary version (Gitea package registry) | `1.0.0` |
| `HELPER_BASE_URL` | Gitea package registry URL serving the helper binary | `http://vsrnd.synology.me:3000/api/packages/2rd_system_agent/generic/helper_oricommjs` |
| `GITEA_USER` | Gitea account for that registry    | —               |
| `GITEA_PASS` | Gitea password or token            | —               |

`build.sh` fails fast when `ARG3`, `HELPER_BASE_URL`, `GITEA_USER` or `GITEA_PASS` is missing, then
derives `GITEA_CRED="${GITEA_USER}:${GITEA_PASS}"` and hands it to Docker as the `gitea_cred` build
secret. The credential is mounted only for the download step, so it never ends up in an image layer.

### Runtime Environment Variables

| Variable       | Description                                    | Default            |
|----------------|------------------------------------------------|--------------------|
| `PUID`         | User ID                                        | `1000`             |
| `PGID`         | Group ID                                       | `1000`             |
| `TZ`           | Timezone                                       | `Asia/Kuala_Lumpur`|
| `RUN_MODE`     | `debug` or `production`                        | `debug`            |
| `RUN_ENGINE`   | Runtime engine type                            | `webnodejs`        |
| `USER_NAME`    | Application user                               | `test`             |
| `USER_PASSWORD`| User password                                  | `test1234`         |
| `INTERPRETER`  | Runtime engine: `node`, `bun`, or `python`     | `node`             |
| `MAIN_APP`     | Entry script filename                          | `app.js`           |
| `PYVENV`       | Enable Python virtual environment (`YES`/`NO`) | Disabled           |
| `SYNO`         | Enable Synology-specific node_modules install  | Disabled           |
| `PORT`         | Listen port of the bundled dummy server (`scripts/app.js` / `scripts/app.py`) | `3001` |

## Usage Scenarios

### 1. Node.js (Default)

```yaml
nodebun-deploy:
  image: "${IMG}:${TAG}-${ARG1}"
  container_name: nodebun_deploy
  environment:
    - PUID=1000
    - PGID=1000
    - TZ=Asia/Kuala_Lumpur
    - RUN_MODE=debug
    - RUN_ENGINE=webnodejs
    - USER_PASSWORD=test1234
    - USER_NAME=test
  volumes:
    - ./testapp/app:/app
  working_dir: /app
  ports:
    - 9820-9821:3000-3001
  shm_size: "2gb"
  restart: unless-stopped
```

### 2. Bun Runtime

Add `INTERPRETER=bun` and set `PYVENV=NO`:

```yaml
    environment:
      - INTERPRETER=bun
      - PYVENV=NO
```

### 3. Python Runtime

Set `INTERPRETER=python`, specify `MAIN_APP`, and optionally enable virtual environment:

```yaml
    environment:
      - INTERPRETER=python
      - MAIN_APP=app.py
      - PYVENV=YES
```

Ensure your project has a `requirements.txt` file for Python package installation on first run.

## Entrypoint Behavior

`docker-entrypoint.sh` handles:

1. **User setup** — Creates or adjusts the application user with the specified `PUID`/`PGID`. A restarted container keeps its own `/etc/passwd`, so an existing user is reused and only its ids are realigned. A free name whose `PUID` is already taken by another user is a hard error (`exit 1`) instead of a silent continue
2. **Python venv** — If `PYVENV=YES`, creates a virtual environment and installs packages from `requirements.txt`
3. **Node modules** — Runs `pnpm install --node-linker=hoisted --no-lockfile` (or the Synology-specific `helper`) if `node_modules` is missing
4. **Script selection** — Chooses `app.js` or `app.py` based on the `INTERPRETER` setting. `MAIN_APP` overrides that choice
5. **Fallback** — If the target script is missing from `/app`, falls back to `/scripts/`. A `MAIN_APP` that names a missing file is skipped by this fallback and fails loudly instead

## Notes

- **Build depends on `.env`** — Copy `.env.example` to `.env` before building. Adjust the values as needed, and fill in `HELPER_BASE_URL`, `GITEA_USER` and `GITEA_PASS`.
- **Build via `./build.sh`** — It reads the versions and credentials from `.env`, passes them as build args, and supplies the registry credential as a build secret. `docker compose --profile build build` is the compose equivalent, if `GITEA_CRED` is exported first; plain `docker compose build` builds nothing because the build service is profile-gated.
- **`.dockerignore`** — Keeps `.env`, `.git`, the docs and the host-only scripts out of the build context, so the registry credential is never handed to the builder. A side effect is that editing `README.md` or `Changelog.md` no longer invalidates the build cache.
- **helper binary** — Downloaded from the Gitea package registry at build time (`${HELPER_BASE_URL}/${ARG3}/helper_oricommjs-linux-x64`). The helper source is maintained separately and published to Gitea as a pre-built binary, so it is not part of this repository.
- **uv** — Installed to `/usr/local/bin/uv` and `/usr/local/bin/uvx`, so `PYVENV=YES` can run `uv venv` / `uv pip install` from the entrypoint.
- **The entrypoint installs with `pnpm`** — `docker-entrypoint.sh` runs an installer only when `/app/node_modules` is missing and `/app/package.json` exists, and that installer is `pnpm install --node-linker=hoisted --no-lockfile`. `--node-linker=hoisted` reproduces the flattened layout the image used to get from `bun install --linker hoisted`; `--no-lockfile` keeps `pnpm-lock.yaml` out of the mounted project; `--no-save` was dropped because pnpm never rewrites `package.json` during install. pnpm reads the `workspaces` field of `package.json`, so no `pnpm-workspace.yaml` is required. `bun` stays on `PATH` for `INTERPRETER=bun`, it is just no longer the installer.
- **pnpm blocks dependency build scripts, and says so loudly** — like `bun`, the entrypoint leaves pnpm's default policy in place: the mounted project's own lifecycle scripts run, but a dependency's build scripts do not. pnpm then exits non-zero and prints `ERR_PNPM_IGNORED_BUILDS` naming the packages. That is a policy report, not a failed install — the packages are on disk and the app starts — and the entrypoint prints a `NOTE:` line explaining it. To let specific packages build, list them under `allowBuilds` in the project's `pnpm-workspace.yaml`. Deliberately *not* used: `--ignore-scripts` (it would also stop the project's own scripts from running) and `--config.dangerouslyAllowAllBuilds=true` (it would run dependency scripts, weakening the supply-chain posture `bun` had).
- **pnpm puts its content-addressable store inside the project when the mount is on another filesystem** — the container's `/root` and a host bind mount at `/app` are different devices, so hard-linking from the default store location is impossible and pnpm falls back to `/app/node_modules/.pnpm-store`. On a project with native dependencies that is hundreds of megabytes inside the mounted directory. It sits under `node_modules`, which projects normally gitignore. Pass `--store-dir <path>` to `pnpm_install` in `docker-entrypoint.sh` to keep it out of the mount.
- **Default scripts** — If no project code is mounted to `/app`, the container runs the default `app.js` or `app.py` from `/scripts/` based on `INTERPRETER`. Both listen on `PORT`, defaulting to 3001.
- **`python` is on `PATH`** — The image installs `python-is-python3`, so `INTERPRETER=python` resolves. Ubuntu 24.04 ships only `python3` otherwise, and the entrypoint would die with `python: command not found` (exit 127).
- **`RUN_ENGINE` must be a name the app knows** — The entrypoint passes it through as `--engine=<value>`. OricommJS_v2 only matches it against the keys of its `[general] engine` table (`webnodehonojs`, `webbunjs`, `deskelectronjs`, `appservicejs`); an unmatched value such as the compose default `webnodejs` loads no engine and serves nothing.
- **First run of an OricommJS app exits once** — its first-time setup writes `conf.toml` into the user's home directory and then calls `process.exit(1)`. With `restart: unless-stopped` the second start is the one that serves traffic, so a bare `docker run` looks like a failure on its first attempt.
- **Ubuntu base** — Required for `electron-builder` to produce `.deb` packages.

## Security

### CVE-2026-111497 — Node.js Brotli decoder out-of-bounds write (HIGH)

Node.js **v24.22.1** (2026-10-21) is the security release that fixes CVE-2026-111497, an
out-of-bounds write in Node.js core's Brotli decoder that permits remote code execution.
The flaw affects the 26.x, 24.x and 22.x release lines; the fix for the 24.x line is
v24.22.1. This image now pins **v24.24.0** (`TAG` in `.env.example`), the current 24.x
release, which carries that fix.

The exposure is runtime-level rather than in this repo's own code — nothing here calls
Brotli directly. The risk comes from the application mounted at `/app` and its
dependencies: any path that feeds untrusted data to the decoder is a target, such as
`zlib.brotliDecompress*` or an outbound `fetch`/HTTP request that negotiates
`accept-encoding: br` and decompresses the response. A malicious or compromised upstream
response can trigger the decoder and execute code inside the container, which runs as root.

The patch lives in the Node.js binary, so a container built from an older tag (for example
`24.18.0`) must be **rebuilt** — restarting it is not enough:

```bash
cp .env.example .env   # then set ARG3, HELPER_BASE_URL, GITEA_USER, GITEA_PASS
./build.sh
docker compose up -d
```

Bun is not covered by this advisory (the advisory covers Node.js core); it was bumped to
v1.4.5 alongside the Node.js upgrade. Node v24.22.1 and later also carry the other October
2026 security fixes and dependency updates (c-ares, ca-cert, OpenSSL, Undici).

## References

- [LinuxServer.io](https://github.com/linuxserver) — Base image templates and Docker best practices
- [FIGlet](https://labex.io/tutorials/linux-crafting-striking-terminal-text-with-figlet-272383) — Terminal banner generation
- [SSH Warning Banner](https://www.tecmint.com/ssh-warning-banner-linux/) — Custom MOTD configuration
- [Bash variable check](https://stackoverflow.com/questions/3601515/how-to-check-if-a-variable-is-set-in-bash)
- [Node.js October 2026 Security Releases](https://nodejs.org/en/blog/vulnerability/october-2026-security-releases) — CVE-2026-111497 advisory and fixed release lines
- [uv documentation](https://docs.astral.sh/uv/) — Python package manager used for the virtualenv and dependency installs
- [Docker build secrets](https://docs.docker.com/build/building/secrets/) — how the Gitea credential is passed to the helper download without landing in a layer
