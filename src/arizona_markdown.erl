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
  content => #{s => [~"<h2 id=\"install\">Install</h2>"], d => []}}
```

`load/1` is a loader for an `arizona_static` collection, and
`arizona_markdown.hrl` defines `?markdown(File)`, the HTML of one file in a
template, and `?markdown(File, Opts)` with the options below. In a module
including it, a file named by a literal path is converted as the module compiles
(`arizona_markdown_transform`).

## Markdown

CommonMark with GitHub's tables, strikethrough, task lists and bare links, plus
`::: note` and `::: aside` blocks. A fenced block's language is the class
`language-<name>` on its `code`. Every heading gets an `id` made from its text in
GitHub's style, `-1`, `-2` and so on added to a repeated one; a heading with
nothing to make one of (`## 🎉`) gets none.

HTML written in the markdown is shown as text, not rendered.

## Links

`load/2` and `html/2` take `link_attrs`, attributes for every link to another page of
the site, so that one navigates as the site's own links do:

```erlang
arizona_markdown:load(File, #{link_attrs => [az_navigate, az_transition]})
```

A link to a `#fragment` of its page, or to a URL with a scheme or a host, is left as
it is.

A value is text, never a command. An attribute the link has already (`href`, `title`)
keeps the link's value.

## Trust

