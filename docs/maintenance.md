# Maintaining the tap

## Upstream contract

Upstream projects own tool releases and runtime packaging; this tap owns their Homebrew formulae, bottles and casks. The updater follows GitHub's latest stable Release, limited to `v0.MINOR.PATCH` tags. Notify the tap with a `<formula>-release` repository dispatch after creating the Release; tags alone, drafts and prereleases do not qualify. Moving beyond `0.x` requires updating the formula livecheck filters and the updater's version validation first.

Each formula installs the package staged by upstream `make build`. Coordinate changes to its interface (`OUT`, `CARGO_TARGET_DIR`) or build tools in a tap PR that still builds the currently pinned upstream version: add build dependencies before the release that needs them and remove them after. When a recipe change rebuilds an already bottled version, increment the formula's package `revision` and keep its upstream commit pin.

## Automatic releases

`update.yml` handles upstream notifications, scheduled checks and manual formula selection. Homebrew updates the formula or cask and audits the formula; GitHub's `createCommitOnBranch` commits it, and Homebrew Actions opens its PR.

Release automation and Renovate use Conventional Commits. The required `commit-policy` check validates PR titles using the main branch's [action-semantic-pull-request](https://github.com/amannn/action-semantic-pull-request) configuration. GitHub squash commits use the PR title and body.

`test-bot` requires the tap syntax checks, which run on Linux while Homebrew simulates macOS, and on a PR the bottles and the cask audits. Each changed formula without a published bottle for its source is built, tested and bottled from source on the macOS runner of its bottle tag in `.github/scripts/bottle_tags.json`, which also audits the candidate bottle metadata. The bottle is then installed there with a plain `brew install` and tested. An `arm64_sequoia` bottle is also installed on macOS 26 and 27 before publication when its formula changes in more than the upstream tag and commit, or has no such bottle yet. Homebrew must select and pour the built file each time. A changed cask is audited on macOS, which downloads and inspects its app.

`later-macos.yml` installs and tests the published `arm64_sequoia` bottles on macOS 26 and 27 every week, and opens an issue when that fails. A release that only moves to a new upstream commit does not wait for this, because Homebrew and macOS decide whether such a bottle installs there. So a bottle that fails only on those versions can reach users first. Run the workflow by hand to check sooner.

The bottles of a build attempt form one artifact. The publisher accepts only a run that passed all of this. It reserves that build in a protected `publish/<formula>-<version>[.<rebuild>]` receipt tag before uploading Release assets, then appends bottle metadata to the reviewed PR head and enables auto-merge. The bottle commit builds and installs nothing, because the receipt binds its formula to the tested build. Installation changes need a matching bottle even at the same package version.

GitHub can add a PR to the merge queue before the checks of its newest commit report, so the queue does not assume that they passed. It tests each PR on the latest main, without a macOS runner: it reruns the syntax and script checks, and `bottle-ready` requires each changed formula to match its receipt and each changed cask to have passed its audit on the PR's head. On a PR whose bottles are still to be published, `bottle-ready` reports skipped. PR branches need not be up to date. Nothing runs again on main, because the queue checked the same commit. The queue then squash merges the PR and deletes its branch.

## Manual publication and recovery

GitHub cancels a macOS job that gets no runner. When every failed job of a **brew test-bot** or **Later macOS versions** run ended that way, `rerun-unacquired.yml` runs them again, up to eight times and with growing pauses. After that, re-run the failed jobs yourself. Once they pass, a `bump-*` release continues by itself; any other PR still needs its publication dispatched, as below. `publish.yml` also visits open, same-repository `bump-*` PRs on a schedule and dispatches publication for their heads, in case an earlier publication failed.

Bottles for PRs outside same-repository `bump-*` branches are published manually. Dispatch **Publish bottles** with the PR number and reviewed head SHA. An optional `run_id` selects its successful `pull_request` source build.

For forks, the publisher prepares a bottle commit in this repository and prints commands to apply it to the original PR. Apply it, then wait for checks and dispatch publication for the new head. The original PR remains open until the merge queue merges it.

A retry adopts the receipt's original artifact and completes that reserved build. It reuses matching Release assets, uploads missing files, verifies public downloads and attests the published bytes. Conflicting assets or receipts stop publication; existing assets are never overwritten. If the selected artifact expires before completion, preserve the receipt and use a new bottle rebuild or formula revision. A reserved build whose bottle tag the formula no longer uses cannot complete either; publish a formula revision from a new head. A different build cannot claim the reserved filenames.

When a run fails after appending the bottle commit, check the PR's current head and merge state first: it may already be queued or merged, or its head may have moved. Only an open same-repository PR whose head is still the bottle commit and which is not yet queued needs recovery. The scheduled visit recovers `bump-*` PRs; for any other such PR, dispatch **Publish bottles** with the bottle commit as the head SHA. The receipt lets that run reuse the published bottles without a build artifact, so it only enables auto-merge.

Keep formula execution and audits in ordinary PR CI. Privileged publication treats formula Ruby as AST data and creates the app token after uploads and attestation.

## Adding or removing formulae

Update `Formula/`, or `Casks/` for an app, a formula's bottle tag in `.github/scripts/bottle_tags.json`, the dispatch filters, manual choices and matrix in `.github/workflows/update.yml`, and the installation table together. A cask installs the upstream Release archive, so it has no bottles and no `make build` interface. Publication checks bottles against main's bottle tags, so a tag change merges before the formula change that rebuilds the bottle. Add or remove the upstream release notification and its tap App access with the tool.

## Workflow dependencies

Workflows use readable action tags. GitHub's generated `.github/workflows/actions.lock` pins their commits and repository identities, including transitive action dependencies. Renovate updates references and regenerates the lockfile together, using its native GitHub Actions manager.

After changing action references or adding a workflow, run `gh actions-lock` and commit its generated changes together. Install the tool with `gh extension install github/gh-actions-lock`.

## Repository settings

- Allow squash merges and auto-merge. Disable merge commits and rebase merges. Set squash defaults to `PR_TITLE` and `PR_BODY`; enable branch deletion after merge.
- In the active `main` ruleset, require a squash merge queue and `test-bot`, `bottle-ready`, and `commit-policy` from GitHub Actions, without requiring branches to be up to date. Every required check must report on `merge_group` events, or the queue cannot merge. Allow only squash merges and require linear history. Keep deletion and force-push restrictions; the tap app has no bypass.
- Protect `refs/tags/publish/**` with an active tag ruleset prohibiting updates and deletion, with no bypass actors. Allow creation.
- Require lockfiles through an active Actions policy targeting all workflows.
- In a separate active Actions event policy, target only `.github/workflows/commit-policy.yml` and allow only `pull_request_target` and `merge_group`. This keeps the title rule defined by main when GitHub restricts that event by default.
- Keep `TAP_CLIENT_ID` as a repository variable and `TAP_APP_PRIVATE_KEY` as a secret. The app needs contents and pull-request write access; the workflow token reads Actions artifacts.

## Local checks

Run these commands from the repository root:

```sh
gh actions-lock --verify
actionlint
shellcheck .github/scripts/*.sh
brew install-bundler-gems --add-groups=ast,style
python3 -m unittest discover -s .github/scripts -p '*_test.py'
brew style .github/scripts/bottle_receipt.rb
```

Regression tests execute the production helpers with synthetic Git responses and bottle bytes. GitHub writes belong to the workflows.
