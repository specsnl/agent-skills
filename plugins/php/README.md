# PHP plugin

PHP-generic skills, instructions, commands/prompts are located in this plugin. They work for any PHP
project — Laravel and Symfony apps, Composer packages, plain-PHP services — and follow the Specs
conventions (Taskfile, `ghcr.io/specsnl/*` images) when the project is a Specs project.

## Installation

Claude: `claude plugin install php@specs`

## Skills

**executing-commands**:  
REQUIRED: Execute this skill before running ANY project commands in a PHP project (composer, npm/pnpm/yarn,
php, artisan, docker, etc.). It is the PHP layer of the `executing-commands` skill of the `code` plugin, which
decides how each command runs (a project task, the Taskfile's Compose wrapper, Docker Compose, a pinned
`docker run`, or as a last resort the host) and detects the Node package manager. This skill adds the PHP
specifics: the `php` service, the Specsnl PHP images, `fixuid`, Composer credentials and the Specs Laravel
template's tasks.

**php-checks**:  
Prepare the environment and run the PHP quality tools of a project locally — code style
(PHP_CodeSniffer / PHP-CS-Fixer / Pint), static analysis (PHPStan / Psalm), tests (PHPUnit / Pest),
Rector, the dependency audits and the markdown linter — discovered from the Taskfile, the
`composer.json` scripts and `require-dev`. Laravel-only tools (Larastan, `ide-helper`, `artisan`)
are used only when `laravel/framework` is a dependency. This is the PHP layer of the
`ci-green-check` skill in the `github` plugin, which owns check discovery, the fix loop, and the
final report.

## Commands

**project-health-check**:  
Analyse the dependency health of a PHP project without changing it, for both Composer and the Node packages:
security audits, available minor and patch updates, a deep analysis of major upgrades (version path, usage footprint,
blockers, replacements, suggested upgrade groups) and dependency reduction. Writes a Markdown report to
`.ai/reports/` and summarizes it.

Claude: `/php:project-health-check`

**update-project**:  
Alias of the `update-project` skill of the [`deps@specs`](../deps/README.md) plugin, which updates the
dependencies of PHP, Go and Node projects in isolated commits. Kept so `/php:update-project` keeps
working; prefer `/deps:update-project`.

Claude: `/php:update-project`
