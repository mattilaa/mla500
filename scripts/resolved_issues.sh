#!/bin/bash
# Lists the issues that a release resolves, as "#NUMBER<tab>TITLE<tab>#PULL_REQUEST": those that a
# pull request merged since the previous release closes ("Closes #NUMBER"), and that are closed as
# completed. Declined issues (closed as not planned) and reopened ones are left out.
# usage: resolved_issues.sh [PREVIOUS_TAG]     (default: the newest release tag before HEAD, if any)
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
previous=${1:-$(git describe --tags --abbrev=0 --match 'v*' HEAD 2> /dev/null || true)}
pulls=$(git log --merges --reverse --format=%s "${previous:+$previous..}HEAD" |
    sed -nE 's/^Merge pull request #([0-9]+) from .*/\1/p')
for pull in $pulls; do
    issues=$(gh pr view "$pull" --json closingIssuesReferences --jq '.closingIssuesReferences[].number')
    for issue in $issues; do
        gh issue view "$issue" --json number,title,state,stateReason \
            --jq "select(.state == \"CLOSED\" and .stateReason == \"COMPLETED\") | \"#\\(.number)\\t\\(.title)\\t#$pull\""
    done
done | sort -t '#' -k2,2n -u
