# Contributing to arizona_markdown

How to report a bug, request a feature and submit your changes is in the
[contributing guide of arizona-framework](https://github.com/arizona-framework/.github/blob/main/CONTRIBUTING.md).
This page has what is special here.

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
