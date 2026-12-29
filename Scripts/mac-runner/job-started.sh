#!/bin/bash
# Runs on the maintainer's Mac before every job its self-hosted runner takes
# (ACTIONS_RUNNER_HOOK_JOB_STARTED in the runner's .env; docs/self-hosted-runner.md). A copy lives
# in the runner's folder, outside its _work folder, so no job can change it.
#
# 1. Refuses every job but this repository's pushes to main, release tags, manual runs on main or
#    a tag, and published releases. The repository is public: a pull request, from a fork or not,
#    can name the runner's labels in its own copy of a workflow, and this check is what keeps its
#    code off the Mac. A failing hook fails the job before any of its steps run.
# 2. Stops what an earlier job on this runner left running (a cancelled job's xcodebuild and test
#    hosts), so two runs' test copies of the app never run side by side. The runner takes one job
#    at a time, so anything running from this job's build folder now is left over.
set -uo pipefail

expected_repo="deepratna-awale/open-wallpaper-engine-mac"
repo=${GITHUB_REPOSITORY:-}
event=${GITHUB_EVENT_NAME:-}
ref=${GITHUB_REF:-}

refuse() {
  echo "::error::The maintainer's Mac runs only $expected_repo's main, release tags and releases; refused: $1"
  exit 1
}

[[ "$repo" == "$expected_repo" ]] || refuse "repository '$repo'"
case "$event" in
  push|workflow_dispatch|release) ;;
  *) refuse "event '$event'" ;;
esac
case "$ref" in
  refs/heads/main|refs/tags/v*) ;;
  *) refuse "ref '$ref'" ;;
esac

workspace=${GITHUB_WORKSPACE:-}
if [[ -n "$workspace" && -d "$workspace/build" ]]; then
  for pid in $(pgrep -f "$workspace/build/" || true); do
    [[ "$pid" == "$$" ]] && continue
    echo "Stopping $pid, left over from an earlier job: $(ps -o comm= -p "$pid" 2>/dev/null)"
    kill "$pid" 2>/dev/null || true
  done
fi
exit 0
