-module(arizona_markdown).
-moduledoc """
Markdown files as Arizona pages: the front matter becomes bindings and the body
becomes HTML.

```markdown
---
title: Getting started
order: 1
---

## Install
```

```erlang
1> arizona_markdown:load(~"priv/pages/docs/getting-started.md").
#{title => ~"Getting started", order => 1,
  html => ~"<h2 id=\"install\">Install</h2>"}
```

`load/1` is a loader for an `arizona_static` collection, and
`arizona_markdown.hrl` defines `?markdown(File)`, the HTML of one file in a
template. In a module including it, a file named by a literal path is converted as
the module compiles (`arizona_markdown_transform`).

## Markdown

CommonMark with GitHub's tables, strikethrough, task lists and bare links, plus
`::: note` and `::: aside` blocks. A fenced block's language is the class
`language-<name>` on its `code`. Every heading gets an `id` made from its text in
GitHub's style, `-1`, `-2` and so on added to a repeated one; a heading with no
letter or digit gets none.

HTML written in the markdown is shown as text, not rendered.

## Trust

The front matter's keys become atoms, so load only files you ship, never ones a
user uploads.
""".

%% --------------------------------------------------------------------
%% API function exports
%% --------------------------------------------------------------------

-export([load/1]).
-export([props/1]).
-export([html/1]).

%% --------------------------------------------------------------------
%% Error formatting exports
%% --------------------------------------------------------------------

-export([format_error/2]).

%% --------------------------------------------------------------------
%% Ignore xref warnings
%% --------------------------------------------------------------------

-ignore_xref([load/1, props/1, html/1, format_error/2]).

%% --------------------------------------------------------------------
%% API Functions
%% --------------------------------------------------------------------

-doc """
Reads `File` into the bindings of its page: the front matter's props, and the
body's HTML under `html`. Raises when the file cannot be read, or its front matter
cannot be decoded or has an `html` key of its own.
""".
-spec load(File) -> #{html := binary(), atom() => binary() | integer() | boolean()} when
    File :: file:filename_all().
load(File) ->
    {Front, Body} = read(File),
    case decode(File, Front) of
        #{html := _} -> error_at(File, {front_matter, reserved_html});
        Props -> Props#{html => to_html(File, Body)}
    end.

-doc """
Reads the front matter of `File`, `#{}` when it has none.
""".
-spec props(File) -> arizona_markdown_front_matter:props() when
    File :: file:filename_all().
props(File) ->
    {Front, _Body} = read(File),
    decode(File, Front).

-doc """
Reads the body of `File` as HTML, its front matter left out. The front matter must
still decode: a file that opens with a `---` rule is not mistaken for one.
""".
-spec html(File) -> binary() when
    File :: file:filename_all().
html(File) ->
    {Front, Body} = read(File),
    _Props = decode(File, Front),
    to_html(File, Body).

%% --------------------------------------------------------------------
%% Error formatting
%% --------------------------------------------------------------------

-doc false.
-spec format_error(term(), erlang:stacktrace()) -> #{general := unicode:chardata()}.
format_error({arizona_markdown, File, Reason}, _Stacktrace) ->
    #{general => io_lib:format("~ts: ~ts", [File, describe(Reason)])}.

describe({read, Posix}) ->
    file:format_error(Posix);
describe(not_utf8) ->
    "the file is not UTF-8";
describe({front_matter, reserved_html}) ->
    "the front matter has an `html` key, which holds the page's HTML; rename it";
describe({front_matter, missing_closing_delimiter}) ->
    "the front matter opened by `---` on line 1 has no closing `---` line";
describe({markdown, max_nesting}) ->
    "the markdown nests lists and quotes too deeply";
describe({markdown, timeout}) ->
    "the markdown took too long to convert; look for a run of nested `[` brackets";
describe({markdown, Reason}) ->
    io_lib:format("the markdown could not be converted: ~tp", [Reason]);
describe({front_matter, Line, Reason}) ->
    io_lib:format("line ~b: ~ts", [Line, describe_line(Reason)]).

describe_line(not_key_value) ->
    "expected `key: value`";
describe_line(control_character) ->
    "a tab, another control character or an unusual line break, which not every YAML parser "
    "allows";
describe_line({invalid_key, Name}) ->
    io_lib:format(
        "`~ts` is no key: use lowercase letters, digits and underscores, starting with a letter, "
        "and no word YAML reads as a value (`on`, `yes`, `null`)",
        [Name]
    );
describe_line({duplicate_key, Key}) ->
    io_lib:format("`~ts` is given twice", [Key]);
describe_line({missing_value, Key}) ->
    io_lib:format("`~ts` has no value; leave the key out, or write \"\" for empty text", [Key]);
describe_line({unsupported_value, Key, Text}) ->
    io_lib:format(
        "the value of `~ts` is not text to every YAML parser: ~ts. Quote it to have it as text "
        "(a quoted value holds no quote of its own kind and no backslash)",
        [Key, Text]
    ).

%% --------------------------------------------------------------------
%% Internal functions
%% --------------------------------------------------------------------

