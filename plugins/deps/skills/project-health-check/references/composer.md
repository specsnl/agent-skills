# Composer layer

The PHP part of the `project-health-check` skill (`../SKILL.md`). It applies when the repository tracks a
`composer.json`. Run every command through `code:executing-commands` and its PHP reference.

## Manifests

`composer.json` and `composer.lock`.

## Platform

`config.platform.php` and `require.php` of `composer.json`, and the runtime PHP of the image or container the commands
run in (`php --version`). Note when they disagree. The framework: `laravel/framework`, `symfony/framework-bundle` (or
the `symfony/*` packages) and their locked versions.

## Lock file sync

`composer validate --no-check-publish` reports "The lock file is not up to date".

## Install

The Composer commands below use `--locked`, so they don't need `vendor/`. A library without any `composer.lock` (not
even an untracked one) gets one from `composer install`: like `vendor/`, it is untracked state. Delete it at the end
when this run created it, and note in the report that the library's versions are the latest its constraints allow
today.

## Security audit

`composer audit --locked --abandoned=report` (`task composer:cmd:audit -- --locked --abandoned=report` in Specs
projects). Add `--format=json` when the output needs parsing. This also lists abandoned packages.

- **Why:** `composer why <package> --locked`.
- **Inside the constraints:** a fixed version that the `composer.json` constraint allows.

Composer 2.9+ refuses to install versions with known advisories by default (`policy.advisories.block`). When a
resolution in a later phase fails on an advisory, that is a security finding too, not a tool failure.

## Minor and patch updates

`composer outdated --locked --direct --minor-only` (minor and patch updates).

## Major candidates

`composer outdated --locked --direct --major-only`. Packagist names each package's source repository, for the version
path.

Families that release together: e.g. `symfony/*`, `phpunit/phpunit` + `brianium/paratest`, `laravel/*` first-party
packages.

## Usage footprint

Imported namespaces and classes (`use Vendor\Package\…`), config files (`config/*.php`), service providers and
bundles, facade and helper calls. Codemods: Rector rule sets (`rector/rector`'s and the framework's sets).

## Compatibility

- `composer why-not --locked <package> <target-version>` lists the installed packages that block the target. The
  first line (`__root__ - requires …`) is the project's own constraint; the blockers are the lines after it.
- Check the PHP requirement of the target (`composer show <package> <target-version> --available`, the `php` entry of
  its `requires`) against the platform from Phase 0. When it needs a newer PHP, `composer why-not --locked php
  <required-php>` lists the packages that keep the project on the current PHP.
- Confirm the resolution without writing anything:
  `composer require <package>:^<N> --dry-run --with-all-dependencies --no-scripts`. Add `--dev` for a `require-dev`
  package, and list every package of a group in one command. Composer reverts `composer.json` itself; the manifest
  guard checks it.

## Blockers

Packagist's `abandoned` flag (`composer audit --abandoned=report`, `composer show <package> --available`).

## Language and framework majors

Don't analyse `laravel/framework`, the `symfony/*` framework packages or the `php` constraint in depth. Hand off:

- **Laravel:** to the `laravel:upgrade-laravel` skill when it is available; otherwise recommend a dedicated Laravel
  upgrade (one major at a time, following the official upgrade guide) in the next steps.
- **Symfony and PHP:** recommend a dedicated upgrade in the next steps.

## Reduction

- **Unused:** `shipmonk/composer-dependency-analyser` or `icanhazstring/composer-unused`, installed in a scratch
  directory inside the container (e.g. `composer --working-dir=/tmp/tools require --dev <tool>`, then run
  `/tmp/tools/vendor/bin/<tool>` from the project). Both need an installed `vendor/`: when there is none, skip the
  tool and rely on the search. Watch for dynamic usage in service container bindings and Blade or Twig templates.
- **Built-ins:** e.g. `symfony/polyfill-php8x` when the platform PHP already provides those functions, helper or
  collection libraries next to Laravel.

## End-of-life products

`php`, `laravel`, `symfony`.
