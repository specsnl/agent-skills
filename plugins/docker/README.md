# Docker plugin

All Specs Docker related skills, instructions, commands/prompts are located in this plugin.

## Installation

Claude: `claude plugin install docker@specs`

## Requirements

A skill that misses a tool takes the fallback named below or in the skill itself, or skips that part and reports
it (see the `code:autonomous-execution` skill).

| Tool                                                                                        | Needed for                                                                                                                                                                         |
|---------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `git`                                                                                       | The skill and the command                                                                                                                                                          |
| [Task](https://taskfile.dev/) and [Docker](https://docs.docker.com/get-started/get-docker/) | `php-images` and `sync-sibling-php-repos`: `task generate` regenerates the Dockerfiles. Falls back to a `gomplate` binary without Docker, and to a plain `docker run` without Task |
| [`gh`](https://cli.github.com/), logged in (`gh auth login`)                                | `php-images`, to find the sibling image repositories. Falls back to a GitHub MCP server, then to `curl` and `jq`                                                                   |

## Skills

**php-images**:  
General knowledge about Specsnl PHP Docker images: what they are, their repository structure and variants,
the PHP-specific rules for updating their pins (used by `/deps:update-project`), which PHP versions are maintained,
and how to locate sibling images on GitHub and locally.

## Commands

**sync-sibling-php-repos**:  
Synchronize sibling PHP repositories by propagating relevant commits from the current repository.

Claude: `/sync-sibling-php-repos`
