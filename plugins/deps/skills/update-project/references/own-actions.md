# References to the repository itself

Only for a repository that publishes actions or reusable workflows and calls them by its own tag, e.g. `build.yml` in
`specsnl/github-actions` with `uses: specsnl/github-actions/build-image@3.2.1`. Such a reference has to name the
version that is *about to be* released: when a new tag contains an updated `build-image` but its `build.yml` still
calls the previous tag, the update never reaches the consumers.

1. Take the references that the command in Phase 5 of `../SKILL.md` found. Local references (`uses: ./…`) have no
   version and need nothing. Leave a branch (`@main`), a major tag (`@v3`) and a commit SHA as they are; list a SHA in
   the report, since the SHA of the next release isn't known yet. Also leave an action that a
   [locked workflow](../SKILL.md#the-workflow-lockfile) uses, since a tag that doesn't exist yet can't be locked: list
   it in the report and recommend calling it as `$/<path>`, without a version.
2. Find the latest released version: the highest stable tag in the versioning scheme of the references
   (`gh api repos/<owner>/<repo>/tags --paginate --jq '.[].name'`).
3. Decide whether to bump, from the files this run changed (`git diff --name-only <source>...HEAD`):
    - **A referenced action or workflow changed** (a file in the action's directory, or the reusable workflow
      itself): bump, unless the references already name a version above the latest release. Then an unreleased bump is
      already on `<default>`: keep it, and use that version in the post-merge task.
    - **Only other published workflows or actions changed:** don't bump, but add the post-merge task, because
      consumers only get the change with a new tag.
    - **Neither changed:** skip the rest of these steps.
4. Choose the next version by the repository's own release rules when it documents them (e.g. `docs/releasing.md`).
   Without rules it is a **patch** release. When someone can answer (see `code:autonomous-execution`), offer patch
   (recommended) and minor; without an answer, use patch. Never choose a major version: when an update looks breaking
   for the consumers (e.g. an input or output of a published action changed), say so in the PR body.
5. Set every reference from step 1 with a full version, except the ones step 1 leaves, to the next version, all in one
   commit. Also update the examples in the documentation that name the latest released version
   (`git grep -nIiF '<owner>/<repo>' -- '*.md'`, only the ones with `@<latest>`), but not a changelog, a migration
   guide or another text about an older version. Commit message:
   `<type>(ci): Bumped the internal version references to <next>`.
6. Add the post-merge task from [Final State](../SKILL.md#final-state) to the PR body. Never create or push the tag: releasing is
   up to a person after the merge. Until the tag exists, the new references on `<default>` don't resolve, so a check
   that runs such a reference fails on the PR; name it in the PR body rather than reverting the bump.

On failure, isolate this part: restore the references and list it in the PR body, with the note that they have to
be bumped before the next release.
