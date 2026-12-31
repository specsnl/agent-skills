# OpenTofu layer

The OpenTofu and Terraform part of the `update-project` skill (`../SKILL.md`). It applies when the repository tracks a
`.terraform.lock.hcl`, and updates the provider versions locked in it. Run every command through
`code:executing-commands`.

A provider update can change live infrastructure, and only a plan shows that. Never run `apply` or `destroy`, or a task
that does.

## Detect

1. **Stacks:** every directory with a tracked `.terraform.lock.hcl` (`git ls-files '*.terraform.lock.hcl'`). Record the
   version of each provider per stack, and which stacks lock the same provider at different versions.
2. **Tool (`<tf>`):** `tofu` or `terraform`, whichever the project runs (its tasks, images and workflows). The provider
   addresses in the lock files tell it too: `registry.opentofu.org` or `registry.terraform.io`.
3. **Constraints:** where the `required_providers` versions come from. A file can be generated (e.g. by Terramate, from a
   `generate_hcl` block in a `*.tm.hcl` file): then that source is the one to change, never the generated file.
4. **Tasks** that run `init`, `validate` and `plan` in the stacks. Read them first: an `init` or `plan` task usually needs
   credentials, a `validate` task usually doesn't.

## Specs conventions

None: there is no Specs template for OpenTofu. Use the tasks `task --list` shows.

## Command reference

Run in each stack directory, unless a project task does it for all of them. When the project has no container for
`<tf>`, use `ghcr.io/opentofu/opentofu:<version>` (not its `-minimal` tag, which has no CA certificates to reach the
registry) or `hashicorp/terraform:<version>`.

| Action                    | Command                                                                              |
|---------------------------|--------------------------------------------------------------------------------------|
| Update the lock file      | `<tf> init -backend=false -upgrade -input=false`                                     |
| Check the lock file       | `<tf> init -backend=false -lockfile=readonly -input=false`, then `<tf> validate`     |
| Add the platforms' hashes | `<tf> providers lock -platform=<os>_<arch> …`                                        |
| Plan                      | the project's plan task, or `<tf> plan -lock=false -input=false` after a full `init` |

`init` leaves a `.terraform/` directory in the stack. Delete the ones this run created when git doesn't ignore them.

## Credentials

The update and the checks need none. A plan needs those of the backend and the providers: they are available when the
project's plan task runs without asking for anything. Never print them. Without them, skip the plan (see
[Plan](#plan)).

## Install from the lock files

Nothing to install.

## Checks

The project's validate task, when it initialises with `-lockfile=readonly`; otherwise "Check the lock file" in every
changed stack. Then the [Plan](#plan). Never loosen a constraint or change a resource to get a check green.

## Update

One step: **Providers**, following the procedure of Phase 3 in `../SKILL.md`, with one commit per provider.

1. Copy the lock files to a scratch directory (`mktemp -d`), then update the lock file of every stack. This stays within
   `required_providers`.
2. **One version per provider.** Every stack that uses a provider ends on the same version. When the constraint of a
   stack keeps it lower, leave it there and report it with the constraint.
3. **Review** the release notes of each provider between the old and the new version for changes to the resources the
   project uses. A constraint without an upper bound (`>= 3.1`) can jump to a new major: it follows "Review every new
   major before taking it" in Phase 4 step 3.
4. **Hashes.** No lock file may end up with fewer `h1:` hashes per provider than before. `tofu init` records them for
   every platform, but `terraform init -upgrade` only for the one it runs on. Add the others with
   `terraform providers lock`, for the platforms the project names, otherwise `linux_amd64`, `linux_arm64` and
   `darwin_arm64`.
5. Run the [Checks](#checks).
6. **Commit** per provider, in all stacks at once, with only the lock files:
   `<type>(deps): Updated the <name> provider to <version>`. With several providers, the lock files already hold all of
   them: start from the copies of step 1 and put in the new `provider "<address>" { … }` block of one provider at a
   time. The blocks are independent. After the last commit, the lock files are the ones that passed the checks.

**Hold back** a provider by putting its old block back in every stack, and run the checks again.

PR body bullet: the commit message, with the old versions: `Updated the upcloud provider to 5.53.0 (from 5.45.0, and
5.49.1 in one stack)`.

### Plan

`validate` doesn't show what a provider update does to existing resources, so plan every changed stack:

- **With credentials:** put the outcome per stack in the PR body: no changes, or the number of resources to add, change
  and destroy with their addresses. Leave out the rest of the plan, which can hold secrets.
- **The plan shows changes:** plan the same stack with the old lock file. Changes that are there too are drift: report
  them, they don't hold the provider back. Otherwise hold the provider back, with the changes in the PR body.
- **Without credentials, or when the plan fails on something else:** add a test plan item per stack:
  `- [ ] Plan <stack> with the updated <name> provider, and check that it shows no unexpected changes`.

## Image rules (Phase 4)

None of its own.

## Audit and outdated (Phase 8)

- **Providers outside their constraint:** compare each locked version with the newest stable one on the registry
  (`https://<registry>/v1/providers/<namespace>/<name>/versions`, `.versions[].version`). Report a newer one with the
  constraint that excludes it and the file to change. Don't change the constraint.
- **Modules:** report a newer version of an external module (a `version` next to a registry `source`, or a `?ref=` in a
  git `source`). Lock files don't cover those, and this layer doesn't move them.

## Dependabot

Every stack and every module directory with a `required_providers` block or an external module → `opentofu` or
`terraform`, after `<tf>`. Expand the globs in `directories` and check that they match all of them: a second tree of
stacks (e.g. `infra/projects/**` next to `infra/stacks/**`) is easily missed.
