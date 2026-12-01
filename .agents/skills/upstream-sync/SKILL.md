---
name: upstream-sync
description: Refresh the `local` integration branch from upstream dwyschka/localkit beta, check which tracked upstream PRs merged, and look for new PRs or fork work worth adopting. Use when the user asks to update from upstream, sync, rebuild local, or check what's new upstream.
---

# Upstream sync

`local` = `upstream/beta` + every entry in `local-branches.txt`, merged in order.
It is rebuilt from scratch, never rebased by hand.

## 1. Rebuild

```sh
git status --short                # must be clean (untracked files are fine)
bash scripts/rebuild-local.sh     # builds `local-rebuild`; `local` is untouched
git log --oneline --graph local..local-rebuild
git diff local local-rebuild --stat
```

- The script skips upstream PRs that have merged and says so. Remove those lines
  from `local-branches.txt` on the `dev-tooling` branch, commit, and rebuild.
- **On a conflict** the script stops with the merge in progress.
  - Resolve it, keeping upstream's side unless the entry exists precisely to
    change that code. Then `git commit` and finish the remaining merges by hand,
    in list order.
  - If the conflict is in one of our own topic branches, rebase that branch onto
    `upstream/beta` and push it, so the next rebuild is clean.

## 2. Verify before adopting

```sh
tests                                    # in the devenv shell
git switch --detach upstream/beta && tests; git switch local-rebuild
```

Only failures that are new compared with `upstream/beta` count. Two are known
to fail upstream; AGENTS.md lists them.

## 3. Adopt (ask the user first: this rewrites the pushed branch)

```sh
git branch -f local local-rebuild
git push --force-with-lease origin local
git branch -D local-rebuild
```

Also keep the fork's mirror of `beta` current:
`git push origin upstream/beta:refs/heads/beta`.

## 4. Look for new work worth adopting

```sh
gh pr list -R dwyschka/localkit --state open --json number,title,author,updatedAt
gh pr list -R dwyschka/localkit --state closed --json number,title,mergedAt --jq '.[]|select(.mergedAt==null)'
gh api 'repos/dwyschka/localkit/forks?per_page=100' --jq '.[]|"\(.full_name) \(.pushed_at)"'
```

- **Fork branches:** add the fork as a remote (`git remote add fk-<owner> …`),
  fetch it, and list what it has that upstream lacks with
  `git cherry upstream/beta fk-<owner>/<branch> | grep '^+'`.
  - Iterate refs with `while read`, not `for r in $refs`: zsh does not
    word-split.
  - Ignore stale fork `main` branches. `Beta (#41)` was a squash merge, so they
    all look ahead.
- **What's relevant here:** the Eversweet Ultra (W7H, `EversweetUltra`), Home
  Assistant publishing, the camera/RTSP, security, and anything touching every
  device (`SuccessResource`, `TopicApiResource`, MQTT handling). Feeder (d3, d4,
  d4h, d4sh) and litter box (t4–t7) work is noise for this deployment.
- **Before adopting a PR:**
  1. Read the whole diff.
  2. Check it doesn't store secrets in device settings or widen access.
  3. Test-merge it onto `upstream/beta`.
  4. Add `pr <n>  # why` to `local-branches.txt`.

  Note any caveats in the comment on that line.
