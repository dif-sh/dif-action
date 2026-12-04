#!/usr/bin/env bash
# Post or update one pull request comment with `dif results` for each
# experiment file the pull request changes. Never fails the job.
#
# Inputs (environment):
#   DIF_WORKING_DIRECTORY  directory that contains the dif/ folder, default "."
#   DIF_PR_NUMBER          pull request number; the step is skipped without it
#   GH_TOKEN               token that can write pull request comments
#   GITHUB_REPOSITORY      owner/name, set by GitHub

set -uo pipefail

MARKER="<!-- dif-results -->"
WORKDIR="${DIF_WORKING_DIRECTORY:-.}"
PR="${DIF_PR_NUMBER:-}"
HERE="$(cd "$(dirname "$0")" && pwd)"

if [ -z "$PR" ]; then
  echo "dif results: not a pull request, skipping."
  exit 0
fi

prefix=""
case "$WORKDIR" in
  . | ./ | "") ;;
  *)
    prefix="${WORKDIR#./}"
    prefix="${prefix%/}/"
    ;;
esac

cd "$WORKDIR" || exit 0

dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT

if ! changed="$(gh api --paginate "repos/${GITHUB_REPOSITORY}/pulls/${PR}/files" \
  --jq '.[] | select(.status != "removed") | .filename' 2>/dev/null)"; then
  echo "::warning title=dif results::could not list the pull request's files. The github-token input is missing or cannot read this pull request."
  exit 0
fi
ids="$(printf '%s\n' "$changed" |
  sed -n -E "s#^${prefix}dif/experiments/(active|concluded)/([^/]+)\\.md\$#\\2#p" | sort -u)"
if [ -z "$ids" ]; then
  echo "dif results: this pull request changes no experiment file."
  exit 0
fi

files=()
for id in $ids; do
  out="$dir/$id.json"
  if dif results "$id" --json >"$out" 2>"$dir/err" && jq -e '.ok == true' "$out" >/dev/null 2>&1; then
    files+=("$out")
  else
    reason="$(jq -r '.error // empty' "$out" 2>/dev/null)"
    echo "::notice title=dif results::no results for ${id}${reason:+ (${reason})}"
  fi
done

if [ "${#files[@]}" -eq 0 ]; then
  exit 0
fi

body="$dir/body.md"
{
  echo "$MARKER"
  echo "## dif results"
  echo
  bash "$HERE/render-results.sh" "${files[@]}"
} >"$body"

existing="$(gh api --paginate "repos/${GITHUB_REPOSITORY}/issues/${PR}/comments" \
  --jq ".[] | select(.body | startswith(\"${MARKER}\")) | .id" 2>/dev/null | head -n 1)"

if [ -n "$existing" ]; then
  gh api -X PATCH "repos/${GITHUB_REPOSITORY}/issues/comments/${existing}" -F "body=@${body}" >/dev/null
else
  gh api -X POST "repos/${GITHUB_REPOSITORY}/issues/${PR}/comments" -F "body=@${body}" >/dev/null
fi || echo "::warning title=dif results::could not post the comment. The token needs pull-requests: write, and fork pull requests get a read-only token."

exit 0
