# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.2] - 2026-07-03

### Summary

- Security release for CVE-2026-111497 (Node.js Brotli decoder out-of-bounds write, HIGH). Node.js is pinned to v24.24.0, which carries that patch.
- Runtime versions aligned to the current releases (Node.js 24.24.0, Bun 1.4.5), the `helper` binary switched from a build-time compile to a Gitea package registry download, and `uv` made reachable on `PATH`. Completed on 2026-12-11
- Hardening pass on the entrypoint, the compose file and the build context. Verified end to end both against a real OricommJS_v2 project mounted at `/app` and against the bundled dummy server. Completed on 2026-12-11

### Added

- Upgrade bun.js version to 1.3.14 and nodejs version 24.18.0. Completed on 2026-07-03
- Add `lsiown` script instead downloand from linuxserver.io due to github not found issue. Completed on 2026-07-09
- Upgrade nodejs version to 24.22.1 and bun.js version to 1.4.3. Completed on 2026-10-22
- Upgrade nodejs version to 24.24.0 and bun.js version to 1.4.5. Both download assets verified reachable before pinning. Completed on 2026-12-11
- New `.env` variables `ARG3` (helper binary version), `HELPER_BASE_URL`, `GITEA_USER` and `GITEA_PASS`. `build.sh` validates all four, derives `GITEA_CRED`, and passes the credential to Docker as the `gitea_cred` build secret. Completed on 2026-12-11
- New `.dockerignore` keeps `.env`, `.git`, the docs and the host-only scripts out of the build context, so the registry credential is never handed to the builder. The context dropped to a few hundred bytes. Completed on 2026-12-11
- `pnpm` installed globally next to `npm` and `bun`, pinned at v12.29.0 through the `PNPM_VERSION` build arg and verified with `pnpm --version` at build time. Corepack ships with Node 24 but is deprecated and fetches on first use, so the global install keeps the image self-contained. Completed on 2026-12-11

### Changed

- `helper` is now downloaded from the Gitea package registry (`${HELPER_BASE_URL}/${ARG3}/helper_oricommjs-linux-x64`) instead of being compiled from `scripts/install_module.js` with `bun build` at image build time. Completed on 2026-12-11
- `docker-compose.yml` passes `HELPER_BASE_URL` / `HELPER_VERSION` build args and declares the `gitea_cred` build secret, so the compose build path keeps working. Completed on 2026-12-11
- `nodebun-build` gained `profiles: ["build"]`, so `docker compose up -d` starts only `nodebun_deploy` instead of also standing up the build service. Plain `docker compose build` now builds nothing — use `./build.sh` or `docker compose --profile build build`. Completed on 2026-12-11
- `Dockerfile` copies `docker-entrypoint.sh` and `scripts/` after the `npm install -g`, helper download and directory setup layers, so editing a script no longer invalidates that install layer. Completed on 2026-12-11
- The duplicated `--linker hoisted` is gone from both `bun install` invocations, and the trailing whitespace after the line-continuation backslash on the `catatonit` package line is stripped. Neither changed the built image — Docker normalises both — but the second one only worked by parser leniency. Completed on 2026-12-11
- `scripts/app.py` now honours `PORT` like `scripts/app.js` already did, and `PORT` is documented in the runtime variable table. Both dummy servers default to 3001. Completed on 2026-12-11
- `docker-entrypoint.sh` installs project dependencies with `pnpm install --node-linker=hoisted --no-lockfile` instead of `bun install --linker hoisted --no-save --no-lockfile`. The flags were chosen by measurement rather than by analogy: `--node-linker=hoisted` reproduced bun's flattened layout exactly (same root entry count, same hoisted position for engine dependencies), `--no-lockfile` keeps `pnpm-lock.yaml` out of the mounted project, and `--no-save` was dropped because pnpm never rewrites `package.json` during install — confirmed by comparing the file before and after. pnpm reads the `workspaces` field of `package.json`, so projects need no `pnpm-workspace.yaml`. `bun` remains on `PATH` for `INTERPRETER=bun`. Completed on 2026-12-11
- The build-script policy is unchanged from bun's: the project's own lifecycle scripts run and dependency build scripts are blocked. Verified with a local `file:` dependency carrying a `postinstall` hook — bun ran the project's script and blocked the dependency's, and pnpm's default does the same. `--ignore-scripts` was rejected because it also stops the project's own scripts, and `--config.dangerouslyAllowAllBuilds=true` was rejected because it would run dependency scripts and weaken the posture bun had. Completed on 2026-12-11

### Deprecated

### Removed

- `scripts/install_module.js` removed from the repository — the helper source is maintained separately and published to Gitea as a pre-built binary. Completed on 2026-12-11

### Fixed

