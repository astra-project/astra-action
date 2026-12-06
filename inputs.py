"""Who can get the content of each input of an ASTRA analysis.

    inputs.py INFO TOP VERDICT

INFO is what `astra info --json` prints for the analysis at TOP, the top of its repository. A
line for each input goes to standard output, and one word to the file VERDICT:

- `public`: anyone can get every input;
- `restricted`: every input is kept somewhere, and someone needs access for one;
- `unavailable`: no shared place is known for one;
- `unknown`: this couldn't be judged.

The inputs are those of the analyses in the working tree. An analysis read at a commit gives
its results, so its inputs aren't needed. Where an input's content is kept:

- in git: it is as public as the repository's `origin`;
- behind a Git LFS pointer: on the LFS server, which is asked for the object, first as anyone,
  then, for the repository's own server, with the job's token;
- behind a git-annex link: where the `git-annex` branch says. It is public where an address it
  gives answers anyone: a web address of the key, or its place in a special remote that has a
  public address. It is restricted where it is in another special remote, a folder aside. A
  copy only in someone's clone, or in a folder, is unavailable.

Nothing is downloaded: an address is asked for its first byte.
"""

from __future__ import annotations

import base64
import json
import os
import posixpath
import re
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

LEVELS = ("public", "restricted", "unavailable")
WEB = "00000000-0000-0000-0000-000000000001"  # git-annex's web remote
LFS_VERSION = "version https://git-lfs.github.com/spec/v1"
POINTER_MAX = 1024  # no pointer file, of Git LFS or git-annex, is longer
AGENT = {"User-Agent": "astra-action"}
TIMEOUT = 30


def git(top: str, *args: str) -> str | None:
    """What a git command prints, run in `top`; None where it fails."""
    done = subprocess.run(
        ["git", "--literal-pathspecs", "-C", top, *args], capture_output=True, check=False
    )
    return done.stdout.decode("utf-8", "replace") if done.returncode == 0 else None


def answers(address: str) -> bool:
    """Whether an http(s) address gives its content to anyone."""
    if urllib.parse.urlsplit(address).scheme not in ("http", "https"):
        return False
    request = urllib.request.Request(address, headers={**AGENT, "Range": "bytes=0-0"})
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT) as response:
            return response.status in (200, 206)
    except (OSError, ValueError):
        return False


def anyone_reads(remote: str) -> bool:
    """Whether a git remote answers with no credentials: none of the user's, nor the job's."""
    if re.match(r"^(ssh://|git@|[\w.-]+@[\w.-]+:)", remote):
        return False
    asks = ("GIT_ASKPASS", "SSH_ASKPASS", "GIT_CONFIG_COUNT", "GIT_CONFIG_PARAMETERS")
    env = {
        **{name: value for name, value in os.environ.items() if name not in asks},
        "GIT_CONFIG_GLOBAL": os.devnull,
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_TERMINAL_PROMPT": "0",
    }
    with tempfile.TemporaryDirectory() as nowhere:  # no repository's settings apply there
        try:
            done = subprocess.run(
                ["git", "ls-remote", "--quiet", remote, "HEAD"],
                cwd=nowhere, env=env, capture_output=True, check=False, timeout=TIMEOUT,
            )  # fmt: skip
        except subprocess.TimeoutExpired:
            return False
    return done.returncode == 0


def look(top: str, path: str) -> tuple[str, object]:
    """What git tracks at `path`: ("git", None), ("lfs", (oid, size)), ("annex", key), or
    ("untracked", None)."""
    entry = git(top, "ls-files", "--stage", "--", path)
    if not entry:
        return "untracked", None
    mode, blob = entry.split()[:2]
    if mode == "120000":
        target = git(top, "cat-file", "blob", blob) or ""
        found = re.search(r"(?:^|/)annex/objects/(?:.*/)?([^/]+)$", target)
        return ("annex", found[1]) if found else ("git", None)
    if int(git(top, "cat-file", "-s", blob) or POINTER_MAX + 1) > POINTER_MAX:
        return "git", None
    text = git(top, "cat-file", "blob", blob) or ""
    lines = text.split("\n")
    if lines[0] == LFS_VERSION:
        fields = dict(line.split(" ", 1) for line in lines[1:] if " " in line)
        oid, size = fields.get("oid", ""), fields.get("size", "")
        if re.fullmatch(r"sha256:[0-9a-f]{64}", oid) and size.isdigit():
            return "lfs", (oid.removeprefix("sha256:"), int(size))
    found = re.fullmatch(r"(?:.*/)?annex/objects/([^/\n]+)\n?", text)
    return ("annex", found[1]) if found else ("git", None)


