# Docker plugin

All Specs Docker related skills, instructions, commands/prompts are located in this plugin.

## Installation

Claude: `claude plugin install docker@specs`

## Skills

**php-images**:  
General knowledge about Specsnl PHP Docker images: what they are, their repository structure and variants,
the PHP-specific rules for updating their pins (used by `/deps:update-project`), which PHP versions are maintained,
and how to locate sibling images on GitHub and locally.

## Commands

**update-php-images**:  
Alias of the `update-project` skill of the [`deps@specs`](../deps/README.md) plugin, which now updates the PHP image
repositories with its Docker image layer and the rules of the `php-images` skill. Kept so `/docker:update-php-images`
keeps working; prefer `/deps:update-project`. The alias will be removed in a later release ([#109](https://github.com/specsnl/agent-skills/issues/109)).

Claude: `/docker:update-php-images`

**sync-sibling-php-repos**:  
Synchronize sibling PHP repositories by propagating relevant commits from the current repository.

Claude: `/sync-sibling-php-repos`
