#!/usr/bin/env bash
# Publish the badges of an ASTRA analysis: one SVG for each axis, with its verdict, and one
# for FAIR, as the one commit of a branch of the analysis's repository, which a README shows
# them from.
#
#   publish.sh VALIDITY DATA REPO FAIR
#
# Never fails the job: where the branch can't be written, a warning says why.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
: "${GITHUB_STEP_SUMMARY:=/dev/null}"
branch=${ASTRA_BADGES_BRANCH:-astra-badges}
repository="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY"

work=$(mktemp -d)
cp "$here/badges/validity/$1.svg" "$work/validity.svg"
cp "$here/badges/data/$2.svg" "$work/data.svg"
cp "$here/badges/repo/$3.svg" "$work/repo.svg"
cp "$here/badges/fair/$4.svg" "$work/fair.svg"
cat > "$work/badges.json" <<EOF
{
  "validity": "$1",
  "data": "$2",
  "repo": "$3",
  "fair": "$4",
  "commit": "${GITHUB_SHA:-}"
}
EOF
cat > "$work/README.md" <<EOF
The badges of this repository's ASTRA analysis, as
[astra-action](https://github.com/astra-project/astra-action) last found it. This branch is
written over at each run: change nothing here.
EOF

# One commit, written over what was there: the branch keeps no history. The settings of the
# runner's git don't apply: the token given here is the only access.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0
export GIT_AUTHOR_NAME="github-actions[bot]" GIT_COMMITTER_NAME="github-actions[bot]"
export GIT_AUTHOR_EMAIL="41898282+github-actions[bot]@users.noreply.github.com"
export GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
git -C "$work" init --quiet --initial-branch=badges
git -C "$work" add --all
git -C "$work" commit --quiet --message "The badges at ${GITHUB_SHA:-the last run}"

# `ASTRA_BADGES_REMOTE` names another remote to write to, for the tests.
push=(git -C "$work")
if [ -z "${ASTRA_BADGES_REMOTE:-}" ]; then
  basic=$(printf 'x-access-token:%s' "${ASTRA_TOKEN:-}" | base64 | tr -d '\n')
  echo "::add-mask::$basic"
  push+=(-c "http.extraheader=AUTHORIZATION: basic $basic")
fi
push+=(push --quiet --force "${ASTRA_BADGES_REMOTE:-$repository.git}" "HEAD:refs/heads/$branch")

if "${push[@]}"; then
  echo "Published the badges to the branch $branch."
  # The workflow that runs this job, for a reusable workflow the one that calls it.
  workflow=${GITHUB_WORKFLOW_REF:-}
  workflow=${workflow%%@*}
  runs="$repository/actions/workflows/${workflow##*/}"
  {
    echo
    echo "<details><summary>Badges for the README</summary>"
    echo
    echo '```markdown'
    echo "[![ASTRA validity]($repository/raw/$branch/validity.svg)]($runs)"
    echo "[![ASTRA data]($repository/raw/$branch/data.svg)]($runs)"
    echo "[![ASTRA repository]($repository/raw/$branch/repo.svg)]($runs)"
    echo '```'
    echo
    echo "Or, with the data and the repository in one badge:"
    echo
    echo '```markdown'
    echo "[![ASTRA validity]($repository/raw/$branch/validity.svg)]($runs)"
    echo "[![ASTRA FAIR]($repository/raw/$branch/fair.svg)]($runs)"
    echo '```'
    echo
    echo "</details>"
  } >> "$GITHUB_STEP_SUMMARY"
else
  echo "::warning title=ASTRA::The badges weren't published: the job can't write the branch $branch. Give it the permission \`contents: write\`."
fi
