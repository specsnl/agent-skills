# Docker image layer

The Docker image part of the `update-project` skill (`../SKILL.md`). It applies to a repository whose product is a
Docker image: the Dockerfile *is* the project, and every base image, tool and OS package in it is a dependency. It
works on top of the generic Phase 4 rules and changes three things: one commit per base image or tool instead of one
for all images, the checksums and OS package pins that move with them, and the build of every image as the check.
Run every command through `code:executing-commands`.

## Detect

1. **Docker image project.** Any of these holds:
    - The repository has the `docker-image` topic:
      `gh repo view --json repositoryTopics --jq '.repositoryTopics[].name'`. All Specsnl image repositories have it.
    - When `gh` can't answer, or the repository has no topics: a tracked Dockerfile that a workflow builds and
      publishes (`docker/build-push-action`, the `specsnl/github-actions` build workflows, a `docker push`), while
      the repository has no application of its own (no `composer.json`, `go.mod` or `package.json` outside the
      directories a Dockerfile copies into the image, see step 5). A Go CLI or a web application that also
      publishes an image is not a Docker image project.
2. **Generated Dockerfiles.** A `Dockerfile.tmpl` (or another template) with a task that renders the Dockerfiles
   (e.g. `task generate`). The Specsnl PHP image repositories (`php<NN>`, e.g. `php85`) are such repositories and have
   a dedicated command: **invoke `/docker:update-php-images` instead of this skill and end this run**, reporting that
   it was handed over. When the `docker` plugin isn't installed, continue with this skill, recommend
   `claude plugin install docker@specs`, and follow these rules for every generated Dockerfile: edit only the template,
   run the generate task after every change and commit the template together with the regenerated Dockerfiles; never
   move the PHP minor version or the Debian release.
3. **Images and targets:** every target the Taskfile or the workflows build (`--target` flags, `target:` inputs; a
   Dockerfile without targets is one image), and the platforms they publish (the workflow's `platform:` matrix or
   `platforms:` input, e.g. `linux/amd64` and `linux/arm64`).
