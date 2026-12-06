# astra-action

Validates the [ASTRA](https://astra-spec.org) analysis of a repository on GitHub Actions, and
gives the repository a badge.

It runs `astra validate`, of [astra-tools](https://github.com/astra-project/astra-tools). An
analysis is **valid** when no analysis of its stack breaks a MUST of the specification's parse,
schema and validator rules. `astra validate` runs no recipe and reads no result.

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
    uses: astra-project/astra-action/.github/workflows/astra.yml@main
```

The job fails when the analysis is invalid. Each rule broken is an annotation on the line that
breaks it, and the run's summary holds the whole report.

## The badge

| The analysis is | The badge reads |
|---|---|
| valid | ![ASTRA passing](docs/badge-passing.svg) |
| invalid | ![ASTRA failing](docs/badge-failing.svg) |

It shows the status of the workflow's last run on the default branch, drawn by
[Shields.io](https://shields.io) with the ASTRA mark. Add it to the README of the analysis, with
its repository in place of `OWNER/REPO`:

```markdown
[![ASTRA](https://img.shields.io/github/actions/workflow/status/OWNER/REPO/astra.yml?label=ASTRA&labelColor=221F20&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAzMiAzMiI%2BPGcgZmlsbD0ibm9uZSIgc3Ryb2tlPSIjRjFFRkU5IiBzdHJva2UtbGluZWNhcD0icm91bmQiIHN0cm9rZS1saW5lam9pbj0icm91bmQiPjxwYXRoIGQ9Ik00IDI4LjNMMTMuNDUgMTEuNTNNMjMuMSAxOS42TDI4IDI4LjMiIHN0cm9rZS13aWR0aD0iMy42Ii8%2BPHBhdGggZD0iTTYuOTkgMjNMMjMuMSAxOS42IiBzdHJva2Utd2lkdGg9IjIuNyIvPjwvZz48ZyBmaWxsPSJub25lIiBzdHJva2U9IiNDMjkyNEEiIHN0cm9rZS1saW5lY2FwPSJyb3VuZCI%2BPHBhdGggZD0iTTIzLjEgMTkuNkwxOC41NSAxMS41MyIgc3Ryb2tlLXdpZHRoPSIzLjYiLz48L2c%2BPGcgZmlsbD0iI0MyOTI0QSI%2BPHBhdGggZD0iTTE2IDEuMVExNi41MiA2LjM1IDIwLjcgN1ExNi41MiA3LjY1IDE2IDEyLjlRMTUuNDggNy42NSAxMS4zIDdRMTUuNDggNi4zNSAxNiAxLjFaIi8%2BPC9nPjwvc3ZnPgo%3D)](https://github.com/OWNER/REPO/actions/workflows/astra.yml)
```

The summary of a run that finds the analysis valid gives this line with the repository filled
in.

Shields.io reads no private repository. There, use GitHub's own badge of the workflow, which
carries GitHub's mark:

```markdown
[![ASTRA](https://github.com/OWNER/REPO/actions/workflows/astra.yml/badge.svg)](https://github.com/OWNER/REPO/actions/workflows/astra.yml)
```

## The action

The workflow above checks out the repository, with its whole history and its submodules, and
runs the action of this repository. A workflow with steps of its own uses the action:

```yaml
steps:
  - uses: actions/checkout@v7
    with:
      fetch-depth: 0
      submodules: recursive
  - uses: astra-project/astra-action@main
```

| Input | Meaning | Default |
|---|---|---|
| `path` | The folder of the analysis, which is the top of its repository | `.` |
| `version` | The astra-tools to validate with: a version (`0.3.0`) or a version specifier (`>=0.3,<0.4`) | The newest release of the line that reads ASTRA 0.1 |

| Output | Meaning |
|---|---|
| `valid` | `true` when the analysis is valid, `false` when it breaks a MUST |

## License

BSD 3-Clause, see [LICENSE](LICENSE).
