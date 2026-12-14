# specsnl/agent-skills

Specs Claude Code (marketplace) plugins.

## Installation instructions

Claude: `claude plugin marketplace add specsnl/agent-skills`

The marketplace namespace is `specs`. So after adding this marketplace you will be able to install specific plugins using:

- `claude plugin install <plugin>@specs`.

## Plugins

| Plugin Name        | Description                                                                                                          |
|--------------------|----------------------------------------------------------------------------------------------------------------------|
| laravel@specs      | A Specs Laravel specific plugin                                                                                      |
| php@specs          | A PHP-specific plugin for Specs                                                                                      |
| deps@specs         | A Specs plugin for updating and analysing project dependencies across stacks (PHP, Go, Node, Docker, GitHub Actions) |
| docker@specs       | A Specs Docker specific plugin                                                                                       |
| linear@specs       | A Specs plugin for creating Linear issues from raw client input                                                      |
| code@specs         | A Specs plugin with cross-language code authoring conventions                                                        |
| github@specs       | A GitHub-specific plugin for Specs                                                                                   |
| herdr@specs        | A Specs plugin for driving the Herdr app and herdr-core (hc)                                                         |
| git-workflow@specs | Atomic-commit Git workflow skills: amend/fixup, conflict resolution, reflog undo, bisect debugging                   |
| gh-stack@specs     | Manages stacked PRs and splits multi-part work into reviewable branches with the gh-stack GitHub CLI extension       |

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
