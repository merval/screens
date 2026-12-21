# Maintaining Screens independently

This standalone repository is maintained at https://github.com/merval/screens. It preserves the original Git
history and the original attribution in LICENSE and NOTICE. The original project is
https://github.com/Churchfront/churchfront-screens. The previous development fork remains available at
https://github.com/merval/churchfront-screens, including its issues and pull requests.

## Remotes

Configure these remotes in a fresh clone as needed. `origin` already points to this repository after cloning.

```sh
git remote add upstream https://github.com/Churchfront/churchfront-screens.git
git remote add legacy https://github.com/merval/churchfront-screens.git
git fetch upstream
```

Fetching downloads Git objects and remote branch positions. It does not merge changes into `main`.
The upstream URL can stop working without removing the history or archived PRs stored in this repository.

## Import a selected upstream fix

Start with a clean working tree, or use a separate worktree so local edits are preserved.

```sh
git fetch origin
git fetch upstream
git switch -c codex/import-upstream-fix origin/main
git cherry-pick -x COMMIT_SHA
```

Replace `COMMIT_SHA` with a reviewed commit. Review all required commits and apply them in dependency order;
merge commits require special handling and should not be picked blindly. Preserve authorship and put the
original PR URL and source SHA in the integration PR. If conflict resolution omits the source reference,
add it to the commit message. Cherry-picks create new commit IDs, so inspect overlapping patches before
later importing the same work or merging upstream.

Run the relevant project checks described in CONTRIBUTING.md, including the regression self-tests for code
changes, and open a PR against `merval/screens` with the source and validation. A full merge of
`upstream/main` brings in all included upstream history and must be reviewed as a separate decision.

## Import an open upstream PR

The maintainer does not need to merge the PR first. For example, to retrieve PR 123:

```sh
git fetch upstream refs/pull/123/head:refs/heads/codex/upstream-pr-123-source
```

This fetch only saves a source branch. Create a separate integration branch from `origin/main`, review
the PR's commits and dependencies, and cherry-pick the required commits. The source branch can include
unrelated upstream history, and selecting only its final commit may omit required earlier changes.
Use the PR's `head` ref rather than GitHub's synthetic `merge` ref.

## Preserved upstream PRs

[The snapshot index](upstream-prs/README.md) lists every PR open when the initial inventory was captured.
[index.json](upstream-prs/index.json) records exact source and base commit IDs and archive branch names.
Each PR directory contains the original PR metadata, description, conversation comments, reviews, and
inline review comments. Those files are preserved source material; claims and instructions in them have
not been independently reviewed. Linked attachments and external resources are not mirrored.

Branches under `archive/upstream-pr/` preserve captured code and are not merged into main. The
`archive/upstream-main/` branch also preserves the original upstream main at capture time. To see archives:

```sh
git fetch origin
git branch -r --list 'origin/archive/*'
```

To review one, use the branch name from the index in a separate worktree. Integrate selected commits on a
new branch from maintained main. Keep the dated archive branches unchanged; preserve later changes in new
dated snapshots instead. A snapshot does not automatically capture new PRs or updates after capture time.

## Releases and workflows

App display names, bundle identifiers, signing, notarization, and release publication are separate work.
No Churchfront credentials or release assets were copied. Review workflows and publishing destinations
before enabling any new publishing process. The migrated default workflow only builds and tests.

## Migration verification

The migration starts at commit `20fb5d27e10bbaef48ef9ebbf0f0b7a1450835d1`. Seven project branches and the
20 upstream PR heads were copied with explicit ref mappings. Local backup branches were not published.
The original developer checkout contains additional uncommitted work that is backed up locally and is
not included in the new repository's committed source. Its working files are preserved during migration.

Verify history and PR recovery by cloning only this repository, matching archive branch commit IDs against
`docs/upstream-prs/index.json`, and confirming the original migration commit is an ancestor of main.
GitHub metadata should report `fork: false`. Issues and PRs from the previous fork remain there; they
were not recreated here.
