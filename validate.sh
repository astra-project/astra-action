#!/usr/bin/env bash
# Validate the ASTRA analysis in $ASTRA_PATH with astra-tools, and report it to GitHub Actions:
# an annotation for each rule broken, a job summary, and the output `valid`.
#
# Exits 0 when the analysis is valid, 1 when it breaks a MUST, and with astra's own code when
# astra can't validate it.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
: "${GITHUB_OUTPUT:=/dev/null}" "${GITHUB_STEP_SUMMARY:=/dev/null}"

# The astra-tools line that reads ASTRA 0.1. A bare version is taken exactly.
tools=${ASTRA_TOOLS_VERSION:-">=0.3.0rc1,<0.4"}
case $tools in [0-9]*) tools="==$tools" ;; esac

# The analysis's repository may be a Python project: its uv settings and Python don't apply.
# uv takes a release candidate only of a package that is asked for with one, and astra-tools
# needs astra-spec's until astra-spec 0.1.0 is released, so astra-spec is asked for too.
astra() {
  uvx --no-config --python ">=3.11" \
    --from "astra-tools$tools" --with "astra-spec>=0.0.0rc0" astra "$@"
}

version=$(astra --version)
echo "$version"

# What astra prints quotes the analysis, so nothing in it is to be read as a workflow command.
report=$(mktemp)
token=$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')
echo "::add-matcher::$here/problem-matcher.json"
echo "::stop-commands::$token"
status=0
astra validate --skip-evidence "${ASTRA_PATH:-.}" 2>&1 | tee "$report" || status=${PIPESTATUS[0]}
echo "::$token::"
echo "::remove-matcher owner=astra::"

case $status in
  0) valid=true ;;
  1) valid=false ;;
  *)
    echo "::error title=ASTRA::astra couldn't validate the analysis (exit code $status)"
    exit "$status"
    ;;
esac
echo "valid=$valid" >> "$GITHUB_OUTPUT"

{
  if $valid; then echo "### ASTRA: valid"; else echo "### ASTRA: invalid"; fi
  echo
  echo '`````text'
  cat "$report"
  echo '`````'
  echo
  echo "Validated with astra-tools ${version##* }, against the rules of the [ASTRA specification](https://astra-spec.org)."
  if $valid && [ -n "${GITHUB_WORKFLOW_REF:-}" ]; then
    # The workflow that runs this job, for a reusable workflow the one that calls it.
    workflow=${GITHUB_WORKFLOW_REF%%@*}
    workflow=${workflow##*/}
    page="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/workflows/$workflow"
    if [ "${ASTRA_PRIVATE_REPOSITORY:-}" = true ] || [ "$GITHUB_SERVER_URL" != https://github.com ]; then
      # Shields.io reads no private repository: GitHub's own badge of the workflow.
      image="$page/badge.svg"
    else
      # The same status, drawn by Shields.io with the ASTRA mark: badge-logo.svg is
      # logo/astra-compact-dark.svg of astra-project/brand, without its title, description
      # and class names.
      logo=$(base64 < "$here/badge-logo.svg" | tr -d '\n' | sed 's/+/%2B/g; s|/|%2F|g; s/=/%3D/g')
      image="https://img.shields.io/github/actions/workflow/status/$GITHUB_REPOSITORY/$workflow"
      image="$image?label=ASTRA&labelColor=221F20&logo=data:image/svg%2Bxml;base64,$logo"
    fi
    echo
    echo "<details><summary>Badge for the README</summary>"
    echo
    echo '```markdown'
    echo "[![ASTRA]($image)]($page)"
    echo '```'
    echo
    echo "</details>"
  fi
} >> "$GITHUB_STEP_SUMMARY"

$valid