The front matter's keys become atoms, so load only files you ship, never ones a
user uploads.
""".

%% --------------------------------------------------------------------
%% API function exports
%% --------------------------------------------------------------------

-export([load/1]).
-export([load/2]).
-export([props/1]).
-export([html/1]).
-export([html/2]).

%% --------------------------------------------------------------------
%% Error formatting exports
%% --------------------------------------------------------------------

-export([format_error/2]).

%% --------------------------------------------------------------------
%% Ignore xref warnings
%% --------------------------------------------------------------------

-ignore_xref([load/1, load/2, props/1, html/1, html/2, format_error/2]).

%% --------------------------------------------------------------------
%% Types exports
%% --------------------------------------------------------------------

-export_type([opts/0]).
-export_type([link_attr/0]).
-export_type([page/0]).
-export_type([content/0]).

%% --------------------------------------------------------------------
%% Types definitions
%% --------------------------------------------------------------------

%% `link_attrs` are added to every link to another page of the site.
-nominal opts() :: #{link_attrs => [link_attr()]}.

%% A bare attribute, or one with a value. An atom is written as in a template, `az_navigate`
%% being `az-navigate`, and a binary as it is.
-nominal link_attr() :: atom() | binary() | {atom() | binary(), true | binary()}.

%% The bindings of a file's page: its props, and its body.
-nominal page() :: #{content := content(), atom() => arizona_markdown_front_matter:value()}.

%% An Arizona template with one static part and nothing to evaluate.
-nominal content() :: #{s := [binary()], d := []}.

%% --------------------------------------------------------------------
%% API Functions
%% --------------------------------------------------------------------

-doc """
Reads `File` into the bindings of its page: the front matter's props, and the body
under `content`, as a template that a content slot renders as it is
(`{article, [], [?get(content)]}`). Raises when the file cannot be read, or its
front matter cannot be decoded or has a `content` key of its own.
""".
-spec load(File) -> page() when
    File :: file:filename_all().
load(File) ->
    load(File, #{}).

-doc """
`load/1` with options (see "Links" above).
""".
-spec load(File, Opts) -> page() when
    File :: file:filename_all(),
    Opts :: opts().
load(File, Opts) ->
    {Front, Body} = read(File),
    case decode(File, Front) of
        #{content := _} -> error_at(File, {front_matter, reserved_content});
        Props -> Props#{content => #{s => [to_html(File, Body, Opts)], d => []}}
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
    html(File, #{}).

-doc """
`html/1` with options (see "Links" above).
""".
-spec html(File, Opts) -> binary() when
    File :: file:filename_all(),
    Opts :: opts().
html(File, Opts) ->
    {Front, Body} = read(File),
    _Props = decode(File, Front),
    to_html(File, Body, Opts).

%% --------------------------------------------------------------------
%% Error formatting
%% --------------------------------------------------------------------

-doc false.
-spec format_error(term(), erlang:stacktrace()) -> #{general := unicode:chardata()}.
format_error({arizona_markdown, File, Reason}, _Stacktrace) ->
    #{general => io_lib:format("~ts: ~ts", [File, describe(Reason)])}.

describe({read, Posix}) ->
    file:format_error(Posix);
describe({bad_options, Opts}) ->
    io_lib:format("the options are a map, not ~tp", [Opts]);
describe({bad_link_attrs, Attrs}) ->
    io_lib:format("`link_attrs` is a list of attributes, not ~tp", [Attrs]);
describe({bad_link_attr, Attr}) ->
    io_lib:format(
        "~tp in `link_attrs` is no attribute: write a name (`az_navigate`) or a name and its text "
        "(`{az_transition, ~~\"slide\"}`)",
        [Attr]
    );
describe({repeated_link_attr, Name}) ->
    io_lib:format("`link_attrs` names `~ts` twice", [Name]);
describe({unknown_option, Key}) ->
    io_lib:format("`~tp` is no option; `link_attrs` is the only one", [Key]);
describe(not_utf8) ->
    "the file is not UTF-8";
describe({front_matter, reserved_content}) ->
    "the front matter has a `content` key, which holds the page's body; rename it";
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
    {First, Rest} = next_line(Text),
    case is_delimiter(First) of
        true -> take_front(File, Rest, []);
        false -> {<<>>, Text}
    end.

take_front(File, none, _Lines) ->
    error_at(File, {front_matter, missing_closing_delimiter});
take_front(File, Text, Lines) ->
    {Line, Rest} = next_line(Text),
    case {is_delimiter(Line), Rest} of
        {true, none} -> {join_lines(Lines), <<>>};
        {true, Body} -> {join_lines(Lines), Body};
        {false, _More} -> take_front(File, Rest, [Line | Lines])
    end.

join_lines(Reversed) ->
    iolist_to_binary(lists:join($\n, lists:reverse(Reversed))).

%% The text after the line, `none` when the line ends the file.
next_line(Text) ->
    case binary:split(Text, ~"\n") of
        [Line, Rest] -> {Line, Rest};
        [Line] -> {Line, none}
    end.

%% An editor may leave blanks after the `---`.
is_delimiter(Line) ->
    string:trim(Line, trailing, " \t\r") =:= ~"---".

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

to_html(File, Body, Opts) ->
    LinkAttrs = link_attrs(File, Opts),
    case markdownz:to_binary_bounded(Body, config(LinkAttrs)) of
        {ok, Html} -> Html;
        {error, parser_crash, Details} -> error_at(File, {markdown, {parser_crash, Details}});
        {error, Reason, _Details} -> error_at(File, {markdown, Reason})
    end.

%% Checked here, whether or not the file holds a link: what the parser is handed fails
%% inside it, as if the markdown were wrong.
link_attrs(_File, Opts) when Opts =:= #{} ->
    [];
%% `length/1` fails the guard on an improper list, as on what is no list.
link_attrs(File, #{link_attrs := Attrs} = Opts) when map_size(Opts) =:= 1, length(Attrs) >= 0 ->
    read_link_attrs(File, Attrs);
link_attrs(File, #{link_attrs := Attrs} = Opts) when map_size(Opts) =:= 1 ->
    error_at(File, {bad_link_attrs, Attrs});
link_attrs(File, Opts) when is_map(Opts) ->
    error_at(File, {unknown_option, hd(maps:keys(maps:remove(link_attrs, Opts)))});
link_attrs(File, Opts) ->
    error_at(File, {bad_options, Opts}).

read_link_attrs(File, Attrs) ->
    Read = [link_attr(File, Attr) || Attr <- Attrs],
    Names = [fold_case(Name) || {Name, _Value} <:- Read],
    case Names -- lists:usort(Names) of
        [] -> Read;
        [Name | _] -> error_at(File, {repeated_link_attr, Name})
    end.

%% HTML ignores the case of the ASCII letters of a name, and of no other.
fold_case(Name) ->
    <<<<(fold_byte(Byte))>> || <<Byte>> <= Name>>.

fold_byte(Byte) when Byte >= $A, Byte =< $Z -> Byte + 32;
fold_byte(Byte) -> Byte.

link_attr(File, Attr) ->
    {Name, Value} =
        case Attr of
            {_, _} -> Attr;
            _ -> {Attr, true}
        end,
    case {attr_name(Name), is_attr_value(Value)} of
        {{ok, Text}, true} -> {Text, Value};
        _ -> error_at(File, {bad_link_attr, Attr})
    end.

attr_name(Name) when is_atom(Name) ->
    attr_name(binary:replace(atom_to_binary(Name), ~"_", ~"-", [global]));
attr_name(Name) when is_binary(Name) ->
    %% What HTML allows in a name; `unicode` fails on what is no UTF-8.
    try
        re:run(Name, ~"^[^\\s\\x{0}-\\x{1F}\\x{7F}-\\x{9F}\"'<>/=]+\\z", [unicode, {capture, none}])
    of
        match -> {ok, Name};
        nomatch -> error
    catch
        error:badarg -> error
    end;
attr_name(_Name) ->
    error.

is_attr_value(true) ->
    true;
%% A browser reads a NUL as another character.
is_attr_value(Value) when is_binary(Value) ->
    unicode:characters_to_binary(Value) =:= Value andalso binary:match(Value, <<0>>) =:= nomatch;
is_attr_value(_Value) ->
    false.

%% Subscript and superscript are off: their `~x~` and `^x^` are no GitHub markdown,
%% and would rewrite prose about Erlang's sigils.
config(LinkAttrs) ->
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
    WithIds = markdownz:add_rule(
        Config, core, 'after', task_lists, {heading_ids, fun heading_ids/2}
    ),
    markdownz:add_rule(
        WithIds,
        core,
        'after',
        heading_ids,
        {link_attrs, fun(Tree, State) ->
            {[mark_links(Node, LinkAttrs) || Node <- Tree], State}
        end}
    ).

mark_links({~"a", Attrs, Children}, LinkAttrs) ->
    {_, Href} = lists:keyfind(~"href", 1, Attrs),
    case is_site_page(Href) of
        %% The link's own (`href`, `title`) stay: of two, a browser reads the first.
        true ->
            {
                ~"a",
                Attrs ++
                    [
                        A
                     || {Name, _} = A <:- LinkAttrs,
                        not lists:keymember(fold_case(Name), 1, Attrs)
                    ],
                Children
            };
        false ->
            {~"a", Attrs, Children}
    end;
mark_links({Tag, Attrs, Children}, LinkAttrs) ->
    {Tag, Attrs, [mark_links(Child, LinkAttrs) || Child <- Children]};
mark_links(Node, _LinkAttrs) ->
    Node.

%% Neither a fragment of the page itself nor a URL naming its scheme or its host.
is_site_page(Href) ->
    re:run(Href, ~"^(?:#|//|[a-z][a-z0-9+.-]*:|\\z)", [caseless, {capture, none}]) =:= nomatch.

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
