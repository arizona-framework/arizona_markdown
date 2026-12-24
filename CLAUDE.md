# arizona_markdown

Markdown pages with front matter for the
[Arizona](https://github.com/arizona-framework/arizona) framework, on the
[markdownz](https://github.com/zotonic/markdownz) parser: `arizona_markdown` reads a file into
bindings and HTML, `arizona_markdown_front_matter` decodes its `key: value` lines, and
`arizona_markdown_transform` converts files named by a literal path at compile time.

`arizona` is only a **test-profile** dependency: no module here calls it. The `?markdown` macro
expands to `arizona_template:raw/1` in the consumer's own template, and `load/1` is a loader for
an `arizona_static` collection.

Front matter is a subset of YAML. What YAML would read differently from this package is an error,
never silently taken as text; keep it so when adding to the subset.

Requires Erlang/OTP 28+.

## Build & test

```bash
rebar3 compile
make precommit          # fmt + compile + tests
make ci                 # full CI
```
