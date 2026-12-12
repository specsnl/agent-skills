---
name: executing-commands
description: >
    REQUIRED: Execute this skill before running ANY project command (a package manager, a language toolchain, a
    linter or test runner, docker, …) in any stack — PHP, Go, Node or another. It decides how each command runs: a
    project task, the Taskfile's Compose wrapper, Docker Compose, a pinned `docker run`, or (last resort) the host. It
    also detects the project's Node package manager and maps the Specs task names to the project's own equivalents.
    PHP projects add the `php:executing-commands` skill on top of this one.
---

# Repository Execution Rules

These rules hold for every stack. Stack specifics live in their own section or skill:

| Stack | Where                                                  | Adds                                                                    |
|-------|--------------------------------------------------------|-------------------------------------------------------------------------|
| PHP   | the `php:executing-commands` skill of the `php` plugin | the `php` service, the Specsnl PHP images, `fixuid`, Composer auth      |
| Go    | [Go](#go) below                                        | the `go-builder` service, the `golang` image, the Go caches, toolchains |
| Node  | [Node package manager](#node-package-manager) below    | npm, pnpm or yarn detection and the command map                         |

A project can combine stacks (e.g. a Go service with a `package.json`). Apply the section of the stack each command
belongs to.

## Execution Model

Resolve every project command through the tiers below. Use the **first tier that applies**, and say which tier you
used.

| Tier | Route                          | Applies when                                                        | Command                                                     |
|------|--------------------------------|---------------------------------------------------------------------|-------------------------------------------------------------|
| 1    | A specific task                | `task --list` has a task for the intent                             | `task <ns>:<name>`                                          |
| 2    | The Taskfile's Compose wrapper | The Taskfile has a `dc:run:*` (or similar) wildcard task            | `task dc:run:<service> -- <cmd>`                            |
| 3    | Docker Compose directly        | The project has Compose files, but no Taskfile or no `dc:*` wrapper | `docker compose --file … run --rm --user … <service> <cmd>` |
| 4    | Plain `docker run`             | The project has no Compose setup (and no scaffold was added)        | `docker run --rm … <pinned image> <cmd>`                    |
| 5    | The host                       | Tiers 1–4 are all impossible (e.g. Docker is not available)         | `<cmd>`, after the checks in tier 5                         |

No tier ends in "stop": every branch has a way to carry on (the `autonomous-execution` convention of the `code`
plugin). Whenever tiers 2–5 were needed, suggest adding a proper task for the command in the result.

`docker` and `docker compose` are only run through tiers 3 and 4, with the flags described there. Commands only
run on the host under the tier 5 rules.

### Tier 1 — a specific task

```shell
task --list
task <ns>:<name>
```

`task --list` is the source of truth for any project: Specs projects, older projects with different task names,
and third-party projects with their own Taskfile (`Taskfile.yml`, `Taskfile.yaml`, `Taskfile.dist.yml`, …). Only
use tasks it shows. Taskfiles can **flatten** an included file, so its tasks have no namespace (e.g. `tidy` and
`lint` instead of `go:tidy`). The task names other skills mention are the Specs templates'; when the project lacks
one, find its equivalent (see [Specs task names and project equivalents](#specs-task-names-and-project-equivalents)).
Prefer creating or extending a task over working around a missing one.

Never run a task that deletes untracked or ignored files (e.g. a `cleanup` task that runs `git clean`) as a
stand-in for "reset": read what a task does before using it for an intent its name only suggests.

### Tier 2 — the Taskfile's Compose wrapper

```shell
task dc:run:<service> -- <command>
```

Prefer this over raw Compose: the wrapper carries the project's `--file` set (e.g. `compose.yml` +
`compose.mounts.yml` + `compose.ports.yml`), the UID/GID mapping (`FIXUID`/`FIXGID`), its profiles and any
preparation (e.g. creating the cache directories in a shared volume). Use an exec wrapper (e.g.
`dc:exec:<service>`) instead when the project has one and the service is running.

### Tier 3 — Docker Compose directly

When there is no Taskfile, or it has no `dc:*` wrapper:

- **Compose files:** use all of the project's Compose files — find them with `git ls-files`, matching
  `compose.yml`, `compose.*.yml`, `docker-compose.yml` and `docker-compose.*.yml` (plus `.yaml`), and pass each
  with `--file`. Leave out files that clearly target another environment (e.g. `compose.ci.yml`,
  `compose.prod.yml`) unless the command is for that environment. `docker compose --file … config --services`
  shows which services the set defines; add `--profile '*'` (or `COMPOSE_PROFILES='*'`) to include the services
  behind a profile.
- **Service:** the stack's service (the `php` service in PHP projects, `go-builder` in Go projects, see the stack
  sections). Only use another service when the user or the command explicitly asks for it. Add
  `--profile <name>` when that service sits behind a profile.
- **Preparation:** when the Compose files have a one-off preparation service (e.g. `volume-init`, which creates the
  cache directories in a shared volume and hands them to the host user), run it first: `run --rm volume-init`.
- **Run or exec:** `exec` when the service is up (`docker compose --file … ps --services --status running`),
  otherwise `run --rm`:

```shell
FIXUID="$(id -u)" FIXGID="$(id -g)" docker compose --file compose.yml --file compose.mounts.yml \
    run --rm --user "$(id -u):$(id -g)" <service> <command>
```

Export `FIXUID`/`FIXGID` (as above) when the Compose files reference them.

#### No Taskfile and no Compose setup: offer a scaffold

Before falling through to tiers 4–5, offer to scaffold a Taskfile and a Compose file — but only ask when someone
can answer (see the `autonomous-execution` skill of the `code` plugin): an interactive session with a question tool
available, and not a headless (`claude -p`), CI, scheduled or background run. Without an answer, or when the user
declines, don't scaffold: continue with tier 4 and include the scaffold suggestion in the result. Only write the
scaffold after the user agreed to it.

The scaffold is a Taskfile with tasks for the common commands of the stack, each running through Docker, and a
Compose file with the services those tasks need. Use the Specs template of the stack as the reference shape:

- PHP: `specsnl/specs-laravel-project` (see `php:executing-commands`).
- Go: [`specsnl/specs-go-cli-template`](https://github.com/specsnl/specs-go-cli-template) — the `dc` taskfile
  (`compose`, `volume:init`, `run:*`) and the `go-builder`, `golangci-lint` and `volume-init` services.

For every stack:

- Put the new services in a `compose.yml`.
- If the project already has a Compose file, add the services to it only when that clearly can't break the
  current setup. If that can't be determined, create a separate `compose.taskfile.yml` and pass it with `--file`
  from the Taskfile's `dc` task, so the existing setup is left untouched.
- Run the services as the host user (`user: ${FIXUID:-1000}:${FIXGID:-1000}`) and keep the tool caches in a named
  volume.
- Pin the images to a specific version, chosen as in tier 4.

### Tier 4 — plain `docker run`

When the project has no Compose setup (and no scaffold was added):

- **Image:** prefer the image the project already uses for the same or an equivalent job — look in Dockerfiles,
  CI workflows (e.g. a `golang:1.27-trixie` or `node:24` job image) and docs. Fall back to the stack's default image
  only when the project has none (PHP: `php:executing-commands`; Go: [Go](#go); Node: the `node` image whose major
  matches `.nvmrc` / `.node-version` / `engines.node`).
- **Pull on demand:** `docker pull` a missing image without asking first, and mention which image and tag you
  pulled.
- **Always pin a specific version, never `latest`.** Use the tag the project already uses, or the latest stable tag
  of the matching flavour.
- **Runtime version:** compare the image's runtime (`node --version`, `go version`, …) with the project's pin
  (`.nvmrc` / `engines.node`, the `go` directive in `go.mod`, …), and warn on a mismatch rather than silently using
  a different major.

The generic invocation:

```shell
docker run --rm \
    --volume "$PWD":/src --workdir /src \
    --user "$(id -u):$(id -g)" --env HOME=/tmp \
    <image>:<version> <command>
```

The stack sections add their cache volume and environment. Never print credentials: pass a credential that only
exists as a variable on the host through by name (`--env NAME`), so its value never shows up in a command line or
output.

Limits: no database or other services are reachable. Use this tier for standalone tooling only: package managers,
linters, static analysis, unit tests without a DB. Skip the steps that need services and list them in the result.

### Tier 5 — the host (last resort)

Only when tiers 1–4 are all impossible (e.g. Docker isn't available):

- First check that the tool runs on the host at all (`command -v <tool>`, its version output), and that its
  version matches the project's requirements (the PHP platform in `composer.json`, the `go` directive in `go.mod`,
  `engines.node`). If it can't run, skip the step that needs it, carry on with the rest of the work, and list the
  skipped step in the result.
- Before running anything, say clearly that the command will run **locally on the host**. Recommend adding a
  dedicated image or service (and a task) for the operation.

### When `task` is not installed

- **There is a Taskfile:** read the definition of the task that would have run (in the Taskfile and the files it
  includes) and run the same underlying command through tier 3: the same Compose files, service, profiles, flags,
  preparation and UID/GID mapping. Recommend installing `task` in the result (`brew install go-task/tap/go-task` on
  macOS).
- **There is no Taskfile:** go straight to tier 3 (or the scaffold offer).

## Specs task names and project equivalents

Task names in the skills and commands of these plugins (`task checkall`, `task md:checkstyle`, `task up`,
`task tidy`, …) are the names of the Specs templates. Each names an intent — "run the full check suite", "lint the
markdown" — with the Specs task as the preferred, concrete example. The templates differ per stack (e.g. the
markdown lint is `md:checkstyle` in the Laravel template and `md:check` in the Go template). When the project
doesn't have that task, look for its equivalent in this order:

1. `task --list`: the same intent under a different name (e.g. `lint:md`, `test`, `check`).
2. The stack's own script runner: composer scripts (`composer run-script --list`), the `scripts` of
   `package.json`.
3. Other task runners: `Makefile` targets, `justfile` recipes.
4. The CI workflows (`.github/workflows/*.yml`): the steps that run the check in CI.
5. The tool itself (`vendor/bin/<tool>`, a `node_modules/.bin` binary, `go tool <tool>`, `go vet`, …).

Run whatever you find through the [Execution Model](#execution-model) tiers: a composer script or a `go` command
still runs in a container, not on the host.

**When no equivalent exists:** skip that step and say so in the report. Don't introduce a new tool or config just
to satisfy the step (e.g. don't add markdownlint to a project that doesn't lint markdown). Offering to add a task
for it is fine.

**Generated text** — commit messages, PR bodies, reports — names the command that actually ran, not the Specs task
name.

## Services that aren't running

A command that needs running services (a database, a queue) fails when they are down. When the Taskfile has an
`up` task, run `task up` and retry the original command. Without an `up` task, start the services through tier 3
(`docker compose --file … up --detach`). To check which services are running, use `task ps` (or
`docker compose --file … ps`).

Projects whose Compose services all sit behind a profile (e.g. the Go template's tool services) have nothing to
start: their services are one-off `run --rm` containers.

## Node package manager

Projects can use npm, pnpm or yarn. Detect the package manager (`<pm>`) once, and use it for every frontend
command — never assume npm. Skills and commands that write `<pm>` refer to this section.

### Detection

1. **`packageManager` in `package.json`** (`pnpm@10.x`, `yarn@4.x`, `npm@11.x`). This is authoritative, and
   corepack enforces it in images that ship corepack (e.g. the Specsnl PHP image that contains Node.js).
2. **The lockfile:**
    - `pnpm-lock.yaml` → pnpm
    - `yarn.lock` → yarn: berry (v2+) when there is a `.yarnrc.yml` or `__metadata` in `yarn.lock`, otherwise
      classic
    - `package-lock.json` / `npm-shrinkwrap.json` → npm
3. **No signal:** npm.

**Conflicting signals** (several lockfiles, or a lockfile that doesn't match `packageManager`): carry on with the
strongest signal — `packageManager` first; otherwise the package manager the CI workflows install with (`npm ci`,
`pnpm install`, `yarn install`, or the `cache:` value of `actions/setup-node`); otherwise the most recently changed
lockfile (`git log -1 --format=%cI -- <lockfile>`). The Taskfile's package manager namespace (`npm:*`, `pnpm:*`
or `yarn:*`) is no signal on its own here: when it doesn't match, the tasks are the stray part. Record the conflict
and the choice in the result, and suggest removing the stray lockfile.

**Bun** (`bun.lock` / `bun.lockb`, or `packageManager: bun@…`) is not supported yet: skip the frontend steps and
report that the project uses Bun.

### Where Node runs

In PHP projects, `php:executing-commands` decides where Node commands run (the `php` service when its image has
Node.js). In other projects they run in a `node` service when the Compose files have one (as in the Go template),
otherwise in a `node` image in tier 4.

### Command map

| Intent               | npm            | pnpm                             | yarn classic                     | yarn berry                         |
|----------------------|----------------|----------------------------------|----------------------------------|------------------------------------|
| install (CI, frozen) | `npm ci`       | `pnpm install --frozen-lockfile` | `yarn install --frozen-lockfile` | `yarn install --immutable`         |
| in-range update      | `npm update`   | `pnpm update`                    | `yarn upgrade`                   | `yarn up -R '**'`                  |
| audit                | `npm audit`    | `pnpm audit`                     | `yarn audit`                     | `yarn npm audit --all --recursive` |
| outdated             | `npm outdated` | `pnpm outdated`                  | `yarn outdated`                  | none (only `upgrade-interactive`)  |
| run script           | `npm run <s>`  | `pnpm run <s>`                   | `yarn run <s>`                   | `yarn run <s>`                     |
| one-off binary       | `npx <bin>`    | `pnpm dlx <bin>`                 | `npx <bin>`                      | `yarn dlx <bin>`                   |

`yarn up -R '**'` re-resolves every dependency within its existing range without touching `package.json`; a
single `'*'` misses scoped packages.

### Taskfile interplay

The frontend tasks are named after the package manager they run: `npm:*` tasks run npm, and a pnpm or yarn project
has `pnpm:*` or `yarn:*` tasks instead. Skills and commands write them as `<pm>:*`.

1. Use the namespace that matches `<pm>` (e.g. `task pnpm:install`, `task yarn:script:build`).
2. When the Taskfile only has another manager's namespace (e.g. `npm:*` tasks in a pnpm project), don't use it — it
   would run the wrong package manager. Run the `<pm>` command through the Compose wrapper (tier 2) instead, e.g.
   `task dc:run:php -- pnpm install --frozen-lockfile`, and suggest in the result that the tasks follow the
   project's package manager.
3. Without any package manager namespace, use the same tier 2 route.

## Go

A Go project has a `go.mod` (and possibly a `go.work` with several modules).

### Specs Go template

Specs Go projects follow [`specsnl/specs-go-cli-template`](https://github.com/specsnl/specs-go-cli-template):

- The Taskfile flattens its `go` and `lint` taskfiles, so the tasks are `tidy`, `tidy:check`, `test`, `build`,
  `lint`, `lint:fix`, `fmt` and `checkall`, next to `dc:*`, `md:*` (`md:check`, `md:fix`), `release:*` (`check`,
  `dry-run`) and optionally `docs:*` and `image:*`.
- Every tool runs in a Compose service behind a profile: `go-builder` (profile `build`), `goreleaser` (`build`),
  `golangci-lint` and `hadolint` (`lint`), `node` (`markdown`) and `hugo` (`docs`). `volume-init` prepares the
  shared `cache` volume (`/cache/go-build`, `/cache/go-mod`, `/cache/golangci-lint`, `/cache/npm`).
- `task dc:run:<service> -- <command>` runs any command in a service; it runs `volume-init` first and passes the
  host user.

So a Go command without a task runs as `task dc:run:go-builder -- go <args>`.

### Service and image

- **Tier 3 service:** `go-builder`, or the service that builds or uses a `golang` image. Add its profile
  (`--profile build` in the template), run `volume-init` first when it exists, and keep the service's `GOCACHE` /
  `GOMODCACHE` environment.
- **A service built from the Dockerfile** (e.g. `go-builder` with `build.target: builder-download`): rebuild it after
  the Dockerfile's `golang` image or `go.mod` changed (`task dc:build`, or
  `docker compose --profile '*' build --pull go-builder`), otherwise the old toolchain keeps running.
- **Tier 4 image:** `golang:<version>-<flavour>`: the version from the `go` directive in `go.mod` (or a newer
  patch of it), the flavour the project uses elsewhere (e.g. `-trixie`), otherwise the Debian flavour of the latest
  stable image. Keep the Go caches in a named volume:

```shell
docker run --rm --user root --volume specs-go-cache:/cache busybox:<version> \
    sh -c "mkdir -p /cache/go-build /cache/go-mod && chown -R $(id -u):$(id -g) /cache"
docker run --rm \
    --volume "$PWD":/src --workdir /src \
    --user "$(id -u):$(id -g)" --env HOME=/tmp \
    --volume specs-go-cache:/cache --env GOCACHE=/cache/go-build --env GOMODCACHE=/cache/go-mod \
    golang:<version>-<flavour> go <args>
```

### Toolchain

The official `golang` images set `GOTOOLCHAIN=local`: a `go` directive newer than the image's Go fails with
"go.mod requires go >= …". Don't work around that by switching `GOTOOLCHAIN` for project commands; run the command
in an image that is at least the `go` directive, and report that the project's pinned image lags behind `go.mod`.
Tools that pin their own Go (e.g. the `goreleaser` service) may set `GOTOOLCHAIN=auto` themselves; leave that as
the project has it.
