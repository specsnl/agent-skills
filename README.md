# specsnl/agent-skills

Specs Claude Code (marketplace) plugins.

## Installation instructions

Claude: `claude plugin marketplace add specsnl/agent-skills`

The marketplace namespace is `specs`. So after adding this marketplace you will be able to install specific plugins using:

- `claude plugin install <plugin>@specs`.

## Plugins

| Plugin Name        | Description                                                                                                                    | Required tools                     |
|--------------------|--------------------------------------------------------------------------------------------------------------------------------|------------------------------------|
| laravel@specs      | A Specs Laravel specific plugin                                                                                                | `git`, `gh`, Node, Docker          |
| deps@specs         | A Specs plugin for updating and analysing project dependencies across stacks (PHP, Go, Node, OpenTofu, Docker, GitHub Actions) | `git`, `gh`, `jq`, `curl`, Docker  |
| docker@specs       | A Specs Docker specific plugin                                                                                                 | `git`, `gh`, Docker, Task          |
| linear@specs       | A Specs plugin for creating Linear issues from raw client input and completing Linear milestones end-to-end                    | A Linear MCP server, `git`, `gh`   |
| code@specs         | A Specs plugin with cross-language code authoring conventions                                                                  | `git`, `gh`, Docker                |
| github@specs       | A GitHub-specific plugin for Specs                                                                                             | `git`, `gh`, `jq`                  |
| herdr@specs        | A Specs plugin for driving the Herdr app and herdr-core (hc)                                                                   | The Herdr app, `hc`                |
| specs-cli@specs    | A Specs plugin for projects scaffolded with the specs CLI and its templates                                                    | `specs`, `git`                     |
| crit@specs         | Review and comment on plans, code diffs, and frontend elements, then send feedback directly to your agent.                     | The `crit` CLI                     |
| git-workflow@specs | Atomic-commit Git workflow skills: amend/fixup, conflict resolution, reflog undo, bisect debugging                             | `git`                              |
| gh-stack@specs     | Manages stacked PRs and splits multi-part work into reviewable branches with the gh-stack GitHub CLI extension                 | `gh` with the `gh stack` extension |

The last column names the tools a plugin can't do its main work without. Each plugin's README lists all of them
under **Requirements**, with what needs them and what happens when one is missing: [laravel](plugins/laravel/README.md),
[deps](plugins/deps/README.md), [docker](plugins/docker/README.md), [linear](plugins/linear/README.md),
[code](plugins/code/README.md), [github](plugins/github/README.md), [herdr](plugins/herdr/README.md) and
[specs-cli](plugins/specs-cli/README.md). `crit`, `git-workflow` and `gh-stack` live in their own repositories; see
[Recommended tools](#recommended-tools) for how to install what `crit`, `gh-stack` and `herdr` need.

## Troubleshooting

Can't find an installed skill on disk? Claude Code keeps the skills of marketplace plugins in
`~/.claude/plugins/cache/<marketplace>/<plugin>/<version>/skills/`, not in `~/.claude/skills/` or `.claude/skills/`.
`<version>` is a commit hash for plugins without a version, such as `gh-stack`.

## Reference these plugins from another marketplace

Each plugin carries its own `version` in `plugins/<plugin>/.claude-plugin/plugin.json`, so another marketplace can
list a plugin from this repository without tracking its version. Leave `version` out of the entry:

```json
{
    "name": "code",
    "source": {
        "source": "git-subdir",
        "url": "specsnl/agent-skills",
        "path": "plugins/code"
    }
}
```

## Recommended tools

- **[codebase-memory-mcp](https://github.com/DeusData/codebase-memory-mcp)** (`github@specs`) — Optional. A local MCP server that keeps a graph of a codebase: definitions, callers and callees. When it is installed under the name `codebase-memory-mcp`, the `review-pr` skill indexes the code under review first, and its reviewers look up the callers of changed code in that graph instead of with a text search. Without it the review works the same, with Grep. See its [README](https://github.com/DeusData/codebase-memory-mcp#readme) for the installation.
- **[crit](https://crit.md)** (`crit@specs`) — Review and comment on plans, code diffs, and frontend elements, then send feedback directly to your agent. Requires the `crit` CLI binary to be installed separately:
  - macOS: `brew install crit`
  - See [crit.md](https://crit.md) for other installation methods (Go, Nix, Windows).
- **[gh-stack](https://github.com/github/gh-stack)** (`gh-stack@specs`) — The skill drives the `gh stack` GitHub CLI extension, so both the CLI and the extension must be installed separately:
  - macOS: `brew install gh` — see [cli.github.com](https://cli.github.com/) for other platforms
  - `gh auth login` (once, if you haven't already)
  - `gh extension install github/gh-stack`
- **[Herdr](https://herdr.dev)** (`herdr@specs`) — The skill drives the Herdr app (`herdr-app`) and herdr-core (`hc`), so both must be installed separately: see [herdr.dev](https://herdr.dev).

## Tasks

Check out the complete list using `task --list`.
