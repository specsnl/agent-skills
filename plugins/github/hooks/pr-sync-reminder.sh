#!/usr/bin/env bash
# PostToolUse hook: after a `git push` to a branch with an open PR, remind Claude to refresh the PR
# description. Never blocks the tool call and never edits the PR itself.
#
# A push doesn't have to come from the session's directory (`cd <worktree> && git push`, `git -C <dir> push`),
# and it can push another branch than the one checked out, or to a remote that isn't GitHub. So the branch and
# the remote come from git's own push output when there is any, and the directory from the command.

command -v jq >/dev/null 2>&1 || exit 0
command -v gh >/dev/null 2>&1 || exit 0

input=$(cat)
cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
cwd=$(jq -r '.cwd // empty' <<<"$input")
out=$(jq -r '.tool_response
    | if type == "object" then "\(.stdout // "")\n\(.stderr // "")" elif type == "string" then . else "" end' \
    <<<"$input")

push_re='(^|[;&|([:space:]])git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+push([;&|)[:space:]]|$)'
[[ $cmd =~ $push_re ]] || exit 0
push=${BASH_REMATCH[0]}
before=${cmd%%"$push"*}

# Print <dir> as an absolute path, taken from <base>. Nothing when it can't be known here (a variable, a
# command substitution, `cd -`). The session's directory has already followed a `cd` that stayed inside the
# working directories, so a relative directory that isn't there leaves <base> as it is.
resolve() {
    local base=$1 dir=${2#[\"\']}
    dir=${dir%[\"\']}
    case $dir in
        *'$'* | *'`'* | -) return ;;
        '~') dir=$HOME ;;
        '~/'*) dir=$HOME/${dir#'~/'} ;;
        /*) ;;
        *)
            [ -n "$base" ] || return
            [ -d "$base/$dir" ] && dir=$base/$dir || dir=$base
            ;;
    esac
    (cd "$dir" 2>/dev/null && pwd)
}

# The directory the push ran in: the session's, then every `cd <dir>` before the push, then `git -C <dir>`.
# A subshell that closed before the push took its `cd` with it.
closed_re='\([^()]*\)'
while [[ $before =~ $closed_re ]]; do
    before=${before%%"${BASH_REMATCH[0]}"*}${before#*"${BASH_REMATCH[0]}"}
done
cd_re='(^|[;&|([:space:]])cd[[:space:]]+("[^"]*"|'\''[^'\'']*'\''|[^;&|)[:space:]]+)'
dash_c_re='[[:space:]]-C[[:space:]]+([^[:space:]]+)'
dir=${cwd:-$PWD}
while [[ $before =~ $cd_re ]]; do
    before=${before#*"${BASH_REMATCH[0]}"}
    dir=$(resolve "$dir" "${BASH_REMATCH[2]}")
done
[[ $push =~ $dash_c_re ]] && dir=$(resolve "$dir" "${BASH_REMATCH[1]}")

# What git reported: "To <url>", then one line per ref. Rejected refs, tags and deletions don't count, and
# neither do the refs of a fetch in the same command, which follow a "From <url>" line.
# git prints the URL without its user and password ("To github.com:owner/repo.git" for a remote
# git@github.com:owner/repo.git), so the remotes are compared without them too.
anon='s#^([a-z][a-z0-9+.-]*://)?[^/@]*@#\1#'
url=$(sed -nE 's/^To[[:space:]]+([^[:space:]]+)[[:space:]]*$/\1/p' <<<"$out" | head -n 1 | sed -E "$anon")
ref_re='^[[:space:]]*([+*][[:space:]]+)?([0-9a-f]+\.\.\.?[0-9a-f]+|\[new branch\])[[:space:]]+[^[:space:]]+[[:space:]]+->[[:space:]]+([^[:space:]]+).*$'
branches=$(awk '/^To[[:space:]]/ { refs = 1; next } !/^[[:space:]]/ { refs = 0 } refs' <<<"$out" |
    sed -nE "s/$ref_re/\3/p" | sed 's|^refs/heads/||' | sort -u | head -n 5)

if [ -n "$url" ]; then
    [ -n "$branches" ] || exit 0
    # Look the PR up from a checkout that has this remote. Without one, the push went somewhere else.
    checkout=
    for candidate in "$dir" "$cwd"; do
        [ -n "$candidate" ] || continue
        if git -C "$candidate" remote -v 2>/dev/null | awk '{ print $2 }' | sed -E "$anon" | grep -Fxq -- "$url"; then
            checkout=$candidate
            break
        fi
    done
    [ -n "$checkout" ] || exit 0
    cd "$checkout" 2>/dev/null || exit 0
    prs=$(while IFS= read -r branch; do
        gh pr list --head "$branch" --state open --limit 1 --json number,headRefName \
            --jq '.[] | "\(.number)\t\(.headRefName)"' 2>/dev/null
    done <<<"$branches")
elif grep -qE 'Everything up-to-date|^fatal:' <<<"$out"; then
    exit 0
else
    # No push output to read (quiet, or piped through a filter): the branch checked out where the push ran.
    [ -n "$dir" ] || exit 0
    cd "$dir" 2>/dev/null || exit 0
    prs=$(gh pr view --json number,state,headRefName \
        --jq 'select(.state == "OPEN") | "\(.number)\t\(.headRefName)"' 2>/dev/null)
fi
[ -n "$prs" ] || exit 0

# update-pr works on the branch that is checked out, so say where that is when it isn't the session's directory.
session=$(git -C "${cwd:-.}" rev-parse --show-toplevel 2>/dev/null)
worktrees=$(git worktree list --porcelain 2>/dev/null)
list=
where=
while IFS=$'\t' read -r number branch; do
    home=$(awk -v ref="refs/heads/$branch" '
        $1 == "worktree" { path = substr($0, 10) }
        $1 == "branch" && $2 == ref { print path; exit }' <<<"$worktrees")
    if [ -n "$home" ] && [ "$home" != "$session" ]; then
        branch="$branch, checked out in $home"
        where=" Run it in the checkout that is named."
    fi
    list+="${list:+, }#$number (branch $branch)"
done <<<"$prs"

jq -n --arg prs "$list" --arg where "$where" '{
    hookSpecificOutput: {
        hookEventName: "PostToolUse",
        additionalContext: ("Open PR for the pushed commits: " + $prs + ". Run the github:update-pr skill for it so its title and description match the pushed commits." + $where)
    }
}'
