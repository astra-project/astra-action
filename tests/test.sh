#!/usr/bin/env bash
# The tests of the three axes. Each case is an analysis in a repository of its own, made here,
# that verify.sh judges: its outputs are compared with the verdicts expected.
#
#   tests/test.sh
#
# The two cases of Git LFS ask the LFS server of this repository on GitHub, and so run only
# with GITHUB_REPOSITORY and ASTRA_TOKEN set, and LFS_EXPECT, the verdict of an object it has:
# `public` where this repository is public, `restricted` where it is private.
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
export GIT_CONFIG_GLOBAL="$work/gitconfig" GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME="ASTRA action" GIT_AUTHOR_EMAIL=action@astra.invalid
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
git config --global init.defaultBranch main
git config --global protocol.file.allow always
: "${GITHUB_SERVER_URL:=https://github.com}"
export GITHUB_SERVER_URL
failed=0

# analysis NAME [INPUT]: a repository with an analysis, which has the input INPUT if given.
analysis() {
  mkdir -p "$work/$1/data"
  git -C "$work/$1" init --quiet
  {
    echo 'spec_version: "0.1.0"'
    echo "label: $1"
    if [ -n "${2:-}" ]; then printf 'inputs:\n  input:\n    path: %s\n' "$2"; fi
  } > "$work/$1/astra.yaml"
}

# published NAME: commit everything, and give the repository an origin that anyone reads.
published() {
  commit "$1"
  git clone --quiet --bare "$work/$1" "$work/$1.git"
  git -C "$work/$1" remote add origin "$work/$1.git"
}

commit() {
  git -C "$work/$1" add --all
  git -C "$work/$1" commit --quiet --message files
}

# annexed NAME KEY: the input `data/input.txt` is a git-annex link to KEY.
annexed() {
  ln -s "../.git/annex/objects/aa/bb/$2/$2" "$work/$1/data/input.txt"
}

# annex NAME FILE LINE...: write a file of the repository's git-annex branch.
annex() {
  local repo=$work/$1 file=$2 blob tree parent
  shift 2
  export GIT_INDEX_FILE="$work/annex-index"
  rm -f "$GIT_INDEX_FILE"
  parent=$(git -C "$repo" rev-parse --quiet --verify refs/heads/git-annex || true)
  if [ -n "$parent" ]; then git -C "$repo" read-tree "$parent"; fi
  blob=$(printf '%s\n' "$@" | git -C "$repo" hash-object -w --stdin)
  git -C "$repo" update-index --add --cacheinfo "100644,$blob,$file"
  tree=$(git -C "$repo" write-tree)
  git -C "$repo" update-ref refs/heads/git-annex \
    "$(git -C "$repo" commit-tree "$tree" ${parent:+-p "$parent"} -m update)"
  unset GIT_INDEX_FILE
}

# expect NAME KEY=VALUE...: verify.sh gives these outputs for the analysis.
expect() {
  local name=$1 line
  shift
  : > "$work/output"
  ASTRA_PATH="$work/$name" GITHUB_OUTPUT="$work/output" GITHUB_STEP_SUMMARY=/dev/null \
    ASTRA_REPOSITORY_FILE="${REPOSITORY:-$root/tests/repo/open.json}" \
    bash "$root/verify.sh" > "$work/log" 2>&1 || true
  for line in "$@"; do
    if grep --quiet --line-regexp --fixed-strings "$line" "$work/output"; then
      echo "ok    $name: $line"
    else
      echo "FAIL  $name: expected $line, got: $(tr '\n' ' ' < "$work/output")"
      sed 's/^/      | /' "$work/log"
      failed=1
    fi
  done
}

KEY=SHA256E-s1586--160a0c12a2a22192d01a546c4bcfa255c5294765f4a186155d0b960cb517aa62.txt
CLONE=cba300f3-ac8d-4e0d-9516-a7778042e56f
REMOTE=0fab48db-5071-4989-a0c7-bfa0b196fa0e
WEB=00000000-0000-0000-0000-000000000001

# Validity.
analysis valid
published valid
expect valid valid=true data=public fair=yes

analysis invalid data/missing.csv
published invalid
expect invalid valid=false data=unknown fair=unknown

