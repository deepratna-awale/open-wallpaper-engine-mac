#!/bin/bash
# Runs on the maintainer's Mac after every job its self-hosted runner takes
# (ACTIONS_RUNNER_HOOK_JOB_COMPLETED; docs/self-hosted-runner.md). Stops anything the job left
# running from its build folder (test hosts of a cancelled or timed-out job), so it doesn't keep
# using memory until the next job.
set -uo pipefail
workspace=${GITHUB_WORKSPACE:-}
if [[ -n "$workspace" && -d "$workspace/build" ]]; then
  for pid in $(pgrep -f "$workspace/build/" || true); do
    [[ "$pid" == "$$" ]] && continue
    echo "Stopping $pid, left running by this job: $(ps -o comm= -p "$pid" 2>/dev/null)"
    kill "$pid" 2>/dev/null || true
  done
fi
exit 0
