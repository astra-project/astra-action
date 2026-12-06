"""Whether others can find and reuse the repository of an ASTRA analysis on GitHub.

    sharing.py VERDICT

Asks GitHub for the repository the job runs for, prints a line for each of three things, and
writes one word to the file VERDICT, the first of these that applies:

- `private`: the repository isn't public;
- `no-license`: GitHub recognises no license in it. The licenses GitHub recognises are those
  of choosealicense.com, all of them open ones;
- `no-topic`: it doesn't have the topic `astra-analysis`, by which analyses are found;
- `open`: it is public, has an open license and the topic;
- `unknown`: GitHub couldn't be asked.
"""

from __future__ import annotations

import json
import os
import sys
import urllib.request
from pathlib import Path

TOPIC = "astra-analysis"


def repository() -> dict:
    """The repository, as GitHub's API gives it. `ASTRA_REPOSITORY_FILE` names a file to read
    it from in its place, for the tests."""
    file = os.environ.get("ASTRA_REPOSITORY_FILE")
    if file:
        return json.loads(Path(file).read_text(encoding="utf-8"))
    api = os.environ.get("GITHUB_API_URL", "https://api.github.com")
    headers = {"User-Agent": "astra-action", "Accept": "application/vnd.github+json"}
    if os.environ.get("ASTRA_TOKEN"):
        headers["Authorization"] = f"Bearer {os.environ['ASTRA_TOKEN']}"
    request = urllib.request.Request(f"{api}/repos/{os.environ['GITHUB_REPOSITORY']}", None, headers)
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def main(verdict_file: str) -> None:
    repo = repository()
    public = repo.get("visibility", "private" if repo.get("private", True) else "public") == "public"
    license = (repo.get("license") or {}).get("spdx_id")
    licensed = license not in (None, "NOASSERTION")
    topic = TOPIC in (repo.get("topics") or [])
    print(f"{'yes' if public else 'no '}  the repository is public")
    print(f"{'yes' if licensed else 'no '}  it has an open license" + (f": {license}" if licensed else ""))
    print(f"{'yes' if topic else 'no '}  it has the topic {TOPIC}")
    verdict = "private" if not public else "no-license" if not licensed else "no-topic" if not topic else "open"
    Path(verdict_file).write_text(verdict + "\n", encoding="utf-8")


if __name__ == "__main__":
    try:
        main(sys.argv[1])
    except Exception as error:  # never the job's failure: the verdict is `unknown`
        print(f"GitHub couldn't be asked about the repository: {error!r}")
        Path(sys.argv[1]).write_text("unknown\n", encoding="utf-8")
