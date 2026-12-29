#!/bin/bash
# Sets up a registered self-hosted runner on the maintainer's Mac for OWE (docs/self-hosted-runner.md):
# copies the job hooks into the runner's folder (outside _work, so no job can change them) and
# writes the runner's .env: the hooks, one test copy of the app at a time, and the Xcode to use.
# Run it again after changing a hook. Restart the runner service afterwards (./svc.sh stop; ./svc.sh start).
#
#   Scripts/mac-runner/configure.sh /Volumes/980Pro/actions-runner /Volumes/980Pro/Applications/Xcode-26.3.0.app
set -euo pipefail
runner=${1:?usage: configure.sh RUNNER_FOLDER [XCODE_APP]}
xcode=${2:-}
here=$(cd "$(dirname "$0")" && pwd)
[[ -f "$runner/config.sh" ]] || { echo "$runner holds no Actions runner (config.sh)" >&2; exit 1; }
[[ -z "$xcode" || -d "$xcode/Contents/Developer" ]] || { echo "$xcode isn't an Xcode app" >&2; exit 1; }

mkdir -p "$runner/owe-hooks"
install -m 755 "$here/job-started.sh" "$here/job-completed.sh" "$runner/owe-hooks/"

env_file="$runner/.env"
touch "$env_file"
set_env() {
  local name=$1 value=$2
  grep -v "^$name=" "$env_file" > "$env_file.new" || true
  echo "$name=$value" >> "$env_file.new"
  mv "$env_file.new" "$env_file"
}
set_env ACTIONS_RUNNER_HOOK_JOB_STARTED "$runner/owe-hooks/job-started.sh"
set_env ACTIONS_RUNNER_HOOK_JOB_COMPLETED "$runner/owe-hooks/job-completed.sh"
# Scripts/ci-run-tests.sh: one test host at a time instead of three, to leave the Mac its memory.
set_env OWE_TEST_WORKERS 1
[[ -n "$xcode" ]] && set_env OWE_CI_XCODE "$xcode"
# Keep what jobs cache on the runner's drive, not in the home folder: the test hosts' isolated
# folders (AppStorageLocation, passed to them by xcodebuild without the TEST_RUNNER_ prefix),
# SwiftPM's shared cache for the packages' tests, and the Steam helper's NuGet packages.
cache="$runner/_cache"
mkdir -p "$cache/isolated" "$cache/swiftpm" "$cache/nuget"
set_env TEST_RUNNER_OWE_ISOLATED_ROOT "$cache/isolated"
set_env OWE_CI_SWIFTPM_CACHE "$cache/swiftpm"
set_env NUGET_PACKAGES "$cache/nuget"
echo "Wrote $env_file:"
cat "$env_file"
