---
description: Update Specsnl PHP images in isolated commits (alias of /deps:update-project).
name: update-php-images
---

# Goal

This command moved to the `deps` plugin: `deps:update-project` updates the Specsnl PHP image repositories with its
Docker image layer, plus the PHP-specific rules in "Updating the images" of the `php-images` skill of this plugin.
Invoke the `deps:update-project` skill and follow it, with the arguments given to this command.

When the `deps` plugin isn't installed, don't stop: tell the user to install it (`claude plugin install deps@specs`),
and record in the result that no update ran.
