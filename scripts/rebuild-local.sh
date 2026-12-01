#!/usr/bin/env bash
# Rebuild the `local` integration branch from scratch: upstream/beta with every
# entry of local-branches.txt merged on top, in order.
#
# The result goes to a new branch (default `local-rebuild`). `local` itself is
# not touched and nothing is pushed. Review the result, then adopt it with:
#   git branch -f local local-rebuild
#   git push --force-with-lease origin local
#
# Upstream PRs that have since been merged are skipped with a note, so the
# list only shrinks. A merge conflict stops the script with the merge left in
# progress for you to resolve.
set -euo pipefail

UPSTREAM_REPO=${UPSTREAM_REPO:-dwyschka/localkit}
target=${1:-local-rebuild}

cd "$(git rev-parse --show-toplevel)"
list=local-branches.txt

if [[ $target == local ]]; then
    echo "Refusing to rebuild directly into 'local' - build elsewhere and review first." >&2
    exit 1
fi
if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
    echo "Uncommitted changes in the working tree - commit or stash them first." >&2
    exit 1
fi
if [[ ! -f $list ]]; then
    echo "$list not found." >&2
    exit 1
fi

# Read the list before switching branches: upstream/beta does not have it.
entries=$(grep -Ev '^[[:space:]]*(#|$)' "$list" | sed 's/[[:space:]]*#.*$//')

git fetch --quiet upstream
git fetch --quiet origin

git switch --quiet --force-create "$target" upstream/beta
echo "base  upstream/beta $(git rev-parse --short HEAD)"

while read -r kind ref; do
    case "$kind" in
    pr)
        # gh prints usage hints on stderr for open PRs; only its failure matters.
        if ! state=$(gh pr view "$ref" -R "$UPSTREAM_REPO" --json state,mergedAt \
            --jq 'if .mergedAt then "MERGED" else .state end' 2>/dev/null); then
            echo "Could not look up PR #$ref on $UPSTREAM_REPO (is gh logged in?)" >&2
            exit 1
        fi
        if [[ $state == MERGED ]]; then
            echo "skip  PR #$ref - merged upstream; remove it from $list"
            continue
        fi
        git fetch --quiet upstream "+pull/$ref/head:refs/remotes/upstream/pr/$ref"
        rev="upstream/pr/$ref"
        message="Merge upstream PR #$ref ($state) into $target"
        ;;
    branch)
        if git rev-parse --verify --quiet "refs/heads/$ref" >/dev/null; then
            rev=$ref
        else
            rev="origin/$ref"
        fi
        message="Merge $ref into $target"
        ;;
    *)
        echo "Unknown entry kind '$kind' in $list" >&2
        exit 1
        ;;
    esac

    if ! git merge --quiet --no-ff -m "$message" "$rev"; then
        echo "CONFLICT merging $rev - resolve, 'git commit', then re-run or continue by hand." >&2
        exit 1
    fi
    echo "merge $rev"
done <<<"$entries"

echo
echo "Built $target. Compare with: git log --oneline --graph local..$target"
