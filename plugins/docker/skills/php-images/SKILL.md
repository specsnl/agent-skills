---
description: |
    Use this skill when working with Specsnl PHP Docker images. It covers what the images are, their repository
    structure and variants, the PHP-specific rules for updating their pins, which PHP versions are maintained, and
    how to locate sibling images both on GitHub and locally.
name: php-images
---

# PHP Images Skill

This skill provides information about the PHP images used in the Specsnl projects, including where to find the source
files and how to locate sibling images for other PHP versions.

## What are the PHP images?

The PHP images are Docker images that serve as the base for the various PHP environments used in Specsnl projects. These
images are built on top of official PHP images and include additional dependencies and configurations specific to our
needs.

Each PHP image repository follows a consistent structure. The images come in up to three variants, each with its own
Dockerfile:

- `fpm/Dockerfile`: The Dockerfile for the FPM variant of the image.
- `apache/Dockerfile`: The Dockerfile for the Apache variant of the image.
- `frankenphp/Dockerfile`: The Dockerfile for the FrankenPHP variant of the image.

Not every repository ships every variant: a variant is only present when that PHP version supports it (e.g.
FrankenPHP requires PHP 8.2+, so `php74` has no `frankenphp` variant). Check which `<variant>/Dockerfile` files a
repository actually contains instead of assuming all three.

### The Dockerfiles are generated from a template

The variant Dockerfiles are **generated** — do not edit them by hand, except for their `FROM` image references:

