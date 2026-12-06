#!/usr/bin/env bash
# Verify the ASTRA analysis in $ASTRA_PATH on three axes, and report them to GitHub Actions:
#
# - validity: `astra validate`, with an annotation for each rule broken;
# - inputs: who can get the content of each input (inputs.py);
# - sharing: whether others can find and reuse the repository (sharing.py).
#
# Writes a job summary and the outputs `valid`, `inputs` and `sharing`, and, with
# ASTRA_BADGES=true, publishes the badges (publish.sh).
#
# Exits 0 when the analysis is valid, 1 when it breaks a MUST, and with astra's own code when
# astra can't validate it. The other two axes never fail the job.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
: "${GITHUB_OUTPUT:=/dev/null}" "${GITHUB_STEP_SUMMARY:=/dev/null}"
top=${ASTRA_PATH:-.}
work=$(mktemp -d)

# The astra-tools line that reads ASTRA 0.1. A bare version is taken exactly.
tools=${ASTRA_TOOLS_VERSION:-">=0.3.0rc1,<0.4"}
case $tools in [0-9]*) tools="==$tools" ;; esac

# The analysis's repository may be a Python project: its uv settings and Python don't apply.
# uv takes a release candidate only of a package that is asked for with one, and astra-tools
# needs astra-spec's until astra-spec 0.1.0 is released, so astra-spec is asked for too.
# astra has no use for the token, so it doesn't get it.
astra() {
  env --unset=ASTRA_TOKEN uvx --no-config --python ">=3.11" \
    --from "astra-tools$tools" --with "astra-spec>=0.0.0rc0" astra "$@"
}
python() {
  uv run --no-project --no-config --python ">=3.11" "$@"
}

# What astra and the checks print quotes the analysis, so nothing in it is to be read as a
# workflow command: `quote` prints a file with the commands paused.
quote() {
  local stop
  stop=$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')
  echo "::stop-commands::$stop"
  cat "$1"
  echo "::$stop::"
}

version=$(astra --version)
echo "$version"

# Validity. The matcher makes an annotation of each rule broken.
status=0
astra validate --skip-evidence "$top" > "$work/validity" 2>&1 || status=$?
echo "::add-matcher::$here/problem-matcher.json"
quote "$work/validity"
echo "::remove-matcher owner=astra::"
case $status in
  0) valid=true validity=valid ;;
  1) valid=false validity=invalid ;;
  *)
    echo "::error title=ASTRA::astra couldn't validate the analysis (exit code $status)"
    exit "$status"
    ;;
esac

# Inputs. Only a valid analysis resolves, so only its inputs are listed.
if ! $valid; then
  echo "The inputs of an invalid analysis aren't listed." > "$work/inputs"
elif astra info --json --file "$top" > "$work/info.json" 2> /dev/null; then
  python "$here/inputs.py" "$work/info.json" "$top" "$work/inputs.verdict" > "$work/inputs" 2>&1 || true
else
  echo "astra couldn't list the inputs." > "$work/inputs"
fi
inputs=$(cat "$work/inputs.verdict" 2> /dev/null || true)
case $inputs in public | restricted | unavailable) ;; *) inputs=unknown ;; esac
echo
echo "Inputs: $inputs"
quote "$work/inputs"

# Sharing.
python "$here/sharing.py" "$work/sharing.verdict" > "$work/sharing" 2>&1 || true
sharing=$(cat "$work/sharing.verdict" 2> /dev/null || true)
case $sharing in open | no-license | no-topic | private) ;; *) sharing=unknown ;; esac
echo
echo "Sharing: ${sharing//-/ }"
quote "$work/sharing"

{
  echo "valid=$valid"
  echo "inputs=$inputs"
  echo "sharing=$sharing"
} >> "$GITHUB_OUTPUT"

{
  echo "### ASTRA"
  echo
  echo "| Axis | Verdict |"
  echo "|---|---|"
  echo "| Validity | **$validity** |"
  echo "| Inputs | **$inputs** |"
  echo "| Sharing | **${sharing//-/ }** |"
  for axis in validity inputs sharing; do
    echo
    if [ "$axis" = validity ] && ! $valid; then echo "<details open>"; else echo "<details>"; fi
    echo "<summary>The report on $axis</summary>"
    echo
    echo '`````text'
    cat "$work/$axis"
    echo '`````'
    echo
    echo "</details>"
  done
  echo
  echo "Verified with astra-tools ${version##* }, against the rules of the [ASTRA specification](https://astra-spec.org)."
} >> "$GITHUB_STEP_SUMMARY"

if [ "${ASTRA_BADGES:-}" = true ]; then
  bash "$here/publish.sh" "$validity" "$inputs" "$sharing" || true
fi

$valid