class Lfs:
    """The LFS server of a repository, asked whether it has an object."""

    def __init__(self, top: str, origin: str | None) -> None:
        there = origin if origin and origin.startswith(("http://", "https://")) else None
        own = None if there is None else there.rstrip("/").removesuffix(".git") + ".git/info/lfs"
        named = git(top, "config", "--file", ".lfsconfig", "--get", "lfs.url")
        self.server = (named or "").strip() or own
        # The job's token goes to the server of the repository the job runs for, and to no other:
        # `.lfsconfig` is the repository's to write, a pull request's too.
        runs_for = f"{os.environ.get('GITHUB_SERVER_URL')}/{os.environ.get('GITHUB_REPOSITORY')}"
        token = os.environ.get("ASTRA_TOKEN")
        self.token = token if token and self.server == f"{runs_for}.git/info/lfs" else None

    def _has(self, oid: str, size: int, token: str | None) -> bool | None:
        """Whether the server has the object; None where it won't say without access."""
        body = {
            "operation": "download",
            "transfers": ["basic"],
            "objects": [{"oid": oid, "size": size}],
            "hash_algo": "sha256",
        }
        headers = {
            **AGENT,
            "Accept": "application/vnd.git-lfs+json",
            "Content-Type": "application/vnd.git-lfs+json",
        }
        if token:
            basic = base64.b64encode(f"x-access-token:{token}".encode()).decode()
            headers["Authorization"] = f"Basic {basic}"
        request = urllib.request.Request(
            f"{self.server}/objects/batch", json.dumps(body).encode(), headers
        )
        try:
            with urllib.request.urlopen(request, timeout=TIMEOUT) as response:
                answer = json.load(response)
        except urllib.error.HTTPError as error:
            # GitHub answers 404 for a private repository's, so as not to say it exists.
            return None if error.code in (401, 403, 404) else False
        except (OSError, ValueError):
            return False
        objects = answer.get("objects") or [{}]
        return "download" in (objects[0].get("actions") or {})

    def verdict(self, oid: str, size: int) -> tuple[str, str]:
        if self.server is None:
            return "unavailable", "no LFS server is known"
        if not self.server.startswith(("http://", "https://")):
            return "restricted", f"on {self.server}"
        has = self._has(oid, size, None)
        if has:
            return "public", f"on {self.server}"
        if has is None and self.token:
            if self._has(oid, size, self.token):
                return "restricted", f"on {self.server}, with access"
            return "unavailable", f"not on {self.server}"
        if has is None:
            return "restricted", f"{self.server} asks for access"
        return "unavailable", f"not on {self.server}"


