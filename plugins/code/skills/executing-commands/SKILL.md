---
name: executing-commands
description: >
    REQUIRED: Execute this skill before running ANY project command (composer, php, artisan, go, npm/pnpm/yarn,
    node, a linter or test runner, docker, …) in any stack — PHP, Go, Node or another. It decides how each command
    runs: a project task, the Taskfile's Compose wrapper, Docker Compose, a pinned `docker run`, or (last resort) the
    host. It maps the Specs task names to the project's own equivalents, and its stack references cover the PHP
    service and Specsnl images, the Go toolchain and the Node package manager. Do not run a package manager or
    language toolchain directly on the host while a container route exists.
---

# Repository Execution Rules

These rules hold for every stack. Read the reference of each stack the project has, next to this file:

| Stack | Read when                  | Reference                                | Adds                                                                                                    |
|-------|----------------------------|------------------------------------------|---------------------------------------------------------------------------------------------------------|
| PHP   | there is a `composer.json` | [references/php.md](references/php.md)   | the `php` service, the Specsnl PHP images, `fixuid`, Composer credentials, the Laravel template's tasks |
| Go    | there is a `go.mod`        | [references/go.md](references/go.md)     | the Go template's tasks and services, the `golang` image, the Go caches, the toolchain                  |
| Node  | there is a `package.json`  | [references/node.md](references/node.md) | npm, pnpm or yarn detection, where Node runs, the command map                                           |

A project can combine stacks (e.g. a Go service with a `package.json`). Apply the reference of the stack each command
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
  references). Only use another service when the user or the command explicitly asks for it. Add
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

- PHP: `specsnl/specs-laravel-project` (see `references/php.md`).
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
  only when the project has none (PHP and Go: their references; Node: the `node` image whose major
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

The stack references add their cache volume, mount point and environment. Never print credentials: pass a credential that only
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
