-module(arizona_markdown_transform_SUITE).
-include_lib("stdlib/include/assert.hrl").

-export([all/0]).
-export([groups/0]).

-export([literal_paths_are_converted_at_compile_time/1]).
-export([either_header_order_embeds/1]).
-export([non_literal_paths_read_at_run_time/1]).
-export([paths_are_looked_up_like_includes/1]).
-export([embed_false_reads_at_run_time/1]).
-export([bad_files_are_compile_errors/1]).
-export([native_file_names_are_found/1]).
-export([literal_paths_keep_their_bytes/1]).
-export([literal_options_are_converted_too/1]).
-export([bad_options_are_compile_errors/1]).

%% Called in a peer node.
-export([compile/4]).

all() ->
    [{group, transform}].

groups() ->
    [
        {transform, [parallel], [
            literal_paths_are_converted_at_compile_time,
            either_header_order_embeds,
            non_literal_paths_read_at_run_time,
            paths_are_looked_up_like_includes,
            embed_false_reads_at_run_time,
            bad_files_are_compile_errors,
            native_file_names_are_found,
            literal_paths_keep_their_bytes,
            literal_options_are_converted_too,
            bad_options_are_compile_errors
        ]}
    ].

%% The files are gone when the functions run. Non-ASCII text goes through both
%% transforms, under `warnings_as_errors`.
literal_paths_are_converted_at_compile_time(Config) when is_list(Config) ->
    Dir = dir(Config, ~"literal"),
    File = write(Dir, ~"a.md", ~"---\ntitle: São\norder: 2\ndraft: true\n---\n## Olá \"você\"\n"),
    Expected = arizona_markdown:load(File),
    Mod = compile_load(
        Dir,
        md_literal,
        page([
            ~"html() -> arizona_markdown:html(~\"a.md\").\n",
            ~"props() -> arizona_markdown:props(\"a.md\").\n",
            ~"-record(page, {body = arizona_markdown:html(\"a.md\") :: binary()}).\n",
            ~"record() -> #page{}.\n",
            ~"load() -> fun() -> [arizona_markdown:load(<<\"a.md\">>)] end().\n",
            ~"render(Bindings) -> ?html({main, [{id, ?get(id)}], [?markdown(~\"a.md\")]}).\n"
        ])
    ),
    ok = file:delete(File),
    #{content := #{s := [Html]}} = Expected,
    ?assertEqual(Html, Mod:html()),
    ?assertEqual(#{title => ~"São", order => 2, draft => true}, Mod:props()),
    ?assertEqual([Expected], Mod:load()),
    ?assertEqual({page, Html}, Mod:record()),
    ?assertMatch({_, _}, binary:match(render(Mod, #{}), Html)).

%% After Arizona's own transform ran, the call sits inside a compiled slot.
either_header_order_embeds(Config) when is_list(Config) ->
    Dir = dir(Config, ~"order"),
    File = write(Dir, ~"a.md", ~"## Hi\n"),
    Mod = compile_load(Dir, md_order, [
        ~"-include_lib(\"arizona/include/arizona_stateful.hrl\").\n",
        ~"-include(\"arizona_markdown.hrl\").\n",
        ~"-export([mount/1, render/1]).\n",
        ~"mount(_) -> {#{id => ~\"p\"}, #{}}.\n",
        ~"render(Bindings) -> ?html({main, [{id, ?get(id)}], [?markdown(\"a.md\")]}).\n"
    ]),
    ok = file:delete(File),
    ?assertMatch({_, _}, binary:match(render(Mod, #{}), ~"<h2 id=\"hi\">Hi</h2>")).

non_literal_paths_read_at_run_time(Config) when is_list(Config) ->
    Dir = dir(Config, ~"runtime"),
    File = write(Dir, ~"a.md", ~"one\n"),
    Mod = compile_load(
        Dir,
        md_runtime,
        page([
            ~"html(File) -> arizona_markdown:html(File).\n",
            ~"nested(F) -> arizona_markdown:html(hd([F, arizona_markdown:html(\"a.md\")])).\n",
            ~"render(Bindings) -> ?html({main, [{id, ?get(id)}], [?markdown(?get(file))]}).\n"
        ])
    ),
    _ = write(Dir, ~"a.md", ~"two\n"),
    ?assertEqual(~"<p>two</p>", Mod:html(File)),
    ?assertEqual(~"<p>two</p>", Mod:nested(File)),
    ?assertMatch({_, _}, binary:match(render(Mod, #{file => File}), ~"<p>two</p>")).

%% Beside the source first, then the include path in order.
paths_are_looked_up_like_includes(Config) when is_list(Config) ->
    Dir = dir(Config, ~"lookup"),
    App = dir(Config, ~"lookup_app"),
    _ = write(Dir, ~"both.md", ~"beside\n"),
    _ = write(App, ~"both.md", ~"app\n"),
    ok = file:make_dir(filename:join(App, ~"priv")),
    _ = write(App, ~"priv/only.md", ~"only\n"),
    Absolute = write(App, ~"absolute.md", ~"absolute\n"),
    Mod = compile_load(
        Dir,
        md_lookup,
        page([
            ~"both() -> arizona_markdown:html(\"both.md\").\n",
            ~"only() -> arizona_markdown:html(\"priv/only.md\").\n",
            [~"absolute() -> arizona_markdown:html(\"", Absolute, ~"\").\n"],
            ~"render(Bindings) -> ?html({main, [{id, ?get(id)}], []}).\n"
        ]),
        [{i, unicode:characters_to_list(App)}]
    ),
    ?assertEqual(
        [~"<p>beside</p>", ~"<p>only</p>", ~"<p>absolute</p>"],
        [Mod:both(), Mod:only(), Mod:absolute()]
    ).

embed_false_reads_at_run_time(Config) when is_list(Config) ->
    Dir = dir(Config, ~"dev"),
    _ = write(Dir, ~"a.md", ~"one\n"),
    Mod = compile_load(
        Dir,
        md_dev,
        page([
            ~"html() -> arizona_markdown:html(\"a.md\").\n",
            ~"render(Bindings) -> ?html({main, [{id, ?get(id)}], [?markdown(\"a.md\")]}).\n"
        ]),
        [{arizona_markdown, #{embed => false}}]
    ),
    ?assertEqual(~"<p>one</p>", Mod:html()),
    _ = write(Dir, ~"a.md", ~"two\n"),
    ?assertEqual(~"<p>two</p>", Mod:html()),
    ?assertMatch({_, _}, binary:match(render(Mod, #{}), ~"<p>two</p>")).

%% Every bad call of the module is reported, at its line, `embed => false` included.
bad_files_are_compile_errors(Config) when is_list(Config) ->
    Dir = dir(Config, ~"errors"),
    _ = write(Dir, ~"bad.md", ~"---\ntitle\n---\n"),
    Body = page([
        ~"a() -> arizona_markdown:html(\"gone.md\").\n",
        ~"b() -> arizona_markdown:html(~\"bad.md\").\n",
        ~"render(Bindings) -> ?html({main, [{id, ?get(id)}], []}).\n"
    ]),
    [
        begin
            {error, [{Source, [Gone, Bad]}], []} = compile(Dir, md_errors, Body, Opts),
            ?assertEqual("md_errors.erl", filename:basename(Source)),
            {{7, _}, arizona_markdown_transform, GoneReason} = Gone,
            {{8, _}, arizona_markdown_transform, BadReason} = Bad,
            ?assertEqual(
                ~"gone.md: no such file or directory",
                unicode:characters_to_binary(arizona_markdown_transform:format_error(GoneReason))
            ),
            ?assertMatch(
                {_, _},
                binary:match(
                    unicode:characters_to_binary(
                        arizona_markdown_transform:format_error(BadReason)
                    ),
                    ~"bad.md: line 2: expected `key: value`"
                )
            )
        end
     || Opts <- [[], [{arizona_markdown, #{embed => false}}]]
    ].

%% Each literal names the bytes it holds at run time, valid UTF-8 or not, whether the
%% file is embedded or read later.
literal_paths_keep_their_bytes(Config) when is_list(Config) ->
    Dir = dir(Config, ~"bytes"),
    Latin1 = <<"p", 16#E1, "gina.md">>,
    ok = file:write_file(filename:join(Dir, Latin1), ~"latin1\n"),
    _ = write(Dir, ~"página.md", ~"utf8\n"),
    Body = page([
        ~"bytes() -> arizona_markdown:html(<<\"página.md\">>).\n",
        ~"text() -> arizona_markdown:html(~\"página.md\").\n",
        ~"string() -> arizona_markdown:html(\"página.md\").\n",
        ~"render(Bindings) -> ?html({main, [{id, ?get(id)}], []}).\n"
    ]),
    [
        begin
            Mod = compile_load(Dir, Name, Body, [{arizona_markdown, #{embed => Embed}}]),
            ?assertEqual(
                [~"<p>latin1</p>", ~"<p>utf8</p>", ~"<p>utf8</p>"],
                [Mod:bytes(), Mod:text(), Mod:string()]
            )
        end
     || {Name, Embed} <:- [{md_bytes_embed, true}, {md_bytes_read, false}]
    ].

%% `LC_ALL=C` makes the file name encoding Latin-1; a binary path names the same file.
native_file_names_are_found(Config) when is_list(Config) ->
    Dir = dir(Config, ~"native"),
    _ = write(Dir, ~"é.md", ~"one\n"),
    Body = page([
        ~"html() -> arizona_markdown:html(~\"é.md\").\n",
        ~"render(Bindings) -> ?html({main, [{id, ?get(id)}], []}).\n"
    ]),
    [
        begin
            {ok, Peer, _Node} = peer:start(#{
                connection => standard_io, args => ["-pa" | code:get_path()] ++ [Flag]
            }),
            ?assertMatch(
                {ok, md_native, _Beam, []},
                peer:call(Peer, ?MODULE, compile, [Dir, md_native, Body, []]),
                Flag
            ),
            ok = peer:stop(Peer)
        end
     || Flag <- ["+fnl", "+fnu"]
    ].

literal_options_are_converted_too(Config) when is_list(Config) ->
    Dir = dir(Config, ~"options"),
    File = write(Dir, ~"a.md", ~"[b](/b)\n"),
    Body = page([
        ~"html() ->\n",
        ~"    arizona_markdown:html(\"a.md\", #{link_attrs => [az_navigate, {x, ~\"é\"}]}).\n",
        ~"load() -> arizona_markdown:load(\"a.md\", #{link_attrs => [az_navigate]}).\n",
        ~"later(Opts) -> arizona_markdown:html(\"a.md\", Opts).\n",
        ~"render(Bindings) ->\n",
        ~"    ?html({main, [{id, ?get(id)}], [\n",
        ~"        ?markdown(\"a.md\", #{link_attrs => [az_navigate]})\n",
        ~"    ]}).\n"
    ]),
    Link = ~"<a href=\"/b\" az-navigate>b</a>",
    Check = fun(Mod) ->
        ?assertEqual(~"<p><a href=\"/b\" az-navigate x=\"é\">b</a></p>", Mod:html()),
        ?assertMatch(
            #{content := #{s := [<<"<p>", Link:(byte_size(Link))/binary, "</p>">>]}}, Mod:load()
        ),
        ?assertMatch({_, _}, binary:match(render(Mod, #{}), Link))
    end,
    Check(compile_load(Dir, md_opts_read, Body, [{arizona_markdown, #{embed => false}}])),
    Mod = compile_load(Dir, md_opts, Body),
    ok = file:delete(File),
    Check(Mod),
    %% Options known only at run time leave the call, path and all, for run time.
    ?assertError({arizona_markdown, "a.md", {read, enoent}}, Mod:later(#{})).

bad_options_are_compile_errors(Config) when is_list(Config) ->
    Dir = dir(Config, ~"bad_options"),
    _ = write(Dir, ~"a.md", ~"x\n"),
    Body = page([
        ~"a() -> arizona_markdown:html(\"a.md\", #{link_attrs => az_navigate}).\n",
        ~"b() -> arizona_markdown:load(\"a.md\", []).\n",
        ~"render(Bindings) -> ?html({main, [{id, ?get(id)}], []}).\n"
    ]),
    ?assertMatch(
        {error,
            [
                {_, [
                    {
                        {7, _},
                        arizona_markdown_transform,
                        {arizona_markdown, _, {bad_link_attrs, az_navigate}}
                    },
                    {{8, _}, arizona_markdown_transform, {arizona_markdown, _, {bad_options, []}}}
                ]}
            ],
            []},
        compile(Dir, md_bad_options, Body, [])
    ).

%% --------------------------------------------------------------------
%% Helpers
%% --------------------------------------------------------------------

%% `Functions` start on line 7 of the source.
page(Functions) ->
    [
        ~"-compile([export_all, nowarn_export_all]).\n",
        ~"-include(\"arizona_markdown.hrl\").\n",
        ~"-include_lib(\"arizona/include/arizona_stateful.hrl\").\n",
        ~"mount(#{file := File}) -> {#{id => ~\"p\", file => File}, #{}};\n",
        ~"mount(_) -> {#{id => ~\"p\"}, #{}}.\n"
        | Functions
    ].

compile_load(Dir, Mod, Body) ->
    compile_load(Dir, Mod, Body, []).

compile_load(Dir, Mod, Body, Opts) ->
    {ok, Mod, Beam, []} = compile(Dir, Mod, Body, Opts),
    {module, Mod} = code:load_binary(Mod, atom_to_list(Mod) ++ ".beam", Beam),
    Mod.

compile(Dir, Mod, Body, Opts) ->
    Source = write(Dir, <<(atom_to_binary(Mod))/binary, ".erl">>, [
        ~"-module(", atom_to_binary(Mod), ~").\n", Body
    ]),
    Include = filename:join(code:lib_dir(arizona_markdown), "include"),
    compile:file(unicode:characters_to_list(Source), [
        binary, return, warnings_as_errors, {i, Include} | Opts
    ]).

render(Mod, Bindings) ->
    iolist_to_binary(arizona_render:render_view_to_iolist(Mod, #{bindings => Bindings})).

dir(Config, Name) ->
    Dir = filename:join(proplists:get_value(priv_dir, Config), Name),
    ok = file:make_dir(Dir),
    unicode:characters_to_binary(Dir).

write(Dir, Name, Content) ->
    File = filename:join(Dir, Name),
    ok = file:write_file(File, unicode:characters_to_binary(Content)),
    File.
