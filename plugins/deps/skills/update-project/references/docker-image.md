# Docker image layer

The Docker image part of the `update-project` skill (`../SKILL.md`). It applies to a repository whose product is a
Docker image: the Dockerfile *is* the project, and every base image, tool, extension and OS package in it is a
dependency. It works on top of the generic Phase 4 rules and changes four things: one commit per base image or tool
instead of one for all images, the checksums and OS package pins that move with them, versions that must stay
compatible with the image's runtime, and the build of every image as the check. Run every command through
`code:executing-commands`.

## Detect

1. **Docker image project.** Any of these holds:
    - The repository has the `docker-image` topic:
      `gh repo view --json repositoryTopics --jq '.repositoryTopics[].name'`. All Specsnl image repositories have it.
    - When `gh` can't answer, or the repository has no topics: a tracked Dockerfile that a workflow builds and
      publishes (`docker/build-push-action`, the `specsnl/github-actions` build workflows, a `docker push`), while
      the repository has no application of its own (no `composer.json`, `go.mod` or `package.json` outside the
      directories a Dockerfile copies into the image, see step 6). A Go CLI or a web application that also
      publishes an image is not a Docker image project.
2. **Specsnl PHP images.** A Specsnl PHP image repository (`php<NN>`, e.g. `php85`) has pins and rules of its own
   (the PHP base image series, PECL extensions, the Node.js stage, the Dockerfile template). Read the "Updating the
   images" section of the `docker:php-images` skill before Phase 4 and apply it on top of this layer. When the
   `docker` plugin isn't installed, continue with the generic rules of this layer (they cover the template, the
   runtime compatibility and the Node.js major), recommend `claude plugin install docker@specs`, and record that the
   PHP-specific rules weren't read.
3. **Generated Dockerfiles.** A template (e.g. a gomplate `Dockerfile.tmpl` with `variants/<variant>.yaml`) and a task
   that renders the Dockerfiles from it (e.g. `task generate`). Read the generator to find out, per value, where it
   comes from: most values live in the template, but a generator can read some back from the file it writes (the
   Specsnl PHP images read their external `FROM` images back from each `<variant>/Dockerfile`). Every change is made
   where the generator reads the value, never only in the output, and is followed by the generate task; the template
   and the generated files are committed together. Before the first update:
    - Run the generate task on the fresh branch. When it changes files, the repository was already out of sync:
      commit that on its own as `<type>: Regenerated the Dockerfiles from the template` and record it.
    - When the task can't run, use the same generator another way: through its pinned image with the command of the
      task (without Task), or a local binary of the pinned version (without Docker). Record the fallback. When
      nothing works, skip the changes to template values and record them; values read back from the generated files
      can still change, since they don't depend on the generator.
