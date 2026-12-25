# arizona_markdown

Markdown pages for the [Arizona](https://github.com/arizona-framework/arizona) real-time web
framework: the front matter of a `.md` file becomes the page's bindings, and its body becomes HTML.

It parses with [markdownz](https://github.com/zotonic/markdownz), in plain Erlang with no NIF.

## Requirements

- Erlang/OTP 28 or newer
- [Arizona](https://github.com/arizona-framework/arizona), its `main` branch for static collections

## Installation

Depend on both Arizona and this package:

```erlang
{deps, [
    {arizona, {git, "https://github.com/arizona-framework/arizona.git", {branch, "main"}}},
    {arizona_markdown, {git, "https://github.com/arizona-framework/arizona_markdown.git", {branch, "main"}}}
]}.
```

and list both in your application's `applications`:

```erlang
{applications, [kernel, stdlib, arizona, arizona_markdown]}.
```

## A page

```markdown
---
title: Getting started
order: 1
---

## Install

Add `arizona` to your deps.
```

```erlang
1> arizona_markdown:load(~"priv/pages/docs/getting-started.md").
#{title => ~"Getting started", order => 1,
  content => #{s => [~"<h2 id=\"install\">Install</h2>\n<p>Add <code>arizona</code> to your deps.</p>"], d => []}}
```

`content` is the body as an Arizona template, so a slot renders it as markup with no `?raw`.
`arizona_markdown:props/1` reads only the front matter, and `arizona_markdown:html/1` only the
body.

## A static site

`load/1` is a loader for an `arizona_static` collection, which renders one page per file:

```erlang
arizona_static:generate(~"dist", [
    {docs_page, #{
        dir => {priv_dir, my_app, ~"pages"},
        match => ~"docs/**/*.md",
        load => {arizona_markdown, load}
    }, #{layouts => [{docs_layout, render}]}}
]).
```

The page mounts with the bindings `load/1` returned, plus its own `path` and the `pages` of the
whole collection. Its layout gets what `mount/1` keeps, so a `<title>` reads `?get(title)`:

```erlang
mount(#{title := Title, content := Content, pages := Pages}) ->
    {#{id => ~"docs", title => Title, content => Content, pages => Pages}, #{}}.

render(Bindings) ->
    ?html({main, [{id, ?get(id)}], [
        {h1, [], [?get(title)]},
        {article, [], [?get(content)]}
    ]}).
```

`?inner_content` is where a layout puts the page; `content` is where a page puts the file. Do not
use `?inner_content` in the page itself: Arizona compiles a template holding it as a layout, which
renders once and never updates.

Links in the text are plain links. To have the ones to other pages of the site navigate as the
rest of it does, name the attributes to add:

```erlang
load => fun(File) ->
    arizona_markdown:load(File, #{link_attrs => [az_navigate, az_transition]})
end
```

Links to a `#fragment` or to another site are left as they are. `arizona_markdown:html/2` and
`?markdown(File, Opts)` take the same option.

## One file in a template

Include the header beside Arizona's, and `?markdown(File)` is the file's HTML:

```erlang
-include_lib("arizona/include/arizona_stateful.hrl").
-include_lib("arizona_markdown/include/arizona_markdown.hrl").

render(Bindings) ->
    ?html({article, [{id, ?get(id)}], [?markdown(?get(file))]}).
```

A path known only at run time, as here, is read and converted each time the slot renders.

### Converted at compile time

A literal path is converted as the module compiles, so rendering reads and parses nothing, and
the file need not ship with the release:

```erlang
{article, [], [?markdown(~"priv/pages/about.md")]}
```

So are `?markdown(File, Opts)`, and `arizona_markdown:html/1,2`, `props/1` and `load/1,2`, called
with a literal path, and literal options, in a module including the header. With options known only
at run time the whole call waits for run time, where a relative path starts at the working
directory. The path is looked up as `-include` looks up a file: beside the source,
then in the include path, which under rebar3 has the application's directory with its `priv`. A
missing file, front matter that cannot be read or a wrong option is a compile error at the call.

**rebar3 does not know the module depends on the file**: after an edit it keeps the old HTML
until something else recompiles the module. Two settings cover it.

For builds, a `rebar.config.script` that changes a compile option along with the pages, which
recompiles the application's modules:

```erlang
Pages = [file:read_file(File) || File <- filelib:wildcard("priv/pages/**/*.md")],
{erl_opts, Opts} = lists:keyfind(erl_opts, 1, CONFIG),
lists:keystore(erl_opts, 1, CONFIG, {erl_opts, [{d, 'PAGES', erlang:phash2(Pages)} | Opts]}).
```

For development, a profile that keeps reading the file at run time, so an edit shows on the next
render:

```erlang
{profiles, [{dev, [{erl_opts, [{arizona_markdown, #{embed => false}}]}]}]}.
```

To have open pages refresh on an edit too, add a rule for the files to Arizona's dev reloader (it
needs a watcher, such as `arizona_watcher_fs`, in the same profile). `reload_erl/1` compiles
nothing for a `.md` file and remounts every open page, which reads the file again:

```erlang
{reloader, #{
    enabled => true,
    watcher => arizona_watcher_fs,
    rules => [
        #{
            directory => "priv/pages",
            patterns => [".*\\.md$"],
            callback => fun arizona_reloader:reload_erl/1
        }
    ]
}}
```

A static site's collection needs neither: it reads its files on every build.

## Front matter

Flat `key: value` lines between two `---` lines, the first one opening the file. It is a subset
of YAML: anything YAML reads differently is an error naming the file and line, never silently
taken as text.

| Written | Binding |
| --- | --- |
| `title: Getting started` | `~"Getting started"` |
| `order: 1` | `1` |
| `draft: true` | `true` |
| `version: "1.2"` | `~"1.2"` |
| `title: "Forms: the basics"` | `~"Forms: the basics"` |

Quote whatever some YAML version reads as other than text: `"yes"`, `"True"`, `"1.2"`,
`"2026-01-31"`. A key is lowercase letters, digits and underscores. In a collection, `path` and
`pages` are the collection's own and replace a prop of that name. Lists, nested values and
multi-line text are not supported. Keys become atoms, so load only files you ship, never ones a
user uploads.

## Markdown

CommonMark, with:

- GitHub's tables, strikethrough, task lists and bare links
- `::: note` and `::: aside` blocks
- a `language-<name>` class on the `code` of a fenced block, for a highlighter
- an `id` on every heading, made from its text in GitHub's style

HTML written in the markdown is shown as text, not rendered.

## Modules

| Module | Purpose |
| ------ | ------- |
| `arizona_markdown` | Reads a markdown file: its bindings, its HTML, or both |
| `arizona_markdown_front_matter` | Decodes the `key: value` lines of the front matter |
| `arizona_markdown_transform` | Converts files named by a literal path at compile time |

## Development

```bash
make precommit  # fmt, compile, tests
make ci         # everything CI runs
make publish    # publish to Hex, docs included (maintainers)
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Apache-2.0. See [LICENSE.md](LICENSE.md).
