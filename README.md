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

It is the status badge of the workflow, for its last run on the default branch. Add it to the
README of the analysis, with its repository in place of `OWNER/REPO`:

```markdown
[![ASTRA](https://github.com/OWNER/REPO/actions/workflows/astra.yml/badge.svg)](https://github.com/OWNER/REPO/actions/workflows/astra.yml)
```

The summary of a run that finds the analysis valid gives this line with the repository filled
in.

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
