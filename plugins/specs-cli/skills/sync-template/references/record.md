# The template record: `.specs-template.json`

A file in the root of a scaffolded project that says which template it came from and with which values:

```json
{
  "template": "specsnl/specs-go-cli-template",
  "commit": "a28443188938f7b55de8a0d718e438e4c72a86a1",
  "values": {
    "ProjectName": "labelsync",
    "AddDocsSite": true,
    "AddAction": false
  }
}
```

- `template`: the GitHub repository of the template.
- `commit`: the full id of the template commit the project is in sync with. Empty until the first sync, because a
  template can't see its own commit while it renders.
- `values`: the variables of the template's `project.yml`, with their final values. No computed values: they follow from
  these, and a stored one goes stale.

It is committed, holds no secrets, and has no effect on the project itself.

## Keep it true

Change the record in the same commit as the thing it describes:

- a feature the template has an option for is added or removed by hand → its value (`"AddAction": true`);
- the project or its repository is renamed → the name values;
- a sync with the template → `commit`, and every variable the template added, renamed or dropped.

```bash
jq '.values.AddAction = true' .specs-template.json > .specs-template.json.new &&
  command mv -f .specs-template.json.new .specs-template.json
```

Put a line in the project's `AGENTS.md`, so that it also happens in a session that doesn't use this skill:

> `.specs-template.json` records the template this project comes from and the options it uses. When you add or remove a
> feature that is an option there, or rename the project, update its value in the same commit.

## Add it to a template

One file, `template/.specs-template.json`, here with the `[[ ]]` delimiters of the Specs templates:

```text
{
  "template": "specsnl/specs-go-cli-template",
  "commit": "",
  "values": [[ . | pick "ProjectName" "RepoName" "AddDocsSite" | toPrettyJson ]]
}
```

- **Name every variable of `project.yml`** in `pick`, and none of the `computed` ones. A new variable goes in here in
  the same change.
- **Use `pick` with names in quotes, never `[[ .AddDocsSite ]]`.** `specs` prompts for a variable when a file refers to
  it, so a direct reference makes it ask for variables that don't apply, such as the issue prefix of a project that
  doesn't use Linear.
- **Don't dump `.` as a whole:** it also holds the computed values and `__delimiters`, and `specs` refuses a values file
  with a `__` name.
- Add the `AGENTS.md` line above to the template's own `AGENTS.md`, when it has one.

Check it: render with the defaults and compare the variables in the record with those in `project.yml`. Then run
`specs use ./ /tmp/prompts --no-hooks --non-interactive </dev/null` before and after the change: the error names the
variables it would prompt for, and both lists must be the same.
