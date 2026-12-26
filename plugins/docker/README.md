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

**sync-sibling-php-repos**:  
Synchronize sibling PHP repositories by propagating relevant commits from the current repository.

Claude: `/sync-sibling-php-repos`
