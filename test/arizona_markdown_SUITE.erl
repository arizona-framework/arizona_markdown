-module(arizona_markdown_SUITE).
-include_lib("stdlib/include/assert.hrl").
%% Passes an improper list, and other options no spec allows, on purpose.
-dialyzer({no_improper_lists, bad_options_raise/1}).

-export([all/0]).
-export([groups/0]).

-export([load_returns_props_and_html/1]).
-export([file_without_front_matter/1]).
-export([props_and_html_read_their_part/1]).
-export([values_keep_their_type/1]).
-export([crlf_and_bom_files/1]).
-export([skips_comments_and_blank_lines/1]).
-export([refuses_what_yaml_reads_differently/1]).
-export([front_matter_errors_name_the_line/1]).
-export([unreadable_files_raise/1]).
-export([errors_are_explained/1]).
-export([github_markdown/1]).
-export([erlang_text_is_left_alone/1]).
-export([html_in_markdown_is_text/1]).
-export([headings_get_github_ids/1]).
-export([macro_splices_the_file/1]).
-export([loads_a_static_collection/1]).
-export([delimiters_may_end_in_blanks/1]).
-export([a_leading_rule_is_no_front_matter/1]).
-export([markdown_errors_name_the_file/1]).
-export([content_updates_in_a_live_page/1]).
-export([link_attrs_mark_links_to_other_pages/1]).
-export([bad_options_raise/1]).
-export([a_links_own_attributes_stay/1]).
-export([any_attribute_name_is_written/1]).
-export([link_attrs_reach_a_static_site/1]).

all() ->
    [{group, markdown}].

groups() ->
    [
        {markdown, [parallel], [
            load_returns_props_and_html,
            file_without_front_matter,
            props_and_html_read_their_part,
            values_keep_their_type,
            crlf_and_bom_files,
            skips_comments_and_blank_lines,
            refuses_what_yaml_reads_differently,
            front_matter_errors_name_the_line,
            unreadable_files_raise,
            errors_are_explained,
            github_markdown,
            erlang_text_is_left_alone,
            html_in_markdown_is_text,
            headings_get_github_ids,
            macro_splices_the_file,
            loads_a_static_collection,
            delimiters_may_end_in_blanks,
            a_leading_rule_is_no_front_matter,
            markdown_errors_name_the_file,
            content_updates_in_a_live_page,
            link_attrs_mark_links_to_other_pages,
            bad_options_raise,
            a_links_own_attributes_stay,
            any_attribute_name_is_written,
            link_attrs_reach_a_static_site
        ]}
    ].

load_returns_props_and_html(Config) when is_list(Config) ->
    File = write(Config, ~"load.md", ~"---\ntitle: Getting started\norder: 1\n---\n\nHi *you*.\n"),
    ?assertEqual(
        #{title => ~"Getting started", order => 1, content => content(~"<p>Hi <em>you</em>.</p>")},
        arizona_markdown:load(File)
    ),
    ?assertEqual(
        arizona_markdown:load(File), arizona_markdown:load(unicode:characters_to_list(File))
    ).

