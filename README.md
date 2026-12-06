# astra-action

Verifies the [ASTRA](https://astra-spec.org) analysis of a repository on GitHub Actions, on
three axes, and gives the repository a badge for each.

![ASTRA: valid](badges/validity/valid.svg)
![data: public](badges/data/public.svg)
![repo: open](badges/repo/open.svg)

| Badge | The question |
|---|---|
| **ASTRA** | Does the analysis hold to the specification? |
| **data** | Can anyone get the content of every input? |
| **repo** | Can others find the repository, and reuse it? |

A fourth badge, **FAIR**, sums up the data and the repository in one word, for a README that
shows two badges in place of three:

![ASTRA: valid](badges/validity/valid.svg)
![FAIR: yes](badges/fair/yes.svg)

## Use it

Add `.github/workflows/astra.yml` to the repository of the analysis:

```yaml
name: ASTRA

on:
  push:
    branches: [main]
  pull_request:

jobs:
  astra:
    permissions:
      contents: write
    uses: astra-project/astra-action/.github/workflows/astra.yml@main
```

The job fails when the analysis is invalid, and only then. The data and the repository fail
nothing: the badges and the run's summary report them. Each rule broken is an annotation on
the line that breaks it.

`contents: write` lets a run on the default branch publish the badges. Without it the analysis
is verified all the same, and a warning says that the badges weren't published. To publish
none, call the workflow `with: badges: false`.

## The badges

A run on the default branch writes the four badges to the branch `astra-badges` of the
repository, as one commit that the next run replaces. Add them to the README of the analysis,
with its repository in place of `OWNER/REPO`:

```markdown
[![ASTRA validity](https://github.com/OWNER/REPO/raw/astra-badges/validity.svg)](https://github.com/OWNER/REPO/actions/workflows/astra.yml)
[![ASTRA data](https://github.com/OWNER/REPO/raw/astra-badges/data.svg)](https://github.com/OWNER/REPO/actions/workflows/astra.yml)
[![ASTRA repository](https://github.com/OWNER/REPO/raw/astra-badges/repo.svg)](https://github.com/OWNER/REPO/actions/workflows/astra.yml)
```

Or, with the data and the repository in one badge:

```markdown
[![ASTRA validity](https://github.com/OWNER/REPO/raw/astra-badges/validity.svg)](https://github.com/OWNER/REPO/actions/workflows/astra.yml)
[![ASTRA FAIR](https://github.com/OWNER/REPO/raw/astra-badges/fair.svg)](https://github.com/OWNER/REPO/actions/workflows/astra.yml)
```

The summary of a run that publishes them gives these lines with the repository filled in.
GitHub serves a branch's files from a cache, so a badge can follow its run by a few minutes.

| Badge | Meaning |
|---|---|
| ![ASTRA: valid](badges/validity/valid.svg) | No analysis of the stack breaks a MUST |
| ![ASTRA: invalid](badges/validity/invalid.svg) | One does |
| ![data: public](badges/data/public.svg) | Anyone can get the content of every input |
| ![data: restricted](badges/data/restricted.svg) | Every input is kept in a shared place, and one needs access |
| ![data: unavailable](badges/data/unavailable.svg) | No shared place is known for one |
| ![data: unknown](badges/data/unknown.svg) | The inputs couldn't be judged, as those of an invalid analysis |
| ![repo: open](badges/repo/open.svg) | The repository is public, has an open license and the topic `astra-analysis` |
| ![repo: no license](badges/repo/no-license.svg) | It is public, and GitHub recognises no license in it |
| ![repo: no topic](badges/repo/no-topic.svg) | It is public and licensed, without the topic |
| ![repo: private](badges/repo/private.svg) | It isn't public |
| ![repo: unknown](badges/repo/unknown.svg) | GitHub couldn't be asked |
| ![FAIR: yes](badges/fair/yes.svg) | The data is public and the repository is open |
| ![FAIR: partly](badges/fair/partly.svg) | One of the two is met in part, and neither is unmet |
| ![FAIR: no](badges/fair/no.svg) | The data is unavailable, or the repository is private |
| ![FAIR: unknown](badges/fair/unknown.svg) | One of the two isn't known, and the other doesn't settle it |

The label has the charcoal and the mark of the [ASTRA brand](https://github.com/astra-project/brand).
The verdict is green where the axis is met, the brand's blue ink where it is met in part, red
where it isn't, and gray where it isn't known.

## What is verified

### Validity

`astra validate`, of [astra-tools](https://github.com/astra-project/astra-tools). An analysis
is **valid** when no analysis of its stack breaks a MUST of the specification's parse, schema
and validator rules. `astra validate` runs no recipe and reads no result.

### The data

The data is the inputs that the analyses in the repository declare. An input is a file in
git, or a stand-in for one: a Git LFS pointer or a git-annex link. Its content is looked for
where git says it is kept:

| The input is | `public` | `restricted` | `unavailable` |
|---|---|---|---|
| a file in git | Anyone can read the repository | The repository asks for access | |
| a Git LFS pointer | The LFS server gives the object to anyone | It asks for access | It doesn't have the object |
| a git-annex link | An address that the `git-annex` branch gives answers anyone | The content is in a special remote with no such address: a server over ssh, a private bucket | It is only in someone's clone, or in a folder |

The verdict is that of the input that is hardest to get. An analysis with no input is `public`.

For git-annex, the addresses asked are the web addresses of the key, its place in a special
remote that has a `publicurl`, and its place in a public S3 bucket. Other special remotes
aren't asked: the `git-annex` branch says what they hold.

What this doesn't verify:

- **That the analysis reproduces.** Nothing is run, and nothing is downloaded: an address is
  asked for its first byte.
- **What a recipe reads without declaring it**, such as an absolute path on a cluster.
- **The results an analysis reads from another** at a commit, and the environments of the
  recipes.

The job's token goes to GitHub alone: to the repository's own LFS server, and to no server
that `.lfsconfig` names.

### The repository

GitHub is asked three things about the repository, and the badge names the first that fails:

1. **It is public.**
2. **It has an open license.** GitHub recognises the licenses of
   [choosealicense.com](https://choosealicense.com/licenses/), which are open ones. A license
   it doesn't recognise counts as none.
3. **It has the topic `astra-analysis`**, by which registries find the analyses on GitHub.

### FAIR

The FAIR badge is the worse of the data badge and the repo badge: `yes` where both are met,
`partly` where one is met in part, `no` where one isn't met.

It sums up these two badges, and is no assessment against the
[FAIR principles](https://www.go-fair.org/fair-principles/). Of what they ask, it looks at
where an analysis is found (the topic), at who can get the data, and at the license. It looks
for no persistent identifier. And the principles accept data that asks for access, which
counts here as met in part.

## The action

The workflow above checks out the repository, with its whole history and its submodules, and
runs the action of this repository. A workflow with steps of its own uses the action:

```yaml
jobs:
  astra:
    runs-on: ubuntu-latest
    permissions:
      contents: write
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0
          submodules: recursive
      - uses: astra-project/astra-action@main
        with:
          badges: ${{ github.ref == 'refs/heads/main' }}
```

| Input | Meaning | Default |
|---|---|---|
| `path` | The folder of the analysis, which is the top of its repository | `.` |
| `version` | The astra-tools to validate with: a version (`0.3.0`) or a version specifier (`>=0.3,<0.4`) | The newest release of the line that reads ASTRA 0.1 |
| `badges` | `true` to publish the badges, which needs `contents: write` | `false` |
| `badges-branch` | The branch the badges are published to, written over at each run | `astra-badges` |
| `token` | The token that asks GitHub about the repository and its Git LFS objects, and writes the badges | The job's token |

| Output | Meaning |
|---|---|
| `valid` | `true` when the analysis is valid, `false` when it breaks a MUST |
| `data` | `public`, `restricted`, `unavailable` or `unknown` |
| `repo` | `open`, `no-license`, `no-topic`, `private` or `unknown` |
| `fair` | `yes`, `partly`, `no` or `unknown` |

## Develop it

`tests/test.sh` runs the tests: it makes an analysis for each case, in a repository of its
own, and compares the verdicts. `python3 tools/render_badges.py` draws the badges of `badges/`
again, after a change to a label or a colour.

## License

BSD 3-Clause, see [LICENSE](LICENSE).
