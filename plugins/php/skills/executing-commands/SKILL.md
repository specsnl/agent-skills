---
name: executing-commands
description: >
    REQUIRED: Execute this skill before running ANY project commands in a PHP project (composer, npm/pnpm/yarn, php,
    artisan, docker, etc.). It is the PHP layer of the `code:executing-commands` skill, which decides how each
    command runs (a project task, the Taskfile's Compose wrapper, Docker Compose, a pinned `docker run`, or as a last
    resort the host) and detects the Node package manager. This skill adds the PHP specifics: the `php` service, the
    Specsnl PHP images, `fixuid`, Composer credentials and the Specs Laravel template's tasks. Do not run composer,
    the Node package manager, node or php directly on the host while a container route exists.
---

# Repository Execution Rules — PHP

Follow the `code:executing-commands` skill of the `code` plugin (`plugins/code/skills/executing-commands/SKILL.md`)
for everything that isn't PHP-specific: the tiers 1–5 of its Execution Model, the scaffold offer, "When `task` is
not installed", "Specs task names and project equivalents", the Node package manager detection and its command map.
This skill only adds what differs in PHP projects.

When the `code` plugin isn't installed, don't stop: use its tier order — a task from `task --list`, then
`task dc:run:php -- <command>`, then `docker compose --file … run --rm --user "$(id -u):$(id -g)" php <command>` with
all of the project's Compose files, then a pinned `docker run` (see
[Tier 4 with the Specsnl PHP images](#tier-4-with-the-specsnl-php-images)), and the host only as a last resort, after
checking the tool's version and saying it runs on the host. Detect the Node package manager from `packageManager` in
`package.json`, then the lock file (`pnpm-lock.yaml`, `yarn.lock`, `package-lock.json`), otherwise npm. Recommend
installing it in the result (`claude plugin install code@specs`).

## The `php` service

The stack's service for tiers 2 and 3 is `php` (in projects that use another name for the PHP service, such as
`app`, use that one): the service that builds `php/Dockerfile` or uses a `ghcr.io/specsnl/php*` image.

```shell
task dc:run:php -- <command>
```

All standard development commands — composer, php and artisan — run inside the `php` service. The Node package
manager runs there too when its image has Node.js (the Specsnl builder images do; `node --version` in the service
tells); otherwise in a `node` service when the Compose files have one, otherwise in a tier 4 image (below). Only use
another service if:

- the user explicitly instructs it, or
- the command explicitly references that service.

## Scaffold shape

When `code:executing-commands` offers a scaffold in a PHP project, use the `dc` / `dc:run:*` tasks and the
`php-exec` service of the Specs template (`specsnl/specs-laravel-project`) as the reference shape. Run the services
as `user: ${FIXUID:-1000}:${FIXGID:-1000}` with `entrypoint: ["fixuid", "-q"]` (Specsnl images), mount the project
at `/var/www` and a named volume at `/cache`.

## Tier 4 with the Specsnl PHP images