# Inputs in git: as public as the origin.
analysis git-public data/input.csv
echo "a,b" > "$work/git-public/data/input.csv"
published git-public
expect git-public data=public

analysis git-restricted data/input.csv
echo "a,b" > "$work/git-restricted/data/input.csv"
commit git-restricted
git -C "$work/git-restricted" remote add origin git@example.org:someone/analysis.git
expect git-restricted data=restricted fair=partly

analysis git-unpublished data/input.csv
echo "a,b" > "$work/git-unpublished/data/input.csv"
commit git-unpublished
expect git-unpublished data=unavailable fair=no

# Inputs behind git-annex: where the git-annex branch says.
analysis annex-web data/input.txt
annexed annex-web "$KEY"
annex annex-web "aaa/bbb/$KEY.log" "1796573123s 1 $WEB" "1796573123s 1 $CLONE"
annex annex-web "aaa/bbb/$KEY.log.web" \
  "1796573123s 1 https://raw.githubusercontent.com/astra-project/astra-spec/main/LICENSE"
published annex-web
expect annex-web valid=true data=public

analysis annex-remote data/input.txt
annexed annex-remote "$KEY"
annex annex-remote remote.log \
  "$REMOTE encryption=none name=store rsyncurl=example.org:/srv/annex type=rsync timestamp=1796573123s"
annex annex-remote "aaa/bbb/$KEY.log" "1796573123s 1 $REMOTE" "1796573123s 1 $CLONE"
published annex-remote
expect annex-remote data=restricted

analysis annex-clone data/input.txt
annexed annex-clone "$KEY"
annex annex-clone "aaa/bbb/$KEY.log" "1796573123s 1 $CLONE"
published annex-clone
expect annex-clone data=unavailable

# Inputs behind Git LFS: what the LFS server says.
if [ -n "${GITHUB_REPOSITORY:-}" ] && [ -n "${ASTRA_TOKEN:-}" ]; then
  export GITHUB_REPOSITORY ASTRA_TOKEN
  analysis lfs-kept data/input.csv
  git -C "$root" cat-file blob HEAD:tests/lfs/table.csv > "$work/lfs-kept/data/input.csv"
  commit lfs-kept
  git -C "$work/lfs-kept" remote add origin "$GITHUB_SERVER_URL/$GITHUB_REPOSITORY"
  expect lfs-kept valid=true "data=${LFS_EXPECT:?}"

  analysis lfs-lost data/input.csv
  printf 'version https://git-lfs.github.com/spec/v1\noid sha256:%064d\nsize 7\n' 0 \
    > "$work/lfs-lost/data/input.csv"
  commit lfs-lost
  git -C "$work/lfs-lost" remote add origin "$GITHUB_SERVER_URL/$GITHUB_REPOSITORY"
  expect lfs-lost data=unavailable
else
  echo "skip  lfs-kept, lfs-lost: GITHUB_REPOSITORY and ASTRA_TOKEN aren't set"
fi

# The repository: what GitHub says of it.
for verdict in open:yes no-topic:partly no-license:partly private:no; do
  REPOSITORY="$root/tests/repo/${verdict%:*}.json" expect valid "repo=${verdict%:*}" "fair=${verdict#*:}"
done

# The badges: one commit on a branch, with an SVG for each axis and one for FAIR.
git init --quiet --bare "$work/badges.git"
ASTRA_BADGES_REMOTE="$work/badges.git" GITHUB_REPOSITORY=someone/analysis GITHUB_SHA=abc \
  GITHUB_STEP_SUMMARY=/dev/null bash "$root/publish.sh" valid restricted no-topic partly > "$work/log" 2>&1
for badge in validity/valid data/restricted repo/no-topic fair/partly; do
  if git -C "$work/badges.git" cat-file blob "astra-badges:${badge%/*}.svg" 2> /dev/null |
    cmp --silent - "$root/badges/$badge.svg"; then
    echo "ok    badges: ${badge%/*}.svg is $badge.svg"
  else
    echo "FAIL  badges: ${badge%/*}.svg isn't $badge.svg"
    sed 's/^/      | /' "$work/log"
    failed=1
  fi
done

exit "$failed"
