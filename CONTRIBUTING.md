# Contributing to arizona_markdown

1. [Setup](#setup)
1. [Workflow](#workflow)
1. [License](#license)
1. [Reporting a bug](#reporting-a-bug)
1. [Requesting or implementing a feature](#requesting-or-implementing-a-feature)
1. [Submitting your changes](#submitting-your-changes)
   1. [Code Style](#code-style)
   1. [Committing your changes](#committing-your-changes)
   1. [Pull requests and branching](#pull-requests-and-branching)
   1. [Credits](#credits)

## Setup

See `.tool-versions` for the Erlang/OTP and rebar3 versions.

```bash
git clone https://github.com/arizona-framework/arizona_markdown.git
cd arizona_markdown
make compile
```

## Workflow

Two commands cover day-to-day development:

- **`make precommit`** -- run before every commit. Formats, compiles and runs the tests.
- **`make ci`** -- run before pushing. Everything CI runs: the static checks (format, lint, hank,
  xref, Dialyzer), the tests with their coverage gate, and the docs.

For everything else (single-suite runs, coverage reports, individual
check stages, doc generation, etc.) see the targets in the project's
`Makefile`.

## License

arizona_markdown is licensed under the [Apache License Version 2.0](LICENSE.md), for all code.

## Reporting a bug

arizona_markdown is not perfect software and will be buggy.

Bugs can be reported via
[GitHub issues: bug
 report](https://github.com/arizona-framework/arizona_markdown/issues/new?template=bug_report.md).

Some contributors and maintainers may be unpaid developers working on it, in their own time,
with limited resources. We ask for respect and understanding, and will provide the same back.

If your contribution is an actual bug fix, we ask you to include tests that, not only show the issue
is solved, but help prevent future regressions related to it.

## Requesting or implementing a feature

Before requesting or implementing a new feature, do the following:

- search, in existing
[issues](https://github.com/arizona-framework/arizona_markdown/issues) (open or closed),
whether the feature might already be in the works, or has already been rejected,
- make sure you're using the latest software release (or even the latest code, if you're going for
_bleeding edge_).

If this is done, open up a
[GitHub issues: feature
 request](https://github.com/arizona-framework/arizona_markdown/issues/new?template=feature_request.md).

We may discuss details with you regarding the implementation, and its inclusion within the project.

We try to have as many of its features tested as possible. Everything that a user can do,
and is repeatable in any way, should be tested, to guarantee backwards compatible.

## Submitting your changes

### Code Style

- do not introduce trailing whitespace
- indentation is 4 spaces, not tabs
- try not to introduce lines longer than 100 characters
- write small functions whenever possible, and use descriptive names for functions and variables
- comment tricky or non-obvious decisions made to explain their rationale

### Committing your changes

Merging to the `main` branch will usually be preceded by a squash.

While it's Ok (and expected) your commit messages relate to why a given change was made, be aware
that the final commit (the merge one) will be the issue title, so it's important it is as specific
as possible. This will also help eventual automated changelog generation.

### Pull requests and branching

All fixes end up requiring a +1 from one or more of the project's maintainers.

During the review process, you may be asked to correct or edit a few things before a final rebase
to merge things. Do send edits as individual commits to allow for gradual and partial reviews to be
done by reviewers.

### Credits

arizona_markdown has been improved by
[many contributors](https://github.com/arizona-framework/arizona_markdown/graphs/contributors)!