class Annex:
    """The `git-annex` branch of a repository: where it says each key is kept."""

    def __init__(self, top: str) -> None:
        self.top = top
        self.branch = next(
            (
                ref
                for ref in ("refs/remotes/origin/git-annex", "refs/heads/git-annex")
                if git(top, "rev-parse", "--verify", "--quiet", ref)
            ),
            None,
        )
        names = "" if self.branch is None else git(top, "ls-tree", "-r", "--name-only", self.branch)
        self.files = {posixpath.basename(name): name for name in (names or "").splitlines()}
        self.remotes = {}  # a special remote's settings, by its UUID
        for line in self._read("remote.log"):
            uuid, *settings = line.split()
            self.remotes[uuid] = dict(s.split("=", 1) for s in settings if "=" in s)
        self.dead = {uuid for uuid, state in self._latest("trust.log", 0, 1).items() if state == "X"}

    def _read(self, name: str) -> list[str]:
        path = self.files.get(name)
        text = None if path is None else git(self.top, "show", f"{self.branch}:{path}")
        return [line for line in (text or "").splitlines() if line.strip()]

    def _latest(self, name: str, what: int, state: int, stamp: int | None = None) -> dict[str, str]:
        """The newest state of each thing a log names: its fields are separated by spaces."""
        newest: dict[str, tuple[float, str]] = {}
        for line in self._read(name):
            fields = line.split()
            if len(fields) <= max(what, state):
                continue
            when = fields[-1].removeprefix("timestamp=") if stamp is None else fields[stamp]
            try:
                time = float(when.rstrip("s"))
            except ValueError:
                time = 0.0
            if fields[what] not in newest or time >= newest[fields[what]][0]:
                newest[fields[what]] = (time, fields[state])
        return {thing: value for thing, (_, value) in newest.items()}

    def _address(self, uuid: str, key: str) -> str | None:
        """Where a special remote gives a key to anyone, if it does."""
        remote = self.remotes.get(uuid, {})
        if remote.get("exporttree") == "yes":
            return None  # it keeps files under their own names, which a key doesn't give
        name = urllib.parse.quote(remote.get("fileprefix", "") + key)
        if remote.get("publicurl"):
            return remote["publicurl"].rstrip("/") + "/" + name
        aws = remote.get("host", "s3.amazonaws.com") == "s3.amazonaws.com"
        if remote.get("type") == "S3" and remote.get("public") == "yes" and aws and "bucket" in remote:
            return f"https://{remote['bucket']}.s3.amazonaws.com/{name}"
        return None

    def verdict(self, key: str) -> tuple[str, str]:
        if self.branch is None:
            return "unavailable", "the repository has no git-annex branch"
        has = {
            uuid
            for uuid, state in self._latest(f"{key}.log", 2, 1, 0).items()
            if state == "1" and uuid not in self.dead
        }
        addresses = [a for a, state in self._latest(f"{key}.log.web", 2, 1, 0).items() if state == "1"]
        addresses += [a for a in (self._address(uuid, key) for uuid in sorted(has)) if a]
        for address in addresses:
            if answers(address):
                return "public", f"at {address}"
        for uuid in sorted(has):
            remote = self.remotes.get(uuid)
            if remote is not None and remote.get("type") != "directory":
                return "restricted", f"in the special remote {remote.get('name', uuid)}"
        if has - {WEB}:
            return "unavailable", "only in a clone or a folder, which no one else can reach"
        return "unavailable", "the git-annex branch gives no place that answers"


def main(info_file: str, top: str, verdict_file: str) -> None:
    info = json.loads(Path(info_file).read_text(encoding="utf-8"))
    paths: list[str] = []
    for analysis in info["analyses"]:
        if analysis.get("commit"):
            continue
        for entry in analysis["inputs"]:
            path = posixpath.normpath(posixpath.join(analysis["folder"], entry["path"]))
            if path not in paths:
                paths.append(path)

    origin = (git(top, "remote", "get-url", "origin") or "").strip() or None
    lfs, annex = Lfs(top, origin), Annex(top)
    in_git: tuple[str, str] | None = None
    worst = 0
    for path in paths:
        kind, what = look(top, path)
        if kind == "lfs":
            tool, (level, why) = "Git LFS", lfs.verdict(*what)  # type: ignore[misc]
        elif kind == "annex":
            tool, (level, why) = "git-annex", annex.verdict(str(what))
        elif kind == "git":
            if in_git is None:
                if origin is None:
                    in_git = ("unavailable", "the repository has no origin")
                elif anyone_reads(origin):
                    in_git = ("public", f"in {origin}")
                else:
                    in_git = ("restricted", f"in {origin}, with access")
            tool, (level, why) = "git", in_git
        else:
            tool, level, why = "git", "unavailable", "git doesn't track it"
        worst = max(worst, LEVELS.index(level))
        print(f"{path}  {tool}  {level}  {why}")
    if not paths:
        print("The analysis has no input.")
    Path(verdict_file).write_text(LEVELS[worst] + "\n", encoding="utf-8")


if __name__ == "__main__":
    try:
        main(*sys.argv[1:4])
    except Exception as error:  # never the job's failure: the verdict is `unknown`
        print(f"The inputs couldn't be judged: {error!r}")
        Path(sys.argv[3]).write_text("unknown\n", encoding="utf-8")
