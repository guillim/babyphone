#!/bin/bash
# Starts the Simulators on Macs workflow (simulators.yml) for one commit, waits
# for it, and fails only when a test ran and failed.
#
# GitHub often has no Mac to give. A job then waits a quarter of an hour and is
# cancelled without having run a single step: it tested nothing, so it is run
# again, up to four times in all. When it never gets a Mac, the run ends with a
# warning that its tests did not run, not with a failure.
#
# Usage: Scripts/simulators-on-macs.sh <commit> <branch or tag that holds it>
# The Simulators workflow runs it with GH_TOKEN and GH_REPO set. From a Mac, with
# gh signed in: GH_REPO=guillim/babyphone Scripts/simulators-on-macs.sh <commit> main
set -euo pipefail

sha=$1
ref=$2
attempts=4

# Starting a workflow does not say which run it made. The run is found by its
# name, which carries this request.
request="${GITHUB_RUN_ID:-local-$(date +%s)}.${GITHUB_RUN_ATTEMPT:-1}"
title="Simulators on Macs $request"

# GitHub's API fails now and then: a call is tried five times before it counts.
retry() {
  local try
  for try in 1 2 3 4 5; do
    "$@" && return
    sleep 30
  done
  return 1
}

retry gh workflow run simulators.yml --ref "$ref" -f sha="$sha" -f request="$request"

run=
for _ in $(seq 30); do
  sleep 10
  run=$(gh run list --workflow simulators.yml --event workflow_dispatch --limit 50 \
    --json databaseId,displayTitle --jq ".[] | select(.displayTitle == \"$title\") | .databaseId" || true)
  [ -n "$run" ] && break
done
if [ -z "$run" ]; then
  echo "::error::The run named \"$title\" did not appear."
  exit 1
fi
url=$(retry gh run view "$run" --json url --jq .url)
echo "Simulators on Macs: $url"
[ -n "${GITHUB_STEP_SUMMARY:-}" ] && echo "The tests and their screenshots: [Simulators on Macs]($url)" >> "$GITHUB_STEP_SUMMARY"

# Waits until the given attempt of the run, or a later one, is over.
wait_for() {
  local state
  while :; do
    state=$(gh run view "$run" --json status,attempt --jq "if .attempt >= $1 then .status else \"\" end" || true)
    [ "$state" = completed ] && return
    sleep 60
  done
}

for attempt in $(seq "$attempts"); do
  wait_for "$attempt"
  # One line per job, as its last attempt ended: result, steps run, name, link.
  jobs=$(retry gh api "repos/{owner}/{repo}/actions/runs/$run/jobs?per_page=100" \
    --jq '.jobs[] | [.conclusion, (.steps | length), .name, .html_url] | @tsv')
  # A job that ran at least one step had a Mac: if it did not pass, that counts.
  failed=$(awk -F'\t' '$1 != "success" && $1 != "skipped" && $2 > 0' <<<"$jobs")
  missed=$(awk -F'\t' '$1 != "success" && $1 != "skipped" && $2 == 0' <<<"$jobs")
  if [ -n "$failed" ]; then
    while IFS=$'\t' read -r conclusion _ name link; do
      echo "::error title=$name::$conclusion, $link"
    done <<<"$failed"
    exit 1
  fi
  if [ -z "$missed" ]; then
    echo "Every job passed."
    exit 0
  fi
  names=$(cut -f3 <<<"$missed" | paste -sd , - | sed 's/,/, /g')
  if [ "$attempt" -lt "$attempts" ]; then
    echo "GitHub gave no Mac to $names. Attempt $((attempt + 1)) of $attempts."
    retry gh run rerun "$run" --failed
  fi
done
echo "::warning::GitHub gave no Mac to $names, $attempts times. These tests did not run, and none failed: $url"