Prefer the image the project already uses for the job (e.g. a `php:8.3-cli` or `composer:2` job image in CI). Fall
back to the Specsnl images only when the project has none (see [Picking the PHP image](#picking-the-php-image)):

- PHP / Composer / PHP tools: `ghcr.io/specsnl/php<xy>/builder:<version>`
- Node / the Node package manager: `ghcr.io/specsnl/php<xy>/builder_nodejs:<version>` when that version still has
  a standalone Node.js target, otherwise `ghcr.io/specsnl/php<xy>/builder:<version>`, which then contains Node.js
  (see "Where Node.js lives" in the `php-images` skill of the `docker` plugin). Both have corepack, so pnpm and
  yarn follow the `packageManager` field.

For Specsnl images, pin the latest release tag of `specsnl/php<xy>`
(`gh api repos/specsnl/php<xy>/releases/latest --jq .tag_name`), never `latest`. The invocation:

```shell
docker run --rm \
    --volume "$PWD":/var/www --workdir /var/www \
    --user "$(id -u):$(id -g)" --entrypoint fixuid \
    --volume specs-tooling-cache:/cache \
    ghcr.io/specsnl/php85/builder:<version> -q <command>
```

- The images have no entrypoint of their own: `--entrypoint fixuid` + `-q` maps the container user to your
  UID/GID, so files written to the project stay yours.
- The named volume at `/cache` keeps the Composer, npm and corepack caches between runs.

For other images, use the same `--volume "$PWD":/var/www`, `--workdir /var/www` and `--user` flags, without the
`fixuid` entrypoint.

## Composer credentials

Composer picks up an `auth.json` in the project root through the mount. When the credentials only exist as a
`COMPOSER_AUTH` variable on the host, pass it through by name (`--env COMPOSER_AUTH`) so its value never shows up in
a command line or output. Never print credentials.

## Picking the PHP image

The `docker:php-images` skill describes the Specsnl image naming and how to find the supported PHP versions. To
choose `<xy>`:

1. Take the PHP constraint from `config.platform.php` in `composer.json`, otherwise `require.php` (and/or the
   `platform` of `composer.lock`).
2. Pick the newest **supported** Specsnl PHP image that satisfies it. The supported set follows the endoflife.date
   rule of the `docker:php-images` skill.
3. Without a `composer.json`, use the newest supported image.

## Task namespaces (Specs template)

The tasks below are those of the Specs template (`specsnl/specs-laravel-project`). The Taskfile of a Specs project
is split into namespaces that are included from `Taskfile.yml` (`.taskfiles/Taskfile.<ns>.yml`). The wildcard tasks
take the rest of the task name as their argument, and everything after `--` is forwarded to the underlying command:

| Task                                                   | Runs                                                                                                    |
|--------------------------------------------------------|---------------------------------------------------------------------------------------------------------|
| `task composer:script:<name>`                          | a composer script from `composer.json` (`checkall`, `checkstyle`, `checktype`, `test`, `rector-dry`, …) |
| `task composer:cmd:<name>`                             | a raw composer command (`outdated`, `audit`, `why`, …)                                                  |
| `task <pm>:script:<name>`                              | a script from `package.json` (`build`, `test:e2e`, …) — `<pm>` is `npm`, `pnpm` or `yarn`               |
| `task <pm>:cmd:<name>`                                 | a raw package manager command (`audit`, `outdated`, …)                                                  |
| `task md:checkstyle` / `md:fixstyle` / `md:fix-tables` | markdown lint / fix / table alignment                                                                   |
| `task dc:run:<service> -- <command>`                   | any command in a Compose service (tier 2)                                                               |

Example with arguments: `task composer:cmd:outdated -- --direct --major-only`.

**Laravel only** (when `laravel/framework` is a dependency), the `artisan` and `db` namespaces run Artisan commands:

| Task                         | Runs                                                                        |
|------------------------------|-----------------------------------------------------------------------------|
| `task artisan:run:<command>` | `php artisan <command>` — colons included, e.g. `artisan:run:migrate:fresh` |
| `task db:migrate:<env>`      | migrations for `local` or `testing`                                         |

For example: `task artisan:run:db:seed -- --class='Database\Seeders\E2ETestSeeder'`.

Older projects may still use the previous `composer:run:*` / `npm:run:*` / `composer:do:*` naming, and
non-Specs projects may use entirely different names — `task --list` is always the source of truth.

## Examples

These are the Specs template's tasks; in other projects, use their equivalents (see "Specs task names and project
equivalents" in `code:executing-commands`).

Run tests:

```shell
task composer:script:test
```

Run all checks (in Specs projects: phpcs, phpstan, phpunit, rector, audits, markdown):

```shell
task checkall
```

Install dependencies (`task <pm>:install` with the detected package manager, e.g. `task pnpm:install`):

```shell
task composer:install
task npm:install
```

Run an Artisan command (Laravel only):

```shell
task artisan:run:migrate
```

Anything without a task:

```shell
task dc:run:php -- <command>
```

A Composer library without a Taskfile or Compose files (tier 4):

```shell
docker run --rm --volume "$PWD":/var/www --workdir /var/www --user "$(id -u):$(id -g)" --entrypoint fixuid \
    --volume specs-tooling-cache:/cache ghcr.io/specsnl/php85/builder:<version> -q composer install
```
