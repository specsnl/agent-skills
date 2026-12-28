# Laravel plugin

All Specs Laravel related skills, instructions, commands/prompts are located in this plugin.

## Installation

Claude: `claude plugin install laravel@specs`

The PHP-generic parts live in cross-language skills with a PHP reference: `executing-commands` in the
[`code@specs`](../code/README.md) plugin, `ci-green-check` (the PHP checks) in the
[`github@specs`](../github/README.md) plugin, and `update-project` and `project-health-check` in the
[`deps@specs`](../deps/README.md) plugin.

## Requirements

A skill that misses a tool takes the fallback named below or in the skill itself, or skips that part and reports
it (see the `code:autonomous-execution` skill).

| Tool                                                                                        | Needed for                                                                                                            |
|---------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------|
| `git` and [`gh`](https://cli.github.com/), logged in (`gh auth login`)                      | `fix-translations`, which commits and opens a pull request through the `github` plugin (`create-commit`, `create-pr`) |
| Node with npm, pnpm or yarn, and Playwright                                                 | `e2e-filament-multitenant`, in the project the tests are written for                                                  |
| [Docker](https://docs.docker.com/get-started/get-docker/) and [Task](https://taskfile.dev/) | Running the project's own commands (the `code:executing-commands` skill), such as `task e2e:docker:test`              |

## Skills

**fix-translations**:  
Find, fix, or translate source-language values in the Laravel translation files (`lang/{locale}/*.php`
and `lang/{locale}.json`). Scans them for untranslated values, translates them to the target
language, fixes errors and typos, commits the changes, and opens a PR — preserving `|` plural
syntax, `:placeholder` tokens, Blade fragments, and array/JSON keys.

**coding-style**:  
The Specs Laravel coding style for writing or changing PHP: `declare(strict_types=1)`, typed
parameters, returns and properties, `final`/`readonly` classes (with `dg/bypass-finals` for mocking,
and testability over the keyword), dependency injection over facades over helpers, and PHPUnit
instead of Pest. Ends with a sweep of the diff before finishing.

**e2e-filament-multitenant**:  
Write, expand, or structure Playwright end-to-end tests for a Laravel + Filament
(Spatie-permission) application, especially multi-tenant apps with several panels/roles. Covers the
per-role storageState auth model, shared helpers, a per-role coverage matrix (CRUD / state-machine
workflows / permission boundaries / tenant isolation), a deterministic test-data strategy, the CI
job recipe, and Filament-specific selector conventions.
