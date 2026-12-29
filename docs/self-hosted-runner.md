# The maintainer's Mac as a CI runner

GitHub's hosted macOS runners are often all busy, and GitHub cancels a job that no runner picks up within about 15 minutes. So the jobs that can't wait run on the maintainer's Mac, a self-hosted runner labelled `owe-mac`, while the repository variable `OWE_MAC_RUNNER` is `true`:

| Workflow | Job | On the Mac | Otherwise |
| --- | --- | --- | --- |
| CI | `build`, `asset-test` | pushes to `main` and manual runs on `main` | `macos-26` |
| Release | `release` | always (tag pushes, manual runs) | `macos-26` |
| Appcast | `appcast` | always (published releases, manual runs) | `macos-15` |

Pull requests, the Nightly and the PR asset tests always use GitHub's runners.

To send everything back to GitHub's runners, set `OWE_MAC_RUNNER` to anything but `true` (Settings › Secrets and variables › Actions › Variables). Jobs already queued for the Mac stay queued until it picks them up; cancel and re-run them.

## What keeps pull request code off the Mac

The repository is public, and a pull request runs its own copy of the workflows, so it could name the `owe-mac` label itself. Two things stop that:

- The runner's job-started hook ([`Scripts/mac-runner/job-started.sh`](../Scripts/mac-runner/job-started.sh), copied into the runner's folder) fails every job but this repository's pushes to `main`, `v*` tags, manual runs on `main` or a tag, and published releases. A failing hook fails the job before any of its steps run, and a copy outside `_work` can't be changed by a job.
- Settings › Actions › General › "Approval for running fork pull request workflows from contributors" is "Require approval for all external contributors", so a fork's workflow doesn't start until the maintainer approves it.

## Memory and the maintainer's own use

- One runner, so one job at a time: a release, `main`'s build and its asset tests queue up rather than running together.
- `OWE_TEST_WORKERS=1` in the runner's `.env`: one test copy of the app at a time instead of three (`Scripts/ci-run-tests.sh`).
- The job hooks stop whatever an earlier or cancelled job left running from its build folder, so test hosts don't pile up.
- Tests that read the maintainer's drive still skip (`TEST_RUNNER_OWE_HERMETIC=1`). GPU-timing tests can fail while the Mac is busy; re-run them.

## Disk

Everything stays on the runner's drive: the runner, `_work` (checkouts, DerivedData, package clones, the job's temp folder), and `_cache` (from `configure.sh`): the test hosts' isolated Application Support and Caches folders (`TEST_RUNNER_OWE_ISOLATED_ROOT`, read by `AppStorageLocation` as `OWE_ISOLATED_ROOT`), SwiftPM's shared cache for the packages' tests (`OWE_CI_SWIFTPM_CACHE`) and the Steam helper's NuGet packages (`NUGET_PACKAGES`). Left in the home folder: the isolated defaults suites in `~/Library/Preferences` (a few KB), the system's Metal and clang shader caches under `/var/folders`, and crash reports.

## When the Mac is asleep or offline

A job for `owe-mac` waits for the runner; GitHub cancels it after 24 hours. When the Mac wakes, the runner reconnects and takes the oldest job. Set `OWE_MAC_RUNNER` to `false` to send new runs to GitHub's runners instead.

## Secrets on the Mac

- Release imports the Developer ID certificate into a temporary keychain under the job's temp folder, adds it in front of the user's keychain search list, and at the end deletes it, puts the saved search list back and removes the `.p8` and `.p12` files. The runner empties its temp folder before every job.
- Appcast reads the Sparkle key from stdin only.
- The asset tests decrypt Wallpaper Engine's assets next to the job's checkout (`_work/open-wallpaper-engine-mac/we-assets`), where they stay until the next asset run replaces them.

## Setting it up

1. Settings › Actions › Runners › New self-hosted runner (macOS, ARM64). In the runner folder (`/Volumes/980Pro/actions-runner`), download and unpack the runner as that page says, then register it with one more label:
   `./config.sh --url https://github.com/deepratna-awale/open-wallpaper-engine-mac --token <token> --name owe-mac --labels owe-mac --work _work --unattended`
2. `Scripts/mac-runner/configure.sh /Volumes/980Pro/actions-runner /Volumes/980Pro/Applications/Xcode-26.3.0.app` copies the hooks and writes the runner's `.env`.
3. `./svc.sh install && ./svc.sh start` runs it as a login agent of the signed-in user, so tests can open windows and use the GPU. On an external drive macOS blocks a login agent from reading it ("Operation not permitted", exit 126): the agent then starts a small launcher app in `~/Applications` instead (`OWE Actions Runner.app`, which spawns `runsvc.sh`), and the app is what gets the drive. If the drive is blocked again, add that app under System Settings › Privacy & Security › Full Disk Access. Don't run `./svc.sh install` again: it points the agent back at `runsvc.sh`.
4. Set the fork approval setting above, then the repository variable `OWE_MAC_RUNNER` to `true`.

To remove it: `./svc.sh stop && ./svc.sh uninstall && ./config.sh remove --token <token>`, then delete the folder and set `OWE_MAC_RUNNER` to `false`.