read(File) ->
    case file:read_file(File) of
        {ok, Bin} -> split(File, Bin);
        {error, Posix} -> error_at(File, {read, Posix})
    end.

split(File, Bin) ->
    case unicode:characters_to_binary(Bin) of
        Bin -> split_front(File, strip_bom(Bin));
        _Invalid -> error_at(File, not_utf8)
    end.

strip_bom(<<16#FEFF/utf8, Text/binary>>) -> Text;
strip_bom(Text) -> Text.

split_front(File, Text) ->
    case next_line(Text) of
        {~"---", Rest} -> take_front(File, Rest, []);
        _NoFrontMatter -> {<<>>, Text}
    end.

take_front(File, Text, Lines) ->
    case next_line(Text) of
        {~"---", Body} -> {iolist_to_binary(lists:join($\n, lists:reverse(Lines))), Body};
        {_LastLine, none} -> error_at(File, {front_matter, missing_closing_delimiter});
        {Line, Rest} -> take_front(File, Rest, [Line | Lines])
    end.

%% A line without its trailing blanks, which an editor may leave after a `---`, and what
%% follows it. A `---` that ends the file closes the front matter of an empty body.
next_line(Text) ->
    case binary:split(Text, ~"\n") of
        [Line, Rest] ->
            {string:trim(Line, trailing, " \t\r"), Rest};
        [Line] ->
            case string:trim(Line, trailing, " \t\r") of
                ~"---" -> {~"---", <<>>};
                Last -> {Last, none}
            end
    end.

decode(File, Front) ->
    case arizona_markdown_front_matter:decode(Front) of
        {ok, Props} ->
            Props;
        %% The opening `---` is the file's line 1.
        {error, {Line, Reason}} ->
            error_at(File, {front_matter, Line + 1, Reason})
    end.

-spec error_at(file:filename_all(), term()) -> no_return().
error_at(File, Reason) ->
    erlang:error({arizona_markdown, File, Reason}, none, [{error_info, #{module => ?MODULE}}]).

to_html(File, Body) ->
    case markdownz:to_binary_bounded(Body, config()) of
        {ok, Html} -> Html;
        {error, Reason, _Details} -> error_at(File, {markdown, Reason})
    end.

%% Subscript and superscript are off: their `~x~` and `^x^` are no GitHub markdown,
%% and would rewrite prose about Erlang's sigils.
config() ->
    Config = markdownz:new(#{
        html => false,
        subscript => false,
        superscript => false,
        code_style => commonmark,
        table_class => undefined,
        table_role => undefined,
        max_input_bytes => infinity,
        max_parse_heap_words => infinity,
        %% Nested `[` brackets take the parser exponential time.
        parse_timeout => 30_000
    }),
    markdownz:add_rule(
        Config, core, 'after', task_lists, {heading_ids, fun heading_ids/2}
    ).

heading_ids(Tree, State) ->
    {Marked, _Seen} = mark_nodes(Tree, #{}),
    {Marked, State}.

mark_nodes(Nodes, Seen) ->
    lists:mapfoldl(fun mark_node/2, Seen, Nodes).

mark_node({<<"h", Level>> = Tag, Attrs, Children} = Heading, Seen0) when
    Level >= $1, Level =< $6
->
    case slug(text(Children)) of
        <<>> ->
            {Heading, Seen0};
        Slug ->
            {Id, Seen} = unique(Slug, Seen0),
            {{Tag, [{~"id", Id} | Attrs], Children}, Seen}
    end;
mark_node({Tag, Attrs, Children}, Seen0) ->
    {Marked, Seen} = mark_nodes(Children, Seen0),
    {{Tag, Attrs, Marked}, Seen};
mark_node(Node, Seen) ->
    {Node, Seen}.

text(Nodes) ->
    <<<<(node_text(Node))/binary>> || Node <- Nodes>>.

node_text(Text) when is_binary(Text) -> Text;
node_text({_Tag, _Attrs, Children}) -> text(Children);
node_text(_Node) -> <<>>.

%% The characters GitHub keeps: letters, marks, digits, connectors, `-` and the space,
%% which becomes a `-` even where a dropped character leaves one at an end.
slug(Text) ->
    Kept = re:replace(
        string:lowercase(Text), ~"[^\\p{L}\\p{M}\\p{Nd}\\p{Nl}\\p{Pc} -]", <<>>, [
            global, unicode, {return, binary}
        ]
    ),
    case re:run(Kept, ~"[^ -]", [{capture, none}]) of
        match -> binary:replace(Kept, ~" ", ~"-", [global]);
        nomatch -> <<>>
    end.

%% A suffixed id may itself be taken (`# A`, `# A-1`, `# A`), so count on past it.
unique(Slug, Seen) when is_map_key(Slug, Seen) ->
    unique(Slug, map_get(Slug, Seen), Seen);
unique(Slug, Seen) ->
    {Slug, Seen#{Slug => 1}}.

unique(Slug, N, Seen) ->
    Id = <<Slug/binary, $-, (integer_to_binary(N))/binary>>,
    case Seen of
        #{Id := _} -> unique(Slug, N + 1, Seen);
        #{} -> {Id, Seen#{Slug := N + 1, Id => 1}}
    end.
