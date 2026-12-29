# agent-skills

This repo is a Claude Code plugin marketplace. Each plugin under `plugins/<name>/`
bundles some combination of skills, commands, MCP servers, hooks, and agents.

## Keep plugin READMEs in sync

Every plugin's `README.md` must accurately list all the elements the plugin
currently contains — skills, commands, MCP servers, hooks, agents, or anything
else it ships. Whenever you add, remove, or rename any of these inside a
plugin (e.g. a new skill directory under `plugins/<name>/skills/`, a new
command under `plugins/<name>/commands/`, a hook, an MCP server, an agent),
update that plugin's `README.md` in the same change so it never drifts from
what's actually in the plugin directory.

## Keep the required tools in sync

Every plugin's `README.md` has a `## Requirements` section: the tools its skills, commands and hooks call that
don't come with Claude Code (`gh`, `jq`, Docker, Task, an MCP server, …), what needs each one and the fallback when
it is missing. Whenever a change makes a plugin start or stop needing a tool, or changes what happens without it,
update that section in the same change, and the `Required tools` column of the root `README.md` when the tool is
one the plugin can't do its main work without.

## Keep the root README in sync

The root `README.md` plugins table must list every plugin declared in
`.claude-plugin/marketplace.json`. Whenever a plugin is added, removed, or
renamed in the marketplace manifest, update the root `README.md` table to
match.

## Keep plugin descriptions in sync

Each plugin declares its `description` in two places: its own
`plugin.json` (or `.claude-plugin/plugin.json`) and its entry in the root
`.claude-plugin/marketplace.json`. The CLI reads the description from
`marketplace.json`, so both must always carry the same text. Whenever you
change a plugin's description, update it in both files.

## Plugin versions

A plugin's `version` lives only in its `plugins/<name>/.claude-plugin/plugin.json`, never in its
`.claude-plugin/marketplace.json` entry, so other marketplaces that reference the plugin pick up the same version.
Claude Code prefers the `plugin.json` value and `claude plugin validate` flags a version set in both places. The
pre-commit hook and the `Bump plugin version` workflow bump the patch version through `.githooks/bump-versions.sh`
whenever a plugin changes, so don't bump it by hand unless you want a minor or major release.

## The private marketplace mirrors this one

The private `specs-private` marketplace (`specsnl/agent-skills-private`) lists every plugin of this marketplace as a
remote entry. Version bumps and other changes inside a plugin reach it without any action. After merging a change
that adds, removes or renames a plugin, or changes a plugin's description, run the `general:sync-public-plugins`
skill (`task marketplace:sync`) in `specsnl/agent-skills-private`.

## The skill list in context is authoritative

The skill list in your context decides which skills are available. Never conclude from a filesystem search that a
skill doesn't exist; the root `README.md` (Troubleshooting) says where plugin skills live on disk.

## Skills and commands never dead-end

New and changed skills and commands must not end in "stop and ask" or "abort". Every stop needs an explicit
resolution, a guardrail skip (skip the affected part, continue with the rest, record it), or the skill-gap
fallback. Every question needs an autonomous default written next to it. Follow and reference the
`code:autonomous-execution` skill (`plugins/code/skills/autonomous-execution/SKILL.md`).

## Deprecating and removing skills and commands

Never delete a skill or command that has been released without a deprecation period: other projects' CLAUDE.md
files, other skills and users' habits still name it.

1. **Ship the replacement first**, and point every reference in this repo at it in the same change (skills,
   commands, READMEs).
2. **Turn the old one into a thin alias** under its old name. Its `description` says "Alias of `<plugin>:<name>`"
   and stays short, so it doesn't compete with the replacement when Claude picks a skill. The body only invokes the
   replacement, plus a fallback for when the replacement's plugin isn't installed: a minimal way to carry on and a
   recommendation to install the plugin, never a dead end. Mark it as an alias in the plugin README.
3. **Open an issue for the removal** that lists the aliases, their replacements and what to check before removing
   them, and link it from the plugin README. Give commands that users type a longer period than skills that only
   Claude invokes.
4. **Remove** the directory and its README entry, search the repo for the old name, and bump the plugin's minor
   version by hand (a removal is a breaking change). When the whole plugin goes, also remove its
   `.claude-plugin/marketplace.json` entry and root README row, and sync the private marketplace (see above).

## Formatting tables

After editing any markdown table in this repo, use the
`code:autofix-markdown-tables` skill to keep columns properly padded and
aligned. It runs this repo's `md:fix-tables` task.

## Markdown linting

Every `.md` file is linted with `markdownlint-cli2` (config in
`.markdownlint-cli2.yaml`), and the `Markdown` workflow enforces it in CI.
After editing markdown, run:

```bash
task md:checkstyle   # lint only
task md:fixstyle     # align tables, then apply autofixable lint rules
```
