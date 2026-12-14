---
name: executing-commands
description: >
  Decide how to run project commands (composer, npm/pnpm/yarn, php, artisan, docker) in a PHP project. Alias of the
  `code:executing-commands` skill and its PHP reference, kept for skills, CLAUDE.md files and users that name
  `php:executing-commands`.
---

# Executing commands — PHP

This skill moved: invoke the `code:executing-commands` skill and follow it together with its PHP reference
(`references/php.md`), which holds the `php` service, the Specsnl PHP images, `fixuid`, Composer credentials and the
Specs Laravel template's tasks.

When the `code` plugin isn't installed, don't stop: prefer a Taskfile task, then `task dc:run:php -- <command>`, then
`docker compose run --rm php <command>`, and run on the host only when no container route exists. Recommend installing
the plugin in the result (`claude plugin install code@specs`).