file_without_front_matter(Config) when is_list(Config) ->
    File = write(Config, ~"plain.md", ~"Hi.\n\n---\n\na: b\n"),
    ?assertEqual(#{}, arizona_markdown:props(File)),
    ?assertEqual(
        #{content => content(~"<p>Hi.</p>\n<hr>\n<p>a: b</p>")}, arizona_markdown:load(File)
    ).

props_and_html_read_their_part(Config) when is_list(Config) ->
    File = write(Config, ~"parts.md", ~"---\ntitle: T\n---\nBody\n"),
    ?assertEqual(#{title => ~"T"}, arizona_markdown:props(File)),
    ?assertEqual(~"<p>Body</p>", arizona_markdown:html(File)).

values_keep_their_type(Config) when is_list(Config) ->
    ?assertEqual(
        #{
            int => 10,
            negative => -3,
            zero => 0,
            draft => true,
            listed => false,
            quoted_int => ~"10",
            quoted_true => ~"true",
            single => ~"a: b # c",
            double => ~"it's",
            empty => ~"",
            version => ~"1.2",
            octal => ~"007",
            release => ~"1.2.3",
            ordinal => ~"2nd",
            word => ~"none",
            quoted_yes => ~"yes",
            url => ~"https://x.y/a#b",
            accents => ~"São Tomé",
            dashed => ~"-x"
        },
        props(
            Config,
            "types.md",
            ~"""
        int: 10
        negative: -3
        zero: 0
        draft: true
        listed: false
        quoted_int: "10"
        quoted_true: 'true'
        single: 'a: b # c'
        double: "it's"
        empty: ""
        version: "1.2"
        octal: "007"
        release: 1.2.3
        ordinal: 2nd
        word: none
        quoted_yes: 'yes'
        url: https://x.y/a#b
        accents: São Tomé
        dashed: -x
        """
        )
    ).

%% Files saved on Windows.
crlf_and_bom_files(Config) when is_list(Config) ->
    File = write(Config, ~"crlf.md", <<16#EF, 16#BB, 16#BF, "---\r\ntitle: T\r\n---\r\nBody\r\n">>),
    ?assertEqual(#{title => ~"T", content => content(~"<p>Body</p>")}, arizona_markdown:load(File)).

skips_comments_and_blank_lines(Config) when is_list(Config) ->
    ?assertEqual(
        #{a => 1, b => 2}, props(Config, ~"skip.md", ~"# note\n\na: 1  \n\t\n  # a\tb\nb:   2")
    ).

%% Each of these is another value, or an error, to a YAML parser.
refuses_what_yaml_reads_differently(Config) when is_list(Config) ->
    [
        ?assertError(
            {arizona_markdown, _, {front_matter, 2, {unsupported_value, a, Value}}},
            props(Config, ~"yaml.md", <<"a: ", Value/binary>>),
            Value
        )
     || Value <- [
            ~"[x, y]",
            ~"{x: y}",
            ~"|",
            ~">",
            ~"&x",
            ~"*x",
            ~"!x",
            ~"%x",
            ~"@x",
            ~"`x`",
            ~"- x",
            ~"? x",
            ~"~",
            ~"null",
            ~"text # comment",
            ~"text: more",
            ~"text:",
            ~"\"open",
            ~"\"",
            ~"'it''s'",
            ~"\"a\\n\"",
            ~"\"a\" b",
            ~"True",
            ~"FALSE",
            ~"yes",
            ~"No",
            ~"on",
            ~"OFF",
            ~"NULL",
            ~"+5",
            ~"-0",
            ~"007",
            ~"08",
            ~"0x1F",
            ~"0o17",
            ~"0b101",
            ~"1_000",
            ~"1.5",
            ~".5",
            ~"1.",
            ~"1e3",
            ~"-1.5E-3",
            ~".inf",
            ~"-.INF",
            ~".NaN",
            ~"12:30",
            ~"2024-01-01",
            ~"2024-01-01T10:00:00Z",
            ~"=",
            ~"<<",
            ~"y",
            ~"N",
            ~".",
            ~"._1",
            ~"1:20.5",
            ~"-1:30:00",
            ~"2024-01-01 10:00:00"
        ]
    ].

front_matter_errors_name_the_line(Config) when is_list(Config) ->
    [
        ?assertError(
            {arizona_markdown, _, {front_matter, Line, Reason}},
            props(Config, ~"lines.md", Front),
            Front
        )
     || {Front, Line, Reason} <:- [
            {~"just text", 2, not_key_value},
            {~"a: 1\nb:2", 3, not_key_value},
            {~"a: 1\n\n  nested: 2", 4, {invalid_key, ~"  nested"}},
            {~"Title: T", 2, {invalid_key, ~"Title"}},
            {~"a: 1\na: 2", 3, {duplicate_key, a}},
            {~"a:", 2, {missing_value, a}},
            {~"a:   ", 2, {missing_value, a}},
            {~"on: x", 2, {invalid_key, ~"on"}},
            {~"null: x", 2, {invalid_key, ~"null"}},
            {~"a: x\x{7}y", 2, control_character},
            {~"a:\tx", 2, control_character},
            {~"a: x\t", 2, control_character},
            {~"a: x\x{FEFF}y", 2, control_character},
            {~"y: 1", 2, {invalid_key, ~"y"}},
            {~"a: \"x\ry\"", 2, control_character},
            {~"a: x\x{2028}y", 2, control_character},
            {<<(binary:copy(~"k", 256))/binary, ": x">>, 2, {invalid_key, binary:copy(~"k", 256)}}
        ]
    ],
    Reserved = write(Config, ~"reserved.md", ~"---\ncontent: x\n---\n"),
    ?assertError(
        {arizona_markdown, Reserved, {front_matter, reserved_content}},
        arizona_markdown:load(Reserved)
    ),
    Open = write(Config, ~"open.md", ~"---\ntitle: T\n"),
    ?assertError(
        {arizona_markdown, Open, {front_matter, missing_closing_delimiter}},
        arizona_markdown:load(Open)
    ).

unreadable_files_raise(Config) when is_list(Config) ->
    Missing = path(Config, ~"missing.md"),
    ?assertError({arizona_markdown, Missing, {read, enoent}}, arizona_markdown:load(Missing)),
    Latin1 = write(Config, ~"latin1.md", <<"caf", 233>>),
    ?assertError({arizona_markdown, Latin1, not_utf8}, arizona_markdown:html(Latin1)).

%% The shell and a crash report print the explanation, file and line included.
errors_are_explained(Config) when is_list(Config) ->
    File = write(Config, ~"explained.md", ~"---\ntitle: a: b\n---\n"),
    try arizona_markdown:load(File) of
        Loaded -> ct:fail({loaded, Loaded})
    catch
        error:Reason:Stacktrace ->
            Text = unicode:characters_to_binary(
                erl_error:format_exception(error, Reason, Stacktrace)
            ),
            ?assertMatch({_, _}, binary:match(Text, ~"explained.md: line 2: the value of `title`"))
    end,
    [
        ?assertMatch(
            #{general := [_ | _]}, arizona_markdown:format_error({arizona_markdown, "f.md", R}, [])
        )
     || R <- [
            {read, enoent},
            not_utf8,
            {front_matter, reserved_content},
            {front_matter, missing_closing_delimiter},
            {front_matter, 2, control_character},
            {markdown, max_nesting},
            {markdown, timeout},
            {markdown, parser_crash},
            {front_matter, 2, not_key_value},
            {front_matter, 2, {invalid_key, ~"A"}},
            {front_matter, 2, {duplicate_key, a}},
            {front_matter, 2, {missing_value, a}}
        ]
    ].

github_markdown(Config) when is_list(Config) ->
    ?assertEqual(
        <<"<pre><code class=\"language-erlang\">",
            "f(&quot;a&quot;) -&gt; &lt;&lt;1&gt;&gt;.\n</code></pre>">>,
        html(Config, ~"fence.md", ~"```erlang\nf(\"a\") -> <<1>>.\n```\n")
    ),
    Table = html(Config, ~"table.md", ~"| a | b |\n|---|---|\n| 1 | `x` |\n"),
    ?assertMatch(<<"<table><thead>", _/binary>>, Table),
    ?assertMatch({_, _}, binary:match(Table, ~"<td><code>x</code></td>")),
    ?assertEqual(~"<p><del>no</del></p>", html(Config, ~"del.md", ~"~~no~~")).

%% `~x~` and `^x^` stay text: both are common in prose about Erlang.
erlang_text_is_left_alone(Config) when is_list(Config) ->
    ?assertEqual(
        ~"<p>Use ~b or ~s, x^2^ ...</p>", html(Config, ~"sigils.md", ~"Use ~b or ~s, x^2^ ...")
    ).

html_in_markdown_is_text(Config) when is_list(Config) ->
    Html = html(Config, ~"raw.md", ~"<script>x</script>\n\na <b>b</b> [l](javascript:x)\n"),
    ?assertEqual(nomatch, re:run(Html, ~"<script|<b>|href=\"javascript")).

headings_get_github_ids(Config) when is_list(Config) ->
    Html = html(
        Config,
        "ids.md",
        ~"""
    # The `mount/1` callback
    ## Setup
    ## Setup-1
    ## Setup
    ### What's *new*?
    #### Início rápido

    > ## Quoted

    ## 🚀 Launch
    ## Launch 🚀
    ## x² and ½
    ## Part Ⅳ
    ## a_b
    """
    ),
    %% No letter to name them by: `id=""` is no valid attribute.
    ?assertEqual(~"<h2>🎉</h2>\n<h2>? !</h2>", html(Config, ~"noid.md", ~"## 🎉\n## ? !")),
    {match, Ids} = re:run(Html, ~"<h[1-6] id=\"([^\"]*)\"", [
        global, {capture, all_but_first, binary}
    ]),
    ?assertEqual(
        [
            ~"the-mount1-callback",
            ~"setup",
            ~"setup-1",
            ~"setup-2",
            ~"whats-new",
            ~"início-rápido",
            ~"quoted",
            ~"-launch",
            ~"launch-",
            ~"x-and-",
            ~"part-ⅳ",
            ~"a_b"
        ],
        lists:append(Ids)
    ).

macro_splices_the_file(Config) when is_list(Config) ->
    File = write(Config, ~"macro.md", ~"---\ntitle: A & B\n---\n## Hi\n[b](/b)\n"),
    Html = iolist_to_binary(
        arizona_render:render_view_to_iolist(arizona_markdown_macro_page, #{
            bindings => #{file => File}, layouts => [{arizona_markdown_layout, render}]
        })
    ),
    ?assertMatch({_, _}, binary:match(Html, ~"<title>A &amp; B</title>")),
    ?assertMatch({_, _}, binary:match(Html, ~"<h2 id=\"hi\">Hi</h2>")),
    [_, Article, Aside] = binary:split(Html, [~"<article", ~"<aside"], [global]),
    ?assertMatch({_, _}, binary:match(Article, ~"<a href=\"/b\">b</a>")),
    ?assertMatch({_, _}, binary:match(Aside, ~"<a href=\"/b\" az-navigate>b</a>")).

%% The whole path: markdown files to a site, the front matter in the layout and in
%% every page's navigation.
loads_a_static_collection(Config) when is_list(Config) ->
    ok = file:make_dir(path(Config, ~"docs")),
    _ = write(Config, ~"docs/index.md", ~"---\ntitle: Docs\n---\n## Welcome\n"),
    _ = write(Config, ~"docs/forms.md", ~"---\ntitle: Forms\n---\n## Submit\n"),
    _ = write(Config, ~"docs/bad.md", ~"---\ntitle\n---\n"),
    {[Forms, Index], [{BadSpec, Failure}]} = arizona_static:generate(path(Config, ~"site"), [
        {arizona_markdown_page,
            #{
                dir => proplists:get_value(priv_dir, Config),
                match => ~"docs/*.md",
                load => {arizona_markdown, load}
            },
            #{layouts => [{arizona_markdown_layout, render}]}}
    ]),
    ?assertMatch({arizona_markdown_page, ~"docs/bad/index.html", _}, BadSpec),
    ?assertMatch({error, {arizona_markdown, _, {front_matter, 2, not_key_value}}, _}, Failure),
    {ok, FormsHtml} = file:read_file(Forms),
    {ok, IndexHtml} = file:read_file(Index),
    [
        ?assertMatch({_, _}, binary:match(Html, Part), Part)
     || {Html, Part} <:- [
            {FormsHtml, ~"<title>Forms</title>"},
            {FormsHtml, ~"<h2 id=\"submit\">Submit</h2>"},
            {FormsHtml, ~"href=\"/docs/\""},
            {IndexHtml, ~"<title>Docs</title>"},
            {IndexHtml, ~"<h2 id=\"welcome\">Welcome</h2>"},
            {IndexHtml, ~"href=\"/docs/forms/\""}
        ]
    ].

%% Blanks an editor left after a `---` do not turn the front matter into content.
delimiters_may_end_in_blanks(Config) when is_list(Config) ->
    File = write(Config, ~"blanks.md", ~"---  \ntitle: T\n---\t \r\nBody"),
    ?assertEqual(#{title => ~"T", content => content(~"<p>Body</p>")}, arizona_markdown:load(File)),
    Empty = write(Config, ~"empty.md", ~"---\ntitle: T\n--- "),
    ?assertEqual(#{title => ~"T", content => content(<<>>)}, arizona_markdown:load(Empty)).

%% The text between two rules would vanish from the page if `html/1` took it as front
%% matter without decoding it.
a_leading_rule_is_no_front_matter(Config) when is_list(Config) ->
    File = write(Config, ~"rule.md", ~"---\n\nHi there\n\n---\nBody\n"),
    [
        ?assertError(
            {arizona_markdown, File, {front_matter, 3, not_key_value}},
            arizona_markdown:Function(File)
        )
     || Function <- [html, props, load]
    ].

markdown_errors_name_the_file(Config) when is_list(Config) ->
    File = write(Config, ~"deep.md", [binary:copy(~"> ", 150), ~"x\n"]),
    ?assertError({arizona_markdown, File, {markdown, max_nesting}}, arizona_markdown:html(File)).

%% `content` is an ordinary binding: a live page ships a new file's markup, and keeps
%% updating the slots around it.
content_updates_in_a_live_page(Config) when is_list(Config) ->
    One = arizona_markdown:load(write(Config, ~"one.md", ~"## One\n")),
    Two = arizona_markdown:load(write(Config, ~"two.md", ~"## Two\n")),
    {ok, Pid} = arizona_live:start_link(arizona_markdown_live_page, One, undefined, []),
    {ok, ~"page", _Mounted} = arizona_live:mount(Pid),
    {ok, Seen, [], _} = arizona_live:handle_event(Pid, ~"page", ~"seen", #{}),
    ?assertMatch([[_Op, _Az, ~"1"]], Seen),
    %% Tagged as markup: the client writes a bare string as text.
    ?assertMatch(
        {ok, [[_, _, #{~"raw" := ~"<h2 id=\"two\">Two</h2>"}]], [], _},
        arizona_live:handle_event(Pid, ~"page", ~"show", Two)
    ),
    %% The same file again is no change.
    ?assertMatch(
        {ok, [], [], _}, arizona_live:handle_event(Pid, ~"page", ~"show", Two)
    ).

link_attrs_mark_links_to_other_pages(Config) when is_list(Config) ->
    Html = fun(Href, Opts) ->
        arizona_markdown:html(
            write(Config, ~"links.md", <<"- **[x](", Href/binary, " \"t\")**\n">>), Opts
        )
    end,
    Opts = #{link_attrs => [az_navigate, {az_transition, ~"a \"b\""}, ~"data-X_y"]},
    [
        ?assertMatch(
            {_, _},
            binary:match(
                Html(Href, Opts),
                ~" title=\"t\" az-navigate az-transition=\"a &quot;b&quot;\" data-X_y>x</a>"
            ),
            Href
        )
     || Href <- [~"/docs/", ~"forms/", ~"../a.html", ~"?q=a:b", ~"/a#b", ~"./x:y", ~"/a//b"]
    ],
    [
        ?assertEqual(Html(Href, #{}), Html(Href, Opts), Href)
     || Href <- [
            ~"#top", ~"https://x.y/", ~"HTTP://x.y", ~"//x.y/a", ~"mailto:a@b.c", ~"tel:1", ~"<>"
        ]
    ],
    %% A bare URL is a link to another site too.
    File = write(Config, ~"bare.md", ~"See https://x.y/a and [r].\n\n[r]: /ref\n"),
    ?assertEqual(
        <<"<p>See <a href=\"https://x.y/a\">https://x.y/a</a> and ",
            "<a href=\"/ref\" az-navigate>r</a>.</p>">>,
        arizona_markdown:html(File, #{link_attrs => [az_navigate]})
    ).

%% Raised with the file whether or not it holds a link to put them on.
bad_options_raise(Config) when is_list(Config) ->
    File = write(Config, ~"opts.md", ~"no link\n"),
    [
        begin
            [
                ?assertError(
                    {arizona_markdown, File, Reason}, arizona_markdown:Function(File, Opts), Opts
                )
             || Function <- [html, load]
            ],
            ?assertMatch(
                #{general := [_ | _]},
                arizona_markdown:format_error({arizona_markdown, File, Reason}, [])
            )
        end
     || {Opts, Reason} <:- [
            {[], {bad_options, []}},
            {#{link_attr => [x]}, {unknown_option, link_attr}},
            {#{link_attrs => [x], y => 1}, {unknown_option, y}},
            {#{link_attrs => az_navigate}, {bad_link_attrs, az_navigate}},
            {#{link_attrs => [x | y]}, {bad_link_attrs, [x | y]}},
            {#{link_attrs => [a_b, ~"A-b"]}, {repeated_link_attr, ~"a-b"}}
            | [
                {#{link_attrs => [Attr]}, {bad_link_attr, Attr}}
             || Attr <- [
                    1,
                    {x},
                    {x, 1},
                    {x, false},
                    {x, <<233>>},
                    {az_click, [1, 2]},
                    ~"",
                    ~"a>b",
                    ~"a b",
                    ~"a=b",
                    ~"a\n",
                    ~"a\"b",
                    ~"a'b",
                    ~"a<b",
                    ~"a/b",
                    <<"a", 0>>,
                    <<"a", 127>>,
                    <<"a", 16#85/utf8>>,
                    {x, <<0>>},
                    <<233>>,
                    {1, ~"x"}
                ]
            ]
        ]
    ].

%% Whatever HTML takes for a name, as it is written.
any_attribute_name_is_written(Config) when is_list(Config) ->
    File = write(Config, ~"names.md", ~"[a](/b)\n"),
    ?assertEqual(
        ~"<p><a href=\"/b\" a-b-c x:y.z @on 1 É é e=\"\">a</a></p>",
        arizona_markdown:html(File, #{
            link_attrs => [a_b_c, ~"x:y.z", ~"@on", ~"1", ~"É", ~"é", {e, ~""}]
        })
    ).

a_links_own_attributes_stay(Config) when is_list(Config) ->
    File = write(Config, ~"own.md", ~"[a](/b \"t\") [c](/d)\n"),
    ?assertEqual(
        ~"<p><a href=\"/b\" title=\"t\">a</a> <a href=\"/d\" title=\"n\">c</a></p>",
        arizona_markdown:html(File, #{link_attrs => [{title, ~"n"}, {~"HREF", ~"/z"}]})
    ).

%% The loader of a collection, with options.
link_attrs_reach_a_static_site(Config) when is_list(Config) ->
    Src = path(Config, ~"linked"),
    ok = file:make_dir(Src),
    _ = write(Config, ~"linked/a.md", ~"---\ntitle: A\n---\n[b](/b/)\n"),
    Load = fun(File) -> arizona_markdown:load(File, #{link_attrs => [az_navigate]}) end,
    {[Out], []} = arizona_static:generate(path(Config, ~"linked_site"), [
        {arizona_markdown_page, #{dir => Src, match => ~"*.md", load => Load}}
    ]),
    {ok, Html} = file:read_file(Out),
    ?assertMatch({_, _}, binary:match(Html, ~"<a href=\"/b/\" az-navigate>b</a>")).

%% --------------------------------------------------------------------
%% Helpers
%% --------------------------------------------------------------------

content(Html) ->
    #{s => [Html], d => []}.

props(Config, Name, Front) ->
    arizona_markdown:props(write(Config, Name, <<"---\n", Front/binary, "\n---\n">>)).

html(Config, Name, Markdown) ->
    arizona_markdown:html(write(Config, Name, Markdown)).

path(Config, Name) ->
    filename:join(proplists:get_value(priv_dir, Config), Name).

write(Config, Name, Content) ->
    File = path(Config, Name),
    ok = file:write_file(File, Content),
    File.
