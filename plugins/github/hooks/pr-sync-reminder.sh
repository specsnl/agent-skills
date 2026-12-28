#!/usr/bin/env bash
# PostToolUse hook: after a `git push` to a branch with an open PR, remind Claude to refresh the PR
# description. Never blocks the tool call and never edits the PR itself.
#
# A push doesn't have to come from the session's directory (`cd <worktree> && git push`, `git -C <dir> push`),
# and it can push another branch than the one checked out, or to a remote that isn't GitHub. So the branch and
# the remote come from git's own push output when there is any, and the directory from the command.
#
# The steps are at the bottom of this file. Each one is a function with examples of what it takes and prints.

command -v jq >/dev/null 2>&1 || exit 0
command -v gh >/dev/null 2>&1 || exit 0

# Pieces of the patterns below (POSIX extended regular expressions).
ws='[[:space:]]'
word='[^[:space:]]+'
start='(^|[;&|([:space:]])' # a command starts at the beginning, or after ; & | ( or whitespace
end='([;&|)[:space:]]|$)'   # a word ends at ; & | ) or whitespace, or at the end

# `git`, its own options, then `push`.
#   a push:   git push                       git -C ../wt push --force
#             (cd ../wt && git push)         git -c user.name=me push; echo done
#   no push:  git stash push                 git pushall
option="$ws+-$word($ws+[^-[:space:]][^[:space:]]*)?" # -q   --no-pager   -C ../wt
push_re="${start}git($option)*$ws+push$end"

# Print <dir> as an absolute path, taken from <base>. Prints nothing when it can't be known here.
#   resolve /repo ../wt       ->  /wt
#   resolve /repo /srv/app    ->  /srv/app
#   resolve /repo '~/code'    ->  /home/me/code
#   resolve /repo '$DIR'      ->  nothing: a variable, and the same for `...` and `cd -`
#   resolve /repo plugins     ->  /repo, when there is no /repo/plugins
# The last one: the session's directory has already followed a `cd` that stayed inside the working
# directories. After `cd plugins && git push` the session is in plugins, and there is no plugins/plugins.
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