4. **Pins** in the Dockerfiles, on top of the ones Phase 4 step 1 scans:
    - **Checksum pins** of a tool version: `ARG`s that verify its download, named after the tool with an architecture
      suffix (`TERRAMATE_CHECKSUM_AMD64`, `HELM_SHA256_ARM64`) or without one, and the `RUN` that downloads and checks
      it (the URL template and the `case "${TARGETARCH}"` mapping to the asset's architecture name).
    - **OS package pins:** `apk add <pkg>~=<x.y>` or `<pkg>=<version>`, and `apt-get install <pkg>=<version>`.
      Unpinned packages are left alone.
5. **Manifests in the build context:** a `package.json`, `composer.json`, `go.mod` or `pyproject.toml` (with its lock
   file) that a Dockerfile `COPY`s into the image, e.g. `recorder/package.json` with `recorder/package-lock.json`. These
   are the image's dependencies, also when they are not in the project root.
6. **Update checks of its own:** a `check-updates` task, `scripts/check-*-version.sh` scripts or a `check-updates`
   workflow that compares the pins with the latest releases.
7. **Changelog:** a `CHANGELOG.md` with an `## [Unreleased]` section (Keep a Changelog), and the workflow that
   publishes on a tag (e.g. `tag.yml`).

## Specs conventions

Specsnl image repositories have one root `Dockerfile` that starts with `# syntax=docker/dockerfile:1` and
`# check=error=true`, a `# Latest version…: <url>` comment above every pin, and downloads verified against
per-architecture checksum `ARG`s in a `case "${TARGETARCH}"`. Their `Taskfile.dist.yml` has `build` (which runs `lint`
first; `build:<target>` when there are several images), `lint` (hadolint through the image pinned in
`HADOLINT_TAG_VERSION`) and `shell`, and some have `check-updates` (exit `0` up to date, `1` a newer version exists,
`2` the check failed) and `deps:*` tasks for a Python environment. The workflows lint with hadolint and build every
platform through the `specsnl/github-actions` reusable `build.yml` and `merge.yml` (`pr.yml`, `main.yml`), and
`tag.yml` publishes a release. There are no Compose files and no `up`, `refresh`, `reset` or `checkall` task, so
Phase 2 has nothing to start or install.

## Command reference

| Action                       | Specs template task                 | Other projects                                                                                                          |
|------------------------------|-------------------------------------|-------------------------------------------------------------------------------------------------------------------------|
| Build the images             | `task build` (and `build:<target>`) | `docker build --pull --target <target> .` per target                                                                    |
| Build for another platform   | —                                   | `docker buildx build --pull --platform <platform> --target <target> .`                                                  |
| Lint the Dockerfiles         | `task lint`                         | `hadolint` through its pinned image, or the `hadolint-action` of the CI                                                 |
| Check the pins               | `task check-updates`                | the project's `scripts/check-*-version.sh`, when there are any                                                          |
| Update a Python environment  | `task deps:update`                  | `uv lock --upgrade` (uv), within the constraints of `pyproject.toml`                                                    |
| List the OS package versions | —                                   | `docker run --rm <base> sh -c 'apk update -q && apk policy <pkg>…'`, or `apt-get update -qq && apt-cache policy <pkg>…` |

## Credentials

None. When a base image is in a private registry and the pull fails on authentication, isolate that image's step and
record it.

## Install from the lock files

Nothing to install: the image build installs the manifests of step 5 of [Detect](#detect).

## Checks

Every step below runs these checks before its commit:

1. **Lint** the Dockerfiles (`task lint`).
2. **Build** every image and target the project builds (`task build`, or one `docker build --pull` per target), for
   the platform of the host. With several targets, building all of them is required: a later stage can break on a
   changed earlier one.
3. **Other platforms:** build them too when `docker buildx ls` lists them (QEMU emulation). Otherwise the CI builds
   them; record it in the PR body. The checksums of those platforms come from the release (see
   [Tools](#tools)), not from a local build, so they are still verified before the commit.
4. **Smoke test:** run the tool's version command in the built image (`docker run --rm --entrypoint <tool> <tag>
   --version`) when the Dockerfile doesn't already run it during the build, and check it prints the new version.
5. **Pin check:** `task check-updates` (or the scripts) at the end of Phase 4: every pin this run moved must report
   up to date. A pin that still reports a newer version is a missed update; a check that fails (exit `2`) is recorded.

Fixes: hadolint findings are fixed in the Dockerfile, never ignored (no `# hadolint ignore=`, no rule added to
`.hadolint.yml`). When a build fails, read the error: an OS package that moved (pin it to the version of the new base,
see [OS packages](#os-packages)), a tool whose asset name or archive layout changed (adapt the URL template or the
extraction in the `RUN`), or a breaking change in the tool. What can't be fixed is held back: restore the pin (and its
checksums) and record the error.

## Update

These steps replace the single "Docker image versions" commit of Phase 4 for the Dockerfiles; the image references
in Compose files, workflows and Taskfiles keep that commit. Each step below is one commit per item, following the
procedure of Phase 3 in `../SKILL.md` with the [Checks](#checks) above, so a failing item is held back on its own.

Commit message: `<type>(deps): Updated <name> to <version>` (e.g. `chore(deps): Updated alpine to 3.26.0`,
`chore(deps): Updated terramate to 0.17.5`). PR body bullet: the same text.

### Build-context manifests (Phase 3)

The manifests of step 5 of [Detect](#detect) are updated in Phase 3, in their own directory:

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
- the changelog line (see [Changelog](#changelog)).

### Tools

One commit per tool version `ARG` (or kept-in-step group) that has a version source, with its checksums:

1. Pick the new version as in Phase 4.
2. **Recompute every checksum pin** of the tool, for every architecture of the `case "${TARGETARCH}"` mapping. Build
   the exact download URL from the `RUN`'s template with the new version and the architecture's asset name. Take the
   checksum from the release's checksum file when it publishes one (`checksums.txt`, `SHA256SUMS`, `<asset>.sha256`,
   or a comment that names it); otherwise download each asset into a new empty directory and compute it
   (`sha256sum`, or `shasum -a 256` on macOS), and say so in the commit body. When the published checksum and the
   computed one differ, hold the tool back and record it. Never drop or weaken the verification in the `RUN`.
3. When the asset name or archive layout changed in the new release, adapt the `RUN` in the same commit.
4. Update a version in the README (e.g. a table of included tools) in the same commit.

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

- **The runtime line of an image stays.** The base image that defines what the image *is* (e.g. `node:26.x` for a
  Node image, `python:3.14.x` for a Python environment, `eclipse-temurin:21.x` for JDK 21) keeps its line: the major
  for Node and Java, the major and minor for Python, Ruby and PHP. Its patch versions move; a newer line is reported
  in Phase 7, since moving it is a breaking change for the image's users. A stage that only provides files to other
  stages (e.g. `FROM ghcr.io/astral-sh/uv:… AS uv` used in `COPY --from=uv`) has no runtime line to keep.
- **The OS release:** a Debian or Ubuntu codename (`trixie`, `noble`) stays; a newer one is reported. Alpine moves to
  its latest release, together with the `apk` pins.
- **Compound tags** carry more than one version (`python:3.14.11-alpine3.25`,
  `ghcr.io/astral-sh/uv:0.13.15-python3.15-alpine3.23`, `debian:trixie-20261123-slim`): each version in it follows
  its own rule, and the result must be a published tag. Pick the newest published tag with the same shape (the same
  components and words). A date stamp moves to the newest date of the same codename and suffix.
- **Prefixed flavours** (`hashicorp/packer:light-1.16.3`) keep their prefix.
- **Tool majors** move, like in Phase 4. Call each major out in the PR body and the changelog, so the release can get
  a major version as well.

## Audit and outdated (Phase 7)

1. The runtime lines and OS releases that have a newer version and stayed (see [Image rules](#image-rules-phase-4)).
2. The platforms that were not built locally.
3. The `check-updates` results that still report a newer version or a failed check.

## Dependabot

The Dockerfiles map to `docker` as in Phase 6. The manifests of step 5 of [Detect](#detect) map to their ecosystem in
their own directory (`npm` for `/recorder`, `uv` for a `pyproject.toml` with `uv.lock`, `pip` for a
`requirements.txt`).

## PR body

The PR body bullets are the commit messages of the steps above, plus one test plan item when the project publishes
on a tag:

```md
- [ ] Tag a new release after merging (see `CHANGELOG.md`).
```