- `uv` and `uvx` were installed to `/root/.local/bin`, which is not on `PATH` for the entrypoint or for non-login shells, so `PYVENV=YES` could not run `uv venv` / `uv pip install`. Binaries are now moved to `/usr/local/bin` and verified with `uv --version` / `uvx --version` at build time. Completed on 2026-12-11
- The `uv` installer also appends `. "$HOME/.local/bin/env"` to `/root/.profile` and `/root/.bashrc`, and the same layer then deletes that directory, so every login shell reported `/root/.local/bin/env: No such file or directory`. Both lines are now stripped. Completed on 2026-12-11
- `docker-entrypoint.sh` declared `#!/bin/sh` but uses bash-only syntax (`source`, `[[ ... ]]`), which fails under dash on Ubuntu. Shebang changed to `#!/bin/bash`. Completed on 2026-12-11
- Default `/scripts/app.js` used `Bun.serve()`, so it died with `Bun is not defined` whenever `INTERPRETER=node` — which is the `docker-compose.yml` default. Rewritten on `node:http`, which both `node` and `bun` run; the port now honours `PORT` and still defaults to 3001. Completed on 2026-12-11
- `docker-entrypoint.sh` passed the bare `${script}` name to the runtime, but `working_dir` is `/app`, so the documented `/scripts` fallback could never run: a container with no project mounted died with `Cannot find module '/app/app.js'` and crash-looped. The resolved `${PRJDIR}/${script}` path is now passed. Completed on 2026-12-11
- An unset `SYNO` expanded `if $SYNO` into an empty command, which bash reports as success, so the Synology `helper --proc=install` branch ran by default and a normal deployment never reached `bun install`. The value is now normalised up front and only `true` / `1` / `yes` select that branch. Completed on 2026-12-11
- A failing `useradd` was swallowed by an `&&` chain — for instance a `PUID` already held by another user — and the container carried on as the wrong user with `/home/$USER_NAME` never created. The entrypoint now names the collision and exits 1. Completed on 2026-12-11
- `MAIN_APP` was documented in the README and present in `docker-compose.yml`, but `docker-entrypoint.sh` never read it: the entry script stayed hardcoded to `app.js` / `app.py`, so a deployment naming its own entry point ran the wrong script, or the bundled dummy server, with nothing reported. `MAIN_APP` now selects the script, and one that names a missing file is a hard error rather than a silent fallback to the dummy server. Completed on 2026-12-11
- The entrypoint defaulted `PUID` / `PGID` to 911, which is the uid the image gives its own `bunadmin`, so any deployment setting `USER_NAME` without `PUID` was guaranteed to collide. `README.md` and `docker-compose.yml` both document 1000; the default now matches. Completed on 2026-12-11
- `INTERPRETER=python`, exactly as the README's Python usage scenario prescribes, could never start: Ubuntu 24.04 ships `python3` but no `python`, so the entrypoint's `exec python …` died with `python: command not found` and exit 127. Added `python-is-python3` to the image. Completed on 2026-12-11
- Making that `useradd` failure fatal exposed the restart case: a restarted container keeps its own `/etc/passwd`, so `useradd` failed with "user already exists" and the entrypoint exited, crash-looping under `restart: unless-stopped`. An existing user is now reused and only its gid/uid realigned. Completed on 2026-12-11
- The `init-project-config done!` message was wrapped in full-width quotes (`“ ”`), which bash passed through as literal characters. Replaced with straight quotes. Completed on 2026-12-11
- The `chown` of the installed `node_modules` was chained behind the installer with `&&`, so any non-zero installer exit left the directory owned by root and unreachable for the host user. pnpm makes this reachable: it exits non-zero whenever it blocks a dependency build script, which is exactly the case a project with native dependencies hits. The `chown` now runs unconditionally, guarded only by the directory existing, and the entrypoint prints a `NOTE:` naming `allowBuilds` when pnpm reports blocked scripts. Completed on 2026-12-11

### Security

- CVE-2026-111497 - Node.js Brotli decoder out-of-bounds write permits remote code execution (HIGH). Affects Node.js 26.x, 24.x and 22.x; fixed for the 24.x line in Node.js v24.22.1 (2026-10-21). `.env.example` sets `TAG=24.24.0`, so images built from the previous `24.18.0` tag must be rebuilt — the patch is in the Node.js binary and cannot be applied by restarting a running container.
- Exposure is runtime-level: no code in this repo calls the Brotli decoder, so the risk comes from the application mounted at `/app` and its dependencies, for example `zlib.brotliDecompress*` or an outbound request that negotiates `accept-encoding: br` and decompresses an untrusted response.
- Node.js v24.22.1 also carries the other October 2026 fixes (CVE-2026-105481, CVE-2026-105482, CVE-2026-105483, CVE-2026-106069, CVE-2026-106073, CVE-2026-106074) and dependency updates: c-ares 1.34.9, ca-cert (NSS 3.131.1), OpenSSL 3.5.9, Undici 7.30.1. Bun is not covered by this advisory; the bump to 1.4.3 is a routine version upgrade.

[1.0.2]: https://github.com/wkloh76/docker-noblenos6-nodebunpy/releases/tag/1.0.2

## [1.0.1] - 2025-10-03

### Summary

- Design ubuntu docker images as root only which will able deploy the project in `NodeJS` , `BunJS` or `Python3` design.

### Added

- Upgrade bun.js version to 1.2.23 and nodejs version 24.9.0. Completed on 2025-10-03
- Upgrade bun.js version to 1.3.1 and nodejs version 24.11.0. Completed on 2025-11-05
- Upgrade bun.js version to 1.3.9 and nodejs version 24.13.1. Completed on 2026-02-11
- Add `node-gyp prebuild-install electron-builder @electron/rebuild @electron/packager` modules to global to allow direct call from application. Completed on 2026-02-11

### Changed

### Deprecated

### Removed

- Remove s6 overlay from Dockerfile. Completed on 2025-10-03

### Fixed

### Security

[1.0.1]: https://github.com/wkloh76/docker-noblenos6-nodebunpy/releases/tag/1.0.1

## [1.0.0] - 2025-08-19

### Summary

- Design ubuntu docker images as root which will able deploy the project in `NodeJS` , `BunJS` or `Python3` design.

### Added

- First commit. Completed on 2025-08-19
- Implement pure docker-entrypoint method manage service execution. Completed on 2025-09-11

### Changed

### Deprecated

### Removed

- Remove s6-overlay code. Completed on 2025-09-11

### Fixed

- Fix the environment variable PYVENV no declare. Completed on 2025-08-20

### Security

[1.0.0]: https://github.com/wkloh76/docker-noblenos6-nodebunpy/releases/tag/1.0.0