# Print the directory the push ran in: the session's, moved by every `cd` before the push and by `git -C`.
# Takes the command up to the push, and the push itself. With the session in /repo:
#   git push                         ->  /repo
#   cd ../wt && git push             ->  /wt
#   cd /srv && cd app && git push    ->  /srv/app
#   (cd ../wt && make); git push     ->  /repo: the subshell closed before the push and took its cd with it
#   cd ../wt && git -C sub push      ->  /wt/sub
#   cd "$DIR" && git push            ->  nothing
push_dir() {
    local before=$1 push=$2 dir=${cwd:-$PWD}
    local closed_re='\([^()]*\)' # (cd ../wt && make)
    local quoted="\"[^\"]*\"|'[^']*'"
    local cd_re="${start}cd$ws+($quoted|[^;&|)[:space:]]+)" # cd ../wt   cd "/my dir": the directory is match 2
    local dash_c_re="$ws-C$ws+($word)"                      # -C ../wt: the directory is match 1

    while [[ $before =~ $closed_re ]]; do
        before=${before%%"${BASH_REMATCH[0]}"*}${before#*"${BASH_REMATCH[0]}"}
    done
    while [[ $before =~ $cd_re ]]; do
        before=${before#*"${BASH_REMATCH[0]}"}
        dir=$(resolve "$dir" "${BASH_REMATCH[2]}")
    done
    [[ $push =~ $dash_c_re ]] && dir=$(resolve "$dir" "${BASH_REMATCH[1]}")
    printf '%s\n' "$dir"
}

# What git prints for a push, and what the next three functions read:
#
#   To github.com:owner/repo.git
#      1a2b3c4..5d6e7f8  main -> main                      updated
#    + 1a2b3c4...5d6e7f8 fix/x -> fix/x (forced update)    forced
#    * [new branch]      HEAD -> feat/y                    created
#    ! [rejected]        main -> main (non-fast-forward)   doesn't count
#    * [new tag]         v1 -> v1                          doesn't count
#    - [deleted]         old                               doesn't count
#
# A fetch in the same command prints the same kind of lines under "From <url>". Those don't count either.

# Take the user and the password out of a URL, as git does in the "To" line.
#   git@github.com:owner/repo.git               ->  github.com:owner/repo.git
#   https://me:token@github.com/owner/repo.git  ->  https://github.com/owner/repo.git
#   /srv/git/repo.git                           ->  /srv/git/repo.git
anonymize() {
    sed -E 's#^([a-z][a-z0-9+.-]*://)?[^/@]*@#\1#'
}

# Print the URL of the first "To" line in the push output.
#   the output above  ->  github.com:owner/repo.git
pushed_url() {
    sed -nE "s/^To$ws+($word)$ws*\$/\1/p" | head -n 1 | anonymize
}

# Print the branches the push created or updated: the name after "->" in the lines under a "To" line.
#   the output above  ->  feat/y, fix/x and main, one per line
pushed_branches() {
    local flag="([+*]$ws+)?"                                        # + forced, * new, nothing for an update
    local summary="([0-9a-f]+\.\.\.?[0-9a-f]+|\[new branch\])"      # 1a2b3c4..5d6e7f8   [new branch]
    local ref_re="^$ws*$flag$summary$ws+$word$ws+->$ws+($word).*\$" # the branch is match 3

    awk '/^To[[:space:]]/ { refs = 1; next } !/^[[:space:]]/ { refs = 0 } refs' |
        sed -nE "s/$ref_re/\3/p" | sed 's|^refs/heads/||' | sort -u | head -n 5
}

# Print the first of the directories whose checkout has a remote with this URL. Fails when none has: the push
# went to a repository that isn't checked out there.
#   checkout_with_remote github.com:owner/repo.git /wt /repo  ->  /wt, when its origin is git@github.com:owner/repo.git
checkout_with_remote() {
    local url=$1 candidate
    shift
    for candidate in "$@"; do
        [ -n "$candidate" ] || continue
        if git -C "$candidate" remote -v 2>/dev/null | awk '{ print $2 }' | anonymize | grep -Fxq -- "$url"; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

# Print "<number><TAB><branch>" for the open PR of each of the branches. Run it in a checkout of the repository.
#   fix/x and main  ->  118<TAB>fix/x, when main has no PR
open_prs_of() {
    local branch
    while IFS= read -r branch; do
        gh pr list --head "$branch" --state open --limit 1 --json number,headRefName \
            --jq '.[] | "\(.number)\t\(.headRefName)"' 2>/dev/null
    done <<<"$1"
}

# The same for the branch that is checked out in the current directory.
open_pr_here() {
    gh pr view --json number,state,headRefName \
        --jq 'select(.state == "OPEN") | "\(.number)\t\(.headRefName)"' 2>/dev/null
}

# Print the worktree that has the branch checked out. Reads `git worktree list --porcelain`:
#   worktree /wt
#   HEAD 5d6e7f8a…
#   branch refs/heads/fix/x
#
#   worktree_of fix/x  ->  /wt
worktree_of() {
    awk -v ref="refs/heads/$1" '
        $1 == "worktree" { path = substr($0, 10) }
        $1 == "branch" && $2 == ref { print path; exit }'
}

# Print the hook's answer for the PRs ("<number><TAB><branch>" lines). update-pr works on the branch that is
# checked out, so a PR whose branch is checked out somewhere else than the session's directory names that place.
#   118<TAB>fix/x, session in its worktree  ->  Open PR for the pushed commits: #118 (branch fix/x). Run …
#   118<TAB>fix/x, session in /repo         ->  … #118 (branch fix/x, checked out in /wt). Run … Run it in the
#                                               checkout that is named.
reminder() {
    local prs=$1 session worktrees number branch home list= where=
    session=$(git -C "${cwd:-.}" rev-parse --show-toplevel 2>/dev/null)
    worktrees=$(git worktree list --porcelain 2>/dev/null)

    while IFS=$'\t' read -r number branch; do
        home=$(worktree_of "$branch" <<<"$worktrees")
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
}

input=$(cat)
cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
cwd=$(jq -r '.cwd // empty' <<<"$input")
out=$(jq -r '.tool_response
    | if type == "object" then "\(.stdout // "")\n\(.stderr // "")" elif type == "string" then . else "" end' \
    <<<"$input")

# 1. Is it a push, and where did it run?
[[ $cmd =~ $push_re ]] || exit 0
push=${BASH_REMATCH[0]}
dir=$(push_dir "${cmd%%"$push"*}" "$push")

# 2. Which open PRs got new commits?
url=$(pushed_url <<<"$out")
if [ -n "$url" ]; then
    # git said what it pushed: ask for the PRs of those branches, from a checkout that has this remote.
    branches=$(pushed_branches <<<"$out")
    [ -n "$branches" ] || exit 0
    checkout=$(checkout_with_remote "$url" "$dir" "$cwd") || exit 0
    cd "$checkout" 2>/dev/null || exit 0
    prs=$(open_prs_of "$branches")
elif grep -qE 'Everything up-to-date|^fatal:' <<<"$out"; then
    exit 0
else
    # No push output to read (quiet, or piped through a filter): the branch checked out where the push ran.
    [ -n "$dir" ] || exit 0
    cd "$dir" 2>/dev/null || exit 0
    prs=$(open_pr_here)
fi
[ -n "$prs" ] || exit 0

# 3. Say so.
reminder "$prs"
