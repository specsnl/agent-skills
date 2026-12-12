# Composer layer

The PHP part of the `update-project` skill (`../SKILL.md`). It applies when the repository tracks a
`composer.json`. Run every command through the `php:executing-commands` skill of the `php` plugin, on top of
`code:executing-commands` (see "Skills this one builds on" in `../SKILL.md` when they aren't installed).

## Detect

1. **Framework:** `laravel/framework`, `symfony/framework-bundle`, or none (check `require` in `composer.json`).
   Steps marked **Laravel only** run only when `laravel/framework` is a dependency.
2. **Library or application:** the project is a library when `composer.json` has `"type": "library"` and/or there
   is no committed `composer.lock` (`git ls-files composer.lock` prints nothing).

## Specs conventions

A Specs PHP project has a Taskfile with the Specs namespaces `composer:*` and `dc:run:*`, plus a Node package
manager namespace (`npm:*`, `pnpm:*` or `yarn:*`) when there is a `package.json` (check `task --list`). Note in
particular whether `composer:update` and `setup:auth` exist. Older Specs projects may use the previous
`composer:run:*` / `npm:run:*` / `composer:do:*` naming — use whatever `task --list` shows.

## Command reference

| Action                       | Specs template task       | Other projects                            |
|------------------------------|---------------------------|-------------------------------------------|
| Install from the lock file   | `task composer:install`   | `composer install`                        |
| Update Composer dependencies | `task composer:update`    | `composer update --with-all-dependencies` |
| Raw Composer command         | `task composer:cmd:<cmd>` | `composer <cmd>`                          |
| Run the project checks       | `task checkall`           | the checks of [Checks](#checks)           |

## Credentials

If the `composer.json` file contains a repositories section with private repositories (like Filament), make sure
Composer has credentials for them: an `auth.json` file in the project root, or Composer's global auth
(`COMPOSER_AUTH`, `~/.composer/auth.json`) when the project runs Composer on the host. If there are none, use
`COMPOSER_AUTH` when it is set in the environment (pass it through by name, never print it). Otherwise skip the
Composer update and the Composer audit, continue with the others, and report the missing credentials — suggesting
`task setup:auth`, or the project's equivalent, to create the `auth.json`.

## Install from the lock files

`composer install` (`task composer:install`, or `task refresh` for the whole project in Specs projects).

## Checks

Invoke the `php:php-checks` skill to find them: the Taskfile (`task checkall` in Specs projects), the composer
scripts (`composer run-script --list`) and the CI workflows (via `github:ci-green-check`'s discovery). The PHP
specifics of the fix loop in Phase 3 of `../SKILL.md`:

- **Style:** run the project's style fixer (e.g. `task composer:script:fixstyle`, phpcbf, `php-cs-fixer fix` or
  `pint`) to automatically fix them. If that does not work, fix the style issues manually.
- **Static analysis** (PHPStan, Larastan, Psalm): fix the code. Never add the issues to a baseline file or add
  annotations like `@phpstan-ignore` or `@psalm-suppress`.
- **Tests** (PHPUnit, Pest): fix the failures. Never skip tests.

## Update

One step: **Composer dependencies**, following the procedure of Phase 3 in `../SKILL.md`.

1. Update Composer dependencies with all dependencies (`composer update --with-all-dependencies`; in Specs projects
   `task composer:update`, which runs it inside the PHP container).
2. Run the project checks (see [Checks](#checks)) and fix what fails, as in Phase 3 of `../SKILL.md`. This step
   runs the project checks, so it is skipped when the environment can't be prepared.
    - **Hold back the culprit** when the failures can't be fixed: find the package whose update causes them
      (e.g. restore `composer.lock` and update in groups, re-running the failing check). Then update everything
      else and keep the culprit at its locked version with a temporary constraint:
      `composer update --with-all-dependencies --with <vendor/package>:<locked-version>`. Commit what passes, and
      list each held-back package with the errors it caused in the PR body. When no culprit can be isolated, isolate
      the step instead.
3. **Libraries without a committed `composer.lock`:** the update produces nothing to commit. The checks in step 2
   still run, so the test suite runs against the updated dependencies. Also check whether the `composer.json`
   constraints still allow the latest major versions (`composer outdated --direct --major-only`, or
   `task composer:cmd:outdated -- --direct --major-only`). Do not change the constraints; report every dependency the
   constraints exclude to the user as a suggestion. Then skip the commit step and move on.
4. Check git status for all changed or newly tracked files resulting from the update. Group them by purpose:
    - Stage only files directly related to the Composer update (e.g., `composer.lock`, `vendor/` when it is
      tracked) and commit. **Laravel only:** package assets republished by the update (e.g. `public/vendor/*`
      refreshed by `vendor:publish` in the composer scripts) belong in this commit too. Commit message:
      `<type>(deps): Updated Composer dependencies`.
    - For any remaining unrelated files (e.g., `AGENTS.md`, skill files, markdown docs updated as a side-effect),
      create a separate commit per logical group with a descriptive message that reflects what those changes are
      (e.g., `docs: Updated AGENTS.md`).
5. If there are no changes, skip the commit step and move on.

PR body bullet: `Updated Composer dependencies`.

## Image rules (Phase 4)

- **Specsnl PHP base images** (`ghcr.io/specsnl/php<major><minor>...`, typically the `FROM` lines in
  `php/Dockerfile`) use two naming conventions. The **newer, preferred** convention encodes the variant
  and build target as path segments, with only the version in the tag:
  `ghcr.io/specsnl/php<major><minor>[/<variant>][/<target>]:<version>`
  (e.g. `ghcr.io/specsnl/php85/builder:latest`). The **legacy** convention encoded the variant/target and
  version together in the tag, joined with dashes:
  `ghcr.io/specsnl/php<major><minor>:<variant>-<target>-<version>`
  (e.g. `ghcr.io/specsnl/php85:builder-latest`). If you find a Specsnl image still using the legacy
  dash-in-tag form, **migrate it in-place to the new path-segment form** — move the variant/target
  segments out of the tag into the image path, leaving only the version (e.g. `latest`) as the tag. This
  migration is a change in its own right even when the version (e.g. `latest`) does not change.
- **Specsnl Node.js images.** The standalone Node.js target (`<...>/builder_nodejs`, by some repositories
  also published as `<...>/node`) is being merged into `builder`, which then contains Node.js itself. Look
  for references to these images in the scanned files and also in the Taskfiles and in the `container:` /
  `image:` keys of the CI workflows. Once Phase 4 has picked the target version of such a reference, check
  whether that version still has the standalone target, as described in "Where Node.js lives" of the
  `php-images` skill of the `docker` plugin (fetch the release's `fpm/Dockerfile` and look for
  `AS builder_nodejs`). When it doesn't, rewrite the reference to `<...>/builder`, keeping the variant (e.g.
  `ghcr.io/specsnl/php85/builder_nodejs:latest` → `ghcr.io/specsnl/php85/builder:latest`). Like the legacy
  tag migration, this is a change in its own right even when the version does not change. Don't decide
  from the registry alone: the old `builder_nodejs` images stay published but no longer receive updates.
  When the Dockerfile can't be fetched, leave the reference unchanged and record it in the report.
- The version of a Specsnl PHP image comes from the GitHub Releases of `specsnl/php<major><minor>`. Never move it to
  another PHP minor or major version: a PHP upgrade is a project of its own.

## Audit and outdated (Phase 7)

1. Run `composer audit` (`task composer:cmd:audit` in Specs projects) and summarize the results.
2. Run `composer outdated --direct --major-only` (`task composer:cmd:outdated -- --direct --major-only` in Specs
   projects) to check for any major updates that are available for direct dependencies. If there are any, create a
   summary and suggest to the user to update those as well.
3. For the full audit and major-version analysis, point the user to the `/php:project-health-check` command.

## Dependabot

`composer.json` → `composer`, in the directory containing the file.
