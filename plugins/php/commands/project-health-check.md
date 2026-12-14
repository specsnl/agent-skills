---
name: project-health-check
description: Analyse the dependency health of a PHP project without changing it (alias of /deps:project-health-check).
---

# Goal

This command moved to the `deps` plugin, which analyses PHP, Go and Node projects alike. Invoke the
`deps:project-health-check` skill and follow it, with the arguments given to this command.

When the `deps` plugin isn't installed, don't stop: tell the user to install it (`claude plugin install deps@specs`),
and record in the result that no analysis ran.