- `Dockerfile.tmpl`: the single source for all variants (a [gomplate](https://docs.gomplate.ca/) template). All
  stages, `ARG`s (extension and tool versions), packages and `RUN` steps live here. Variant-specific parts are
  wrapped in conditionals such as `{{ if .is_frankenphp }}`.
- `variants/<variant>.yaml`: the template data per variant (e.g. `image_label`, `image_url`, `is_frankenphp`).
- `<variant>/Dockerfile`: the generated output. The external images of the `FROM` lines (`AS
  php_extension_installer`, `AS runtime`, `AS composer` and `AS node`) are the only values that are **not** in the
  template: the generator reads them back from the existing `<variant>/Dockerfile` and writes them into the new
  output. They are therefore changed by editing the `FROM` line in each `<variant>/Dockerfile` directly.
- `task generate` (in `Taskfile.dist.yml`) regenerates every `<variant>/Dockerfile` from the template, via the
  `hairyhenderson/gomplate` Docker image (pinned by `GOMPLATE_TAG_VERSION`).
- `scripts/pre-commit`: a git hook (installed with `task install:hooks`) that runs `task generate` and stages the
  Dockerfiles on every commit.
- The pull request workflow (`.github/workflows/pr.yml`) runs `task generate` and fails when the committed
  Dockerfiles differ from the output, so the template and the Dockerfiles must always be committed together and
  in sync.

So: to change anything other than a `FROM` image, edit `Dockerfile.tmpl` and run `task generate`. To change a `FROM`
image, edit it in every `<variant>/Dockerfile` (and run `task generate` to confirm the output is stable). Never rely
on the pre-commit hook alone — it is not installed in every clone, and a global `core.hooksPath` bypasses it.
`task install:hooks` copies the hook to `.git/hooks`, which fails in a `git worktree` (there `.git` is a file); don't
install it there, just run `task generate` yourself.

#### When `task generate` can't run

`task generate` needs Task and Docker. Resolve a missing tool in this order:

1. **Docker is missing, but a `gomplate` binary is installed** (ideally the version of `GOMPLATE_TAG_VERSION`): run
   the same generation without Docker, from the repository root:

    ```bash
    for f in */Dockerfile; do
        variant="${f%/Dockerfile}"
        export BASE_IMAGE="$(awk '/^FROM .* AS runtime$/ { print $2; exit }' "$f")"
        export PHP_EXTENSION_INSTALLER_IMAGE="$(awk '/^FROM .* AS php_extension_installer$/ { print $2; exit }' "$f")"
        export COMPOSER_IMAGE="$(awk '/^FROM .* AS composer$/ { print $2; exit }' "$f")"
        export NODE_IMAGE="$(awk '/^FROM .* AS node$/ { print $2; exit }' "$f")"
        gomplate --context ".=file://$PWD/variants/$variant.yaml" --file Dockerfile.tmpl > "$f.new" \
            && mv -f "$f.new" "$f"
    done
    ```

   The images are read before the output is written, and the output goes through a temporary file, because the
   generator reads the `FROM` images back from the same Dockerfile it overwrites. Record that the fallback was used.
2. **Task is missing, but Docker works:** run the `docker run ... hairyhenderson/gomplate` command of the
   `generate:variant` task in `Taskfile.dist.yml` for every variant, with the same environment variables as above.
3. **Neither works:** changes to `Dockerfile.tmpl` can't be made safely. Skip them and record it; `FROM`-only
   changes can still be committed, because they don't change the generated output.

When the pre-commit hook is installed and fails because of a missing tool, the commit fails with it. Don't bypass
it with `--no-verify`: resolve the tool as above, or skip that change and record it.

### Other files

- `files/general`: Contains files that are shared across all variants (copied into the image).
- `files/<variant_name>`: Contains files specific to the `<variant_name>` variant of the image.
- `Taskfile.dist.yml`: build, lint (Hadolint, pinned by `HADOLINT_TAG_VERSION`), generate, hook and shell tasks.
- `.github/workflows/`: `pr.yml` (template check and image builds), `main.yml` and `tag.yml` (publishing), all
  built on the reusable workflows of `specsnl/github-actions`.
- `.github/dependabot.yml`: daily Docker image (per variant directory) and GitHub Actions updates.

### Differences between the versions

The repositories are kept as similar as possible, but each PHP version may differ where it has to:

- **Variants**: older PHP versions lack variants they don't support (see above).
- **Node.js target**: a repository either has a standalone `builder_nodejs` target or has Node.js inside `builder`
  (see [Where Node.js lives](#where-nodejs-lives)), and siblings may differ while that change is rolled out.
- **corepack**: a repository either links the corepack bundled with the `node` image (Node.js 24 and older) or
  installs it from npm, pinned by `ARG COREPACK_VERSION` (see [Where corepack comes from](#where-corepack-comes-from)).
- **Debian release**: the base images use the newest Debian release available for that PHP version (e.g. `trixie`
  for PHP 8.3+, `bullseye` for PHP 7.4). Keep the Debian release of an existing tag when updating it.
- **Version-specific workarounds**: e.g. `php74` pins `ARG DEBIAN_SECURITY_SNAPSHOT` because Debian bullseye is
  end-of-life; its README explains why. Never remove such a workaround as a cleanup.
- **Extension and tool versions**: an `ARG` version can be lower in an older repository because newer releases
  dropped support for that PHP version (e.g. Xdebug 3.1.x is the last series supporting PHP 7.4).

## Updating the images

The dependencies of a PHP image repository are updated with `/deps:update-project` (the `deps` plugin). The Docker
image layer of that skill (its `references/docker-image.md`) carries the generic rules: the
template, one commit per item, the runtime compatibility, the Node.js LTS major and the build checks. This section
lists what is specific to these repositories; apply it on top of the layer. **The runtime is PHP
`<major>.<minor>`**, read from the repository name (`php85` → `8.5`) and confirmed by the `FROM ... AS runtime` line.
Never move it to another minor or major, never change the Debian release of a tag, and keep the version-specific
workarounds (see [Differences between the versions](#differences-between-the-versions)).

| Pin                                                                                                                                                                                                                                 | Where it is edited                              | Source and rules                                                                                                                                                                                                                                                                                                                                                                                                                | Commit                                                                                            |
|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------|
| **PHP base images** (`AS runtime`): `php:<x.y.z>-fpm-<debian>`, `php:<x.y.z>-apache-<debian>`, `dunglas/frankenphp:<v>-php<x.y.z>-<debian>`                                                                                         | the `FROM` line of every `<variant>/Dockerfile` | Docker Hub; only patch releases of the `<major>.<minor>` series with the same Debian release (an end-of-life series usually has none). FrankenPHP: prefer the tag with the same PHP patch as the `php` image; otherwise the newest of the series, with the mismatch recorded.                                                                                                                                                   | one commit for all variants: `Updated PHP to <x.y.z>` (with the FrankenPHP version when it moved) |
| **php-extension-installer** (`AS php_extension_installer`) and **Composer** (`composer/composer:<v>-bin`, `AS composer`)                                                                                                            | the `FROM` line of every `<variant>/Dockerfile` | Docker Hub or the project's GitHub releases; check the release notes for dropped support of this PHP version, and keep the newest release that still supports it                                                                                                                                                                                                                                                                | one commit each                                                                                   |
| **Node.js** (`node:<v>-<debian>-slim`, `AS node`)                                                                                                                                                                                   | the `FROM` line of every `<variant>/Dockerfile` | the newest Active LTS, with the copied-paths check of the layer ("A runtime the image copies in"): `npm`, and `corepack` while the template links the bundled copy (no `ARG COREPACK_VERSION`). When corepack is missing, the fix is installing it from npm (see [Where corepack comes from](#where-corepack-comes-from)); when a sibling already does, name `/sync-sibling-php-repos` from that sibling as the way to port it. | one commit, with `COREPACK_VERSION` when it has to move along                                     |
| **PHP extensions**: `PHP_EVENT_VERSION`, `PHP_IGBINARY_VERSION`, `PHP_REDIS_VERSION`, `PHP_AMQP_VERSION`                                                                                                                            | `Dockerfile.tmpl`                               | PECL only (`install-php-extensions` downloads from PECL), with the PHP requirement of the release                                                                                                                                                                                                                                                                                                                               | one commit each: `Updated the <name> extension to <v>`                                            |
| **Builder tools**: `XDEBUG_VERSION`, `PCOV_VERSION` (PECL, as the extensions), `FIXUID_VERSION` (GitHub releases of `boxboat/fixuid`), `COREPACK_VERSION` (npm, only when present; its `engines.node` must accept the `node` image) | `Dockerfile.tmpl`                               | as listed                                                                                                                                                                                                                                                                                                                                                                                                                       | one commit each                                                                                   |
| **Check tools**: `HADOLINT_TAG_VERSION` (`task lint`), `GOMPLATE_TAG_VERSION` (`task generate`)                                                                                                                                     | `Taskfile.dist.yml`                             | GitHub releases of `hadolint/hadolint` and `hairyhenderson/gomplate`; verified as check tools in the layer                                                                                                                                                                                                                                                                                                                      | one commit each                                                                                   |

Any other pin with a `# Latest version of ...` comment follows the generic rules of the layer; it doesn't need to be
listed here first.

Changes go where the generator reads them (see
[The Dockerfiles are generated from a template](#the-dockerfiles-are-generated-from-a-template)): the `FROM` images
in every `<variant>/Dockerfile`, everything else in `Dockerfile.tmpl`, followed by `task generate` (or its
[fallbacks](#when-task-generate-cant-run)). The checks of the layer build the **final target** of every variant: the
last `FROM ... AS <target>` of each `<variant>/Dockerfile`, which builds on the other stages (don't hardcode the
target names). The smoke test is `php -v` (the expected PHP version) and `php -m` (the updated extensions are
loaded).

Each sibling repository is updated with its own `/deps:update-project` run, which checks every version against that
repository's PHP version; `/sync-sibling-php-repos` only ports changes and adjusts them.

## Maintained PHP versions

Specsnl maintains an image for **every** PHP image repository in the `specsnl` GitHub organisation, not just the
most recent PHP versions. End-of-life PHP versions (e.g. PHP 7.4) are still maintained as long as their repository
exists. Do not use endoflife.date or any "last N versions" rule to decide which versions are in scope.

A PHP image repository is named `php<major><minor>`: `php` followed by exactly two digits, e.g. `php85`, `php84`,
`php83`, `php80` or `php74`. To list the current set, query the organisation and keep the non-archived repositories
whose name matches `^php[0-9]{2}$`:

```bash
gh repo list specsnl --limit 1000 --no-archived --json name \
    --jq '[.[].name | select(test("^php[0-9]{2}$"))] | sort | reverse | .[]'
```

The PHP image repositories are public, so no authentication is needed to list or clone them. Use the first source
that works, and record which one was used:

1. The `gh` CLI, as above.
2. A GitHub MCP repository search (`org:specsnl php in:name`), with the same name filter.
3. The public GitHub API without authentication:

    ```bash
    curl -fsSL 'https://api.github.com/orgs/specsnl/repos?type=public&per_page=100' \
        | jq -r '[.[] | select(.archived | not) | .name | select(test("^php[0-9]{2}$"))] | sort | reverse | .[]'
    ```

    Add `&page=2`, `&page=3`, … while a page returns 100 repositories.

4. The local sibling directories (see below). Record that the set may be incomplete.

The newest version is the repository with the highest number. If PHP has released a newer version but its Specsnl
repository has not been created yet, that version is not maintained yet: the highest existing repository is the
latest.

## Where can I find the source files on GitHub?

The source files for the PHP images can be found in the repositories that follow the following structure:
`https://github.com/specsnl/php<major><minor>`. For example, for PHP 8.5, the source files are located in
`https://github.com/specsnl/php85`.

## How are the published images named and tagged?

The built images are published to the GitHub Container Registry (GHCR). The current (newer) naming scheme
encodes the variant and build target as path segments under the repository, and uses the tag only for the
version:

`ghcr.io/specsnl/php<major><minor>[/<variant>][/<target>]:<version>`

- `<variant>`: omitted for the FPM variant; otherwise `apache` or `frankenphp`.
- `<target>`: omitted for the `runtime` (production) target; otherwise `builder` (adds development tooling
  such as Composer and Xdebug) or, when the release has one, `builder_nodejs` (builder plus Node.js). See
  [Where Node.js lives](#where-nodejs-lives).
- `<version>`: `latest`, a release tag (e.g. `0.5.5`), `main`, or `pr-<number>`.

Examples for PHP 8.5:

```bash
docker pull ghcr.io/specsnl/php85:latest                      # fpm runtime
docker pull ghcr.io/specsnl/php85/builder:latest              # fpm builder
docker pull ghcr.io/specsnl/php85/builder_nodejs:latest       # fpm builder + Node.js
docker pull ghcr.io/specsnl/php85/apache:latest               # apache runtime
docker pull ghcr.io/specsnl/php85/apache/builder:latest       # apache builder
docker pull ghcr.io/specsnl/php85/frankenphp:latest           # frankenphp runtime
docker pull ghcr.io/specsnl/php85/frankenphp/builder:latest   # frankenphp builder
```

### Where Node.js lives

Node.js (with corepack, so npm, Yarn and pnpm) is either in a **standalone Node.js target**, `builder_nodejs`
(published as `<...>/builder_nodejs`, by some repositories also as `<...>/node`), or **inside the `builder` target**
itself. Which one applies differs per repository and per release, so never assume `builder_nodejs` exists:

- **In an image repository:** the Dockerfile has a standalone Node.js target when it contains a
  `FROM ... AS builder_nodejs` stage. Without one, the stage that copies from the `node` image
  (`COPY --from=node ...`) is `builder`, and `builder` is the image to use for Node.js.
- **For a published version** (e.g. when picking an image for a project): check the Dockerfile of that release —
  the repositories are public, so no authentication is needed:

    ```bash
    dockerfile="$(curl -fsSL "https://raw.githubusercontent.com/specsnl/php<NN>/<tag>/fpm/Dockerfile")" \
        && { grep -q ' AS builder_nodejs$' <<< "$dockerfile" && echo standalone || echo builder; }
    ```

    Use the release tag for a release version, and `main` for `latest` and `main`. When it prints nothing, the
    Dockerfile couldn't be fetched (e.g. the tag doesn't exist): leave the reference unchanged and record it.

Use `<...>/builder_nodejs:<version>` when that version has the standalone target, otherwise
`<...>/builder:<version>`. When migrating a reference to `<...>/builder_nodejs:<version>` (or the legacy
`<...>/node:<version>`) whose version has no standalone target, point it at `<...>/builder:<version>` instead. Don't
rely on an existence check alone here: an old `builder_nodejs:latest` image stays in the registry after the target is
removed, but no longer receives updates.

### Where corepack comes from

The Node.js stage copies `/usr/local/bin/node` and `/usr/local/lib/node_modules` from the `node` image, and uses
corepack to install npm, Yarn and pnpm. Where corepack comes from differs per repository and per release:

- **Bundled**: the stage links the copy shipped with the `node` image
  (`ln -s ../lib/node_modules/corepack/dist/corepack.js /usr/local/bin/corepack`). This only works up to Node.js 24:
  the Node.js 25+ images no longer bundle corepack.
- **Installed from npm**: the stage installs corepack with the npm copied from the `node` image, pinned by
  `ARG COREPACK_VERSION` (with a `# Latest version of corepack: https://www.npmjs.com/package/corepack` comment):

    ```dockerfile
    RUN node /usr/local/lib/node_modules/npm/bin/npm-cli.js install --global \
            --cache /tmp/npm-cache --no-update-notifier --no-audit --no-fund \
            "corepack@$COREPACK_VERSION" \
        && corepack install --global npm@12.x yarn@4.x pnpm@12.x \
        ...
    ```

    npm is called through `npm-cli.js` because the `node` image's bin links aren't copied, and its cache goes to
    `/tmp` so no root-owned files end up in `npm_config_cache`. It works with every Node.js version the pinned
    corepack release supports (its `engines.node`), and is required from Node.js 25 on. Dependabot can't track
    `COREPACK_VERSION`, so it is only bumped by `/deps:update-project` (see
    [Updating the images](#updating-the-images)), like the extension and tool `ARG`s.

A repository installs corepack from npm when `Dockerfile.tmpl` contains `ARG COREPACK_VERSION`; otherwise it links
the bundled copy. Siblings may differ while the change is rolled out (it was introduced in
[specsnl/php85#97](https://github.com/specsnl/php85/pull/97), together with Node.js 26).

### Legacy naming scheme (older)

Older images encoded the variant/target **and** the version together in the tag, joined with dashes,
instead of as path segments:

`ghcr.io/specsnl/php<major><minor>:<variant>-<target>-<version>`

For example, the legacy `ghcr.io/specsnl/php85:builder-latest` is equivalent to the new
`ghcr.io/specsnl/php85/builder:latest`.

Both forms may still be encountered in the wild, but the **path-segment scheme is the newer, preferred
one**. When you come across the legacy dash-in-tag form, treat it as the older convention and migrate it to
the new path-segment form: move the variant/target segments out of the tag into the image path, leaving only
the version (e.g. `latest`) as the tag.

### Verify a migrated reference

Before replacing a reference, check that the new image exists:
`docker buildx imagetools inspect <new-reference>` (or `docker manifest inspect`) exits non-zero when it doesn't.
When the new reference doesn't exist — e.g. an old release tag that was never published under the new scheme, or a
PHP version without a Specsnl repository — leave the old reference unchanged and record it. When the check can't run
(no Docker), migrate only `latest` and `main` references, which exist for every repository, and record the others
as unverified and unchanged.

### Legacy vendor (older)

The images used to be published under the `ilyes512` vendor before moving to `specsnl`. The correct,
current vendor is **`specsnl`**. These older `ilyes512`-vendored images predate the path-segment scheme, so
they use the legacy dash-in-tag naming — for example `ghcr.io/ilyes512/php85:builder-latest`. When you
encounter such a reference, migrate it in-place to **both** the current vendor and the new path-segment
scheme: `ghcr.io/ilyes512/php85:builder-latest` becomes `ghcr.io/specsnl/php85/builder:latest`. Verify the new
reference first, as described in [Verify a migrated reference](#verify-a-migrated-reference).

## How to find sibling images on GitHub

The siblings of a PHP image repository are **all other** PHP image repositories in the organisation (see
[Maintained PHP versions](#maintained-php-versions)), and they follow the same URL pattern described above. For
example, if you are looking at the `php85` repository and the organisation contains `php85`, `php84`, `php83` and
`php74`, the siblings are `https://github.com/specsnl/php84`, `https://github.com/specsnl/php83` and
`https://github.com/specsnl/php74`.

## How to find sibling images locally

If you are working locally in one of the PHP image repositories and want to find the sibling images for other PHP
versions, look for directories named `php<two digits>` in the same parent directory. For example, if you are in the
`php85` repository, check whether `php84`, `php83`, `php74` and any other `php<NN>` directories exist alongside it.
Verify each one by checking its git remote URL (it must point to `specsnl/php<NN>`) or by reading its README. A
remote that points to the old `ilyes512/php<NN>` repository is the same repository: it moved to `specsnl` and GitHub
redirects the old URL. Use it as-is, don't change the remote, and mention the outdated remote in the result.

Compare the local directories with the organisation's list of repositories: a sibling that exists on GitHub but not
locally can be cloned next to the others: `git clone https://github.com/specsnl/php<NN> ../php<NN>` (the
repositories are public, so this works without `gh`). When `../php<NN>` already exists but isn't that repository,
leave it untouched and clone to `../specsnl-php<NN>` instead. A local `php<NN>` directory without a matching
repository in the organisation is not a sibling.
