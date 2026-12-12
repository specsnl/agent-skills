---
name: update-project
description: Update dependencies of PHP projects using isolated commits (alias of /deps:update-project).
---

# Goal

This command moved to the `deps` plugin, which updates the dependencies of PHP, Go and Node projects alike. Invoke
the `deps:update-project` skill and follow it, with the arguments given to this command.

When the `deps` plugin isn't installed, don't stop: tell the user to install it (`claude plugin install deps@specs`),
and record in the result that no update ran.
