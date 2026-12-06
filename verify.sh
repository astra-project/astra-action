#!/usr/bin/env bash
# Verify the ASTRA analysis in $ASTRA_PATH on three axes, and report them to GitHub Actions:
#
# - validity: `astra validate`, with an annotation for each rule broken;
# - data: who can get the content of each input (data.py);
# - repo: whether others can find and reuse the repository (repo.py).
#
# FAIR sums up the data and the repository in one word.
#
# Writes a job summary and the outputs `valid`, `data`, `repo` and `fair`, and, with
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

# The data. Only a valid analysis resolves, so only its inputs are listed.
if ! $valid; then
  echo "The inputs of an invalid analysis aren't listed." > "$work/data"
elif astra info --json --file "$top" > "$work/info.json" 2> /dev/null; then
  python "$here/data.py" "$work/info.json" "$top" "$work/data.verdict" > "$work/data" 2>&1 || true
else
  echo "astra couldn't list the inputs." > "$work/data"
fi
data=$(cat "$work/data.verdict" 2> /dev/null || true)
case $data in public | restricted | unavailable) ;; *) data=unknown ;; esac
echo
echo "Data: $data"
quote "$work/data"

# The repository.
python "$here/repo.py" "$work/repo.verdict" > "$work/repo" 2>&1 || true
repo=$(cat "$work/repo.verdict" 2> /dev/null || true)
case $repo in open | no-license | no-topic | private) ;; *) repo=unknown ;; esac
echo
echo "Repository: ${repo//-/ }"
quote "$work/repo"

# FAIR sums up the data and the repository: it is the worse of the two. One that isn't met
# settles it, whatever isn't known of the other.
level() {
  case $1 in
    public | open) echo 0 ;;
    restricted | no-license | no-topic) echo 1 ;;
    unavailable | private) echo 3 ;;
    *) echo 2 ;;
  esac
}
worst=$(level "$data")
if [ "$(level "$repo")" -gt "$worst" ]; then worst=$(level "$repo"); fi
case $worst in 0) fair=yes ;; 1) fair=partly ;; 2) fair=unknown ;; *) fair=no ;; esac
echo
echo "FAIR: $fair"

{
  echo "valid=$valid"
  echo "data=$data"
  echo "repo=$repo"
  echo "fair=$fair"
} >> "$GITHUB_OUTPUT"

{
  echo "### ASTRA"
  echo
  echo "| Axis | Verdict |"
  echo "|---|---|"
  echo "| Validity | **$validity** |"
  echo "| Data | **$data** |"
  echo "| Repository | **${repo//-/ }** |"
  echo "| FAIR: the data and the repository | **$fair** |"
  for axis in validity data repo; do
    echo
    if [ "$axis" = validity ] && ! $valid; then echo "<details open>"; else echo "<details>"; fi
    case $axis in
      validity) echo "<summary>The report on the validity</summary>" ;;
      data) echo "<summary>The report on the data</summary>" ;;
      repo) echo "<summary>The report on the repository</summary>" ;;
    esac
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
  bash "$here/publish.sh" "$validity" "$data" "$repo" "$fair" || true
fi

$valid
