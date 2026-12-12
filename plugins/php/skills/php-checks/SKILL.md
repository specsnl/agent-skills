---
name: php-checks
description: >
  Run the PHP quality tools of a project locally — code style (PHP_CodeSniffer / PHP-CS-Fixer / Pint), static
  analysis (PHPStan / Larastan / Psalm), tests (PHPUnit / Pest), Rector and the markdown linter. Alias of the PHP
  reference of the `github:ci-green-check` skill, kept for skills and users that name `php-checks`. Triggers when
  the user says "run checkall", "run phpstan", "run phpcs" or "run the tests" in a PHP repository.
---

# PHP checks

This skill moved: invoke the `github:ci-green-check` skill and follow its PHP reference
(`references/php.md`), which holds the environment setup and the exact tool commands.

When the `github` plugin isn't installed, don't stop: run `task checkall` when the Taskfile has it, otherwise the
project's composer scripts (`composer run-script --list`) and the check steps of its CI workflows, through the
`code:executing-commands` skill. Never weaken a check to get it green. Recommend installing the plugin in the result
(`claude plugin install github@specs`).