4. **Images, variants and targets:** every Dockerfile that is built (several Dockerfiles of the same image are
   *variants*, e.g. `fpm/Dockerfile` and `apache/Dockerfile`), every target the Taskfile or the workflows build
   (`--target` flags, `target:` inputs; without them, the last stage), and the platforms they publish (the
   workflow's `platform:` matrix or `platforms:` input, e.g. `linux/amd64` and `linux/arm64`).
5. **Pins** in the Dockerfiles (or the template), on top of the ones Phase 4 step 1 scans:
    - **The runtime of the image:** the base image of the stage that is published that defines what the image is
      (e.g. `php:8.5.x-fpm-trixie` for a PHP image, `node:26.x` for a Node image, `python:3.14.x` for a Python
      environment), and the runtimes it copies in from another image (e.g. Node.js from a `node` stage).
    - **Checksum pins** of a tool version: `ARG`s that verify its download, named after the tool with an architecture
      suffix (`TERRAMATE_CHECKSUM_AMD64`, `HELM_SHA256_ARM64`) or without one, and the `RUN` that downloads and checks
      it (the URL template and the `case "${TARGETARCH}"` mapping to the asset's architecture name).
    - **Extension and package pins** that an installer downloads (`ARG PHP_REDIS_VERSION` for
      `install-php-extensions redis-${PHP_REDIS_VERSION}`, `npm install --global corepack@${COREPACK_VERSION}`), with
      the source that installer downloads from.
    - **OS package pins:** `apk add <pkg>~=<x.y>` or `<pkg>=<version>`, and `apt-get install <pkg>=<version>`.
      Unpinned packages are left alone.
    - **Check tools** the repository runs on itself, pinned in the Taskfile (e.g. `HADOLINT_TAG_VERSION` for
      `task lint`, `GOMPLATE_TAG_VERSION` for `task generate`).
6. **Manifests in the build context:** a `package.json`, `composer.json`, `go.mod` or `pyproject.toml` (with its lock
   file) that a Dockerfile `COPY`s into the image, e.g. `recorder/package.json` with `recorder/package-lock.json`. These
   are the image's dependencies, also when they are not in the project root.
7. **Update checks of its own:** a `check-updates` task, `scripts/check-*-version.sh` scripts or a `check-updates`
   workflow that compares the pins with the latest releases.
8. **Changelog:** a `CHANGELOG.md` with an `## [Unreleased]` section (Keep a Changelog), and the workflow that
   publishes on a tag (e.g. `tag.yml`).

## Specs conventions

Specsnl image repositories have one root `Dockerfile` (the PHP images: one per variant, generated from
`Dockerfile.tmpl`) that starts with `# syntax=docker/dockerfile:1` and `# check=error=true`, a `# Latest version…:
<url>` comment above every pin, and downloads verified against per-architecture checksum `ARG`s in a
`case "${TARGETARCH}"`. Their `Taskfile.dist.yml` has `build` (which runs `lint` first; `build:<target>` when there
are several images), `lint` (hadolint through the image pinned in `HADOLINT_TAG_VERSION`) and `shell`, and some have
`generate`, `check-updates` (exit `0` up to date, `1` a newer version exists, `2` the check failed) and `deps:*`
tasks for a Python environment. The workflows lint with hadolint and build every platform through the
`specsnl/github-actions` reusable `build.yml` and `merge.yml` (`pr.yml`, `main.yml`), and `tag.yml` publishes a
release. There are no Compose files and no `up`, `refresh`, `reset` or `checkall` task, so Phase 2 has nothing to
start or install.

## Command reference

| Action                       | Specs template task                 | Other projects                                                                                                          |
|------------------------------|-------------------------------------|-------------------------------------------------------------------------------------------------------------------------|
| Build the images             | `task build` (and `build:<target>`) | `docker build --pull --file <Dockerfile> --target <target> .` per Dockerfile and target                                 |
| Build for another platform   | —                                   | `docker buildx build --pull --platform <platform> --target <target> .`                                                  |
| Lint the Dockerfiles         | `task lint`                         | `hadolint` through its pinned image, or the `hadolint-action` of the CI                                                 |
| Render the Dockerfiles       | `task generate`                     | the generator's command in the Taskfile or the CI (see step 3 of [Detect](#detect))                                     |
| Check the pins               | `task check-updates`                | the project's `scripts/check-*-version.sh`, when there are any                                                          |
| Update a Python environment  | `task deps:update`                  | `uv lock --upgrade` (uv), within the constraints of `pyproject.toml`                                                    |
| List the OS package versions | —                                   | `docker run --rm <base> sh -c 'apk update -q && apk policy <pkg>…'`, or `apt-get update -qq && apt-cache policy <pkg>…` |

## Credentials

None. When a base image is in a private registry and the pull fails on authentication, isolate that image's step and
record it.

## Install from the lock files

Nothing to install: the image build installs the manifests of step 6 of [Detect](#detect).

## Checks

Building every variant and target after every item would take hours for images that compile extensions, so the
checks are split:

1. **Per item, before its commit:** lint the Dockerfiles (`task lint`), and run the generate task when the
   Dockerfiles are generated: it must leave nothing but this item's change. A check tool's item runs its own task
   instead (see [Check tools](#check-tools)).
2. **Once, at the end of Phase 4:** build every Dockerfile and target the project builds (`task build`, or one
   `docker build --pull` per Dockerfile and target), for the platform of the host. Building the last stage of a
   Dockerfile builds every stage it depends on; also build each target that no other stage builds on.
3. **Smoke test** each built image: the runtime and every tool or extension this run moved must report the new
   version (e.g. `docker run --rm <tag> php -v` and `php -m` for the loaded extensions, `<tool> --version`). Skip what
   the Dockerfile already checks during the build.
4. **Other platforms:** build them too when `docker buildx ls` lists them (QEMU emulation). Otherwise the CI builds
   them; record it in the PR body. The checksums of those platforms come from the release (see [Tools](#tools)), not
   from a local build, so they are still verified before the commit.
5. **Pin check:** `task check-updates` (or the scripts): every pin this run moved must report up to date. A pin that
   still reports a newer version is a missed update; a check that fails (exit `2`) is recorded.
6. **Generated files:** the generate task leaves the working tree clean.

When the build or the smoke test fails, find the commit that causes it: rebuild with that item's commit left out,
one candidate at a time (start with the items the error names). Drop the culprit from the branch (it is this run's
own unpushed commit: `git rebase --onto <sha>^ <sha>`), or `git revert` it when the branch was already pushed (a
reused branch). Record it with the error and run the checks again. When Docker isn't available, skip the build,
record it and rely on the CI builds of the pull request.

Fixes: hadolint findings are fixed in the Dockerfile (or the template), never ignored (no `# hadolint ignore=`, no
rule added to `.hadolint.yml`). When a build fails, read the error first: an OS package that moved (pin it to the
version of the new base, see [OS packages](#os-packages)), a tool whose asset name or archive layout changed (adapt
the URL template or the extraction in the `RUN`), or a breaking change in the tool. What can't be fixed is held back.

## Update

These steps replace the single "Docker image versions" commit of Phase 4 for the Dockerfiles; the image references
in Compose files, workflows and Taskfiles keep that commit. Each step below is one commit per item, following the
procedure of Phase 3 in `../SKILL.md` with the [Checks](#checks) above, so a failing item is held back on its own.
A version shared by several Dockerfiles or variants moves in all of them, in that one commit; never in only one.

Commit message: `<type>(deps): Updated <name> to <version>` (e.g. `chore(deps): Updated alpine to 3.26.0`,
`chore(deps): Updated terramate to 0.17.5`, `chore(deps): Updated the redis extension to 6.4.0`). PR body bullet: the
same text, with the old version where it helps (`Updated PHP to 8.5.12 (from 8.5.11)`).

### Build-context manifests (Phase 3)

The manifests of step 6 of [Detect](#detect) are updated in Phase 3, in their own directory:

- A `composer.json`, `go.mod` or `package.json`: with its layer ([Composer](composer.md), [Go](go.md),
  [Node](node.md)), run in that directory. The layer's commit message names the directory when it isn't the root
  (`Updated npm dependencies in recorder`).
- A manifest without a layer (e.g. `pyproject.toml` with `uv.lock`): the project's own update task (`task deps:update`)
  within the existing constraints; a task that rewrites the constraints (e.g. `deps:upgrade`) is not run, its result
  is reported. Commit message: `<type>(deps): Updated <tool> dependencies` (e.g. `Updated uv dependencies`). Without
  such a task, list the manifest in the report.
- **Packages paired with a base image** stay at the image's version here: a package that must match the image it runs
  in (e.g. `@playwright/test` and the `mcr.microsoft.com/playwright` image, or a "Keep in step with …" comment). The
  image's commit in [Base images](#base-images) moves both.

### Base images

One commit per image: every `FROM` and `COPY --from` that uses it moves together (e.g. `alpine:3.25.0` in three
stages). The version follows Phase 4 steps 2--4 and the [Image rules](#image-rules-phase-4) below. In the same commit:

- the OS package pins of every stage built on it (see [OS packages](#os-packages));
- the packages paired with it (see above), with their lock file, updated through their layer's command;
- the pins that must accept its new version (see [Compatibility](#compatibility-with-the-runtime));
- the changelog line (see [Changelog](#changelog)).

### Tools

One commit per tool, extension or package version `ARG` (or kept-in-step group) that has a version source:

1. Pick the new version as in Phase 4, from the source its installer downloads from, and within what the image's
   runtime supports (see [Compatibility](#compatibility-with-the-runtime)).
2. **Recompute every checksum pin** of the tool, for every architecture of the `case "${TARGETARCH}"` mapping. Build
   the exact download URL from the `RUN`'s template with the new version and the architecture's asset name. Take the
   checksum from the release's checksum file when it publishes one (`checksums.txt`, `SHA256SUMS`, `<asset>.sha256`,
   or a comment that names it); otherwise download each asset into a new empty directory and compute it
   (`sha256sum`, or `shasum -a 256` on macOS), and say so in the commit body. When the published checksum and the
   computed one differ, hold the tool back and record it. Never drop or weaken the verification in the `RUN`.
3. When the asset name or archive layout changed in the new release, adapt the `RUN` in the same commit.
4. Update a version in the README (e.g. a table of included tools) in the same commit.

### Check tools

One commit per tool the repository runs on itself (step 5 of [Detect](#detect)), verified with the task that runs it:

- **A linter** (e.g. hadolint, `task lint`): fix the new findings of the new version in the Dockerfiles (or the
  template) in the same commit. When they can't be fixed without changing what the image does, hold the tool back.
- **A generator** (e.g. gomplate, `task generate`): the output must not change. When it does, or generation fails,
  hold the tool back.

### OS packages

`apk` and `apt` pins follow the base image of their stage. For each pinned package, read the version the stage's (new)
base offers (see the [Command reference](#command-reference)) and set the pin to it, keeping its precision: `~=5.3`
stays a minor pin (`bash~=5.3` → `bash~=5.4`), `=1.2.3-r0` stays exact. When the base didn't move, still check them:
Alpine and Debian publish package updates within a release, and an exact pin that the repository no longer has breaks
the build. Commit them with the base image, or on their own (`Updated the Alpine packages`) when only the packages
changed.

### Changelog

When the repository has a `CHANGELOG.md` with an `## [Unreleased]` section, add a line per update in that section, in
the style of the existing entries (e.g. under `### Changed`, naming the image or target it affects), in the commit of
the update. Never create a release section or a tag: releasing is up to a person after the merge.

## Image rules (Phase 4)

- **The runtime line of an image stays.** The runtime that defines what the image *is* (e.g. `php:8.5.x-fpm-trixie`
  for PHP 8.5, `node:26.x` for a Node image, `python:3.14.x` for a Python environment, `eclipse-temurin:21.x` for JDK
  21) keeps its line: the major for Node and Java, the major and minor for Python, Ruby and PHP. Its patch versions
  move; a newer line is reported in Phase 8, since moving it is a breaking change for the image's users. End-of-life
  lines are no exception: they get the last patch release, when there is a newer one.
- **A runtime the image copies in** (e.g. Node.js from a `node` stage into a PHP builder) moves to the newest **LTS**
  major (for Node.js the newest *Active LTS* of the release schedule at
  `https://nodejs.org/en/about/previous-releases`; never a Current major). Before moving such a stage, or any stage
  used in `COPY --from`, to a new major, check that the new image still provides everything the Dockerfile copies or
  links from it (e.g. `docker run --rm --entrypoint ls <new-image> /usr/local/lib/node_modules` must still list
  `npm` and `corepack` when the stage uses them; the Node.js 25+ images no longer bundle corepack). When something is
  missing, the stage needs a structural change, which doesn't belong in a dependency update: move to the latest
  release of the current major instead, and record which major is blocked, what is missing and the change it needs.
  That is an expected outcome, not a skill gap. When the current major is end-of-life, put that at the top of
  `## Decisions and skipped steps`. When the check can't run (no Docker), stay on the current major and record the
  new one as "not verified". A stage that only provides a tool binary (e.g. `FROM ghcr.io/astral-sh/uv:… AS uv`) has
  no runtime line.
- **The OS release:** a Debian or Ubuntu codename (`trixie`, `noble`) stays; a newer one is reported. That differs
  from Phase 4 step 3, which moves it in other projects: the users of the image build on its OS release. Alpine
  moves to its latest release, together with the `apk` pins.
- **Compound tags** carry more than one version (`python:3.14.11-alpine3.25`,
  `ghcr.io/astral-sh/uv:0.13.15-python3.15-alpine3.23`, `debian:trixie-20261123-slim`): each version in it follows
  its own rule, and the result must be a published tag. Pick the newest published tag with the same shape (the same
  components and words). A date stamp moves to the newest date of the same codename and suffix. When an embedded
  version names another pin of the image (e.g. `dunglas/frankenphp:1.13.4-php8.5.12-trixie` next to
  `php:8.5.12-fpm-trixie`), prefer the tag with the same embedded version; when there is none yet, take the newest
  tag of the series and record the mismatch.
- **Prefixed flavours** (`hashicorp/packer:light-1.16.3`) keep their prefix.
- **Tool majors** move after the review of Phase 4 step 3 ("Review every new major before taking it"), within the
  [Compatibility](#compatibility-with-the-runtime) rules. Call each major out in the PR body and the changelog, so the
  release can get a major version as well.

### Compatibility with the runtime

Every tool, extension or package pin must support the runtime line of the image (and the runtime it runs on, e.g.
corepack on Node.js):

- **Check the stated requirement** of the release: the `<php>` `<min>`/`<max>` of a PECL release
  (`https://pecl.php.net/rest/r/<name>/package.<version>.xml`), the `require.php` of the Packagist package (more
  precise, when there is one), the `engines.node` of an npm package (`https://registry.npmjs.org/<name>/<version>`),
  or the release notes for dropped support (e.g. a Composer or php-extension-installer release that drops a PHP
  version). Pick the newest release that supports the image's runtime; older lines of an image therefore stay on an
  older series (e.g. Xdebug 3.1.x for PHP 7.4). Record the newer release that was skipped, with the reason.
- **Unknown support:** when the release doesn't state what it supports, update only within the current minor series
  (e.g. `6.3.0` → `6.3.1`), and record the newer series as "support unknown".
- **Stable first:** a pre-release (e.g. `3.2.17RC1`) is only acceptable when the current pin already is one because no
  stable release supports the runtime yet; move to a stable release as soon as one does.
- **The installer's source decides:** take the version from the source the build downloads from (PECL for
  `install-php-extensions` and `pecl install`, the npm registry for `npm install`). Packagist or the project's GitHub
  releases can list a release days before that source has it; it can't be installed yet. Keep the current version and
  record the newer one as "not on PECL yet" (with the name of the source) — an expected outcome, not a skill gap.
- **Moving runtimes:** when a runtime pin moves (e.g. the `node` image), the pins that must accept it (e.g.
  `COREPACK_VERSION` with its `engines.node`) move in the same commit, or keep the runtime at the newest version they
  accept and record why.

## Audit and outdated (Phase 8)

1. The runtime lines and OS releases that have a newer version and stayed (see [Image rules](#image-rules-phase-4)).
2. The releases skipped for compatibility, not yet on the installer's source, or with unknown support.
3. The platforms that were not built locally.
4. The `check-updates` results that still report a newer version or a failed check.

## Dependabot

The Dockerfiles map to `docker` as in Phase 6 (generated Dockerfiles in each variant directory). The manifests of
step 6 of [Detect](#detect) map to their ecosystem in their own directory (`npm` for `/recorder`, `uv` for a
`pyproject.toml` with `uv.lock`, `pip` for a `requirements.txt`).

## PR body

The PR body bullets are the commit messages of the steps above. Add one line listing the items that were checked and
are already up to date (e.g. `Already up to date: igbinary, amqp, Xdebug, hadolint`), and the result of the
[Checks](#checks) (e.g. `Verified: task generate and task lint pass, and the final target of every variant builds`).
Add one test plan item when the project publishes on a tag:

```md
- [ ] Tag a new release after merging (see `CHANGELOG.md`).
```
