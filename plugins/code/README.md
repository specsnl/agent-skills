# Code plugin

Cross-language code authoring conventions — the rules that apply whatever the stack is. Language- or
framework-specific guidance lives in its own plugin.

## Installation

Claude: `claude plugin install code@specs`

## Requirements

A skill that misses a tool takes the fallback named below or in the skill itself, or skips that part and reports
it (see the `code:autonomous-execution` skill).

| Tool                                                         | Needed for                                                                                                                                                                                                                             |
|--------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| [Docker](https://docs.docker.com/get-started/get-docker/)    | `executing-commands`: project commands run in the project's containers or a pinned `docker run`, and on the host only as a last resort. `autofix-markdown-tables`: the formatter, when the project has no task or formatter of its own |
| [Task](https://taskfile.dev/)                                | `executing-commands` and `autofix-markdown-tables`, when the project has a Taskfile. Without it they run the commands of the task definitions themselves                                                                               |
| [`gh`](https://cli.github.com/), logged in (`gh auth login`) | `autonomous-execution`, to file a skill-gap issue (without it the drafted issue goes into the result); `executing-commands`, to look up the latest Specsnl PHP image tag                                                               |
| `git`                                                        | `code-comments`, to sweep the diff                                                                                                                                                                                                     |

## Skills

**code-comments**:  
Decide whether a comment is warranted *before* writing one, in any language. The default is no
comment: code and naming explain themselves, and a comment must carry information the code cannot.
Covers the short allowlist (why-not-what, workarounds, non-obvious consequences, subtle algorithms,
public API contracts, agreed TODOs), the ban list (restating the code, duplicating one rationale
across every site it touches, section banners, redundant docblocks, diff/session narration,
commented-out code, comments compensating for a bad name), style rules, and a pre-finish sweep of
the diff. Local convention in the file always wins.

**autonomous-execution**:  
The shared "never dead-end" convention for every skill and command, so autonomous runs (headless, CI,
scheduled, background) always carry the work forward. Resolve a blocker safely or skip only the
affected part, ask only when someone can answer (with an autonomous default for every question),
respect the hard limits (never destroy others' work, never weaken checks, never publish secrets),
record decisions in the result, and file sanitized "skill gap" issues for situations a skill doesn't
cover yet.

**autofix-markdown-tables**:  
Automatically detect and fix misaligned markdown tables across all `.md` files in the project.
Prefers the project's own task (`task md:fix-tables` / `task md:fixstyle` in Specs projects) or
markdown formatter (e.g. Prettier), and falls back to running `markdown-table-formatter` via Docker
when the project has neither. Always review the diff afterwards to confirm only whitespace/padding
changed — no content should be altered.

**executing-commands**:  
REQUIRED before running any project command, in any stack. Decides how each command runs: a project task,
the Taskfile's Compose wrapper, Docker Compose, a pinned `docker run`, or as a last resort the host, and maps
the Specs task names to the project's own equivalents. The stack specifics live in its references:
`references/php.md` (the `php` service, the Specsnl PHP images and `fixuid`, Composer credentials, the
Laravel template's tasks), `references/go.md` (the Go template's tasks and services, the `golang` image, the
Go caches and toolchain) and `references/node.md` (npm, pnpm or yarn detection and the command map).
