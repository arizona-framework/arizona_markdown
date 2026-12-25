-module(arizona_markdown_transform).
-moduledoc """
Converts the markdown files a module names by a literal path as it compiles.

`arizona_markdown.hrl` applies it. A call to `arizona_markdown:html/1`, `props/1`
or `load/1` (`?markdown(File)` is one) whose argument is a literal string or
binary is replaced by the value it returns, so nothing is read or parsed at run
time. `html/2` and `load/2` are too when their options are literal. Any other argument
leaves the call as written.

A relative path is looked up as `-include` looks up a file: beside the module's
source, then in the compiler's include path, which under rebar3 has the
application's own directory (`~"priv/pages/about.md"`). With the compiler's
`deterministic` option the source's directory is unknown, so name the file from the
include path. A file that is missing or does not load, or a wrong option, is a
compile error at the call.

With `{arizona_markdown, #{embed => false}}` in the compile options the call stays,
naming the file by its absolute path: an edit then shows on the next render, with
no recompile.
""".

%% --------------------------------------------------------------------
%% API function exports
%% --------------------------------------------------------------------

-export([parse_transform/2]).

%% --------------------------------------------------------------------
%% Error formatting exports
%% --------------------------------------------------------------------

-export([format_error/1]).

%% --------------------------------------------------------------------
%% Ignore xref warnings
%% --------------------------------------------------------------------

-ignore_xref([parse_transform/2, format_error/1]).

%% --------------------------------------------------------------------
%% Records
%% --------------------------------------------------------------------

-record(state, {
    %% The file the forms being read come from: the source, or a header.
    file = "nofile" :: file:filename(),
    include_path :: [file:filename()],
    embed :: boolean(),
    errors = [] :: [{file:filename(), [{erl_anno:location(), module(), term()}]}]
}).

%% --------------------------------------------------------------------
%% API Functions
%% --------------------------------------------------------------------

-doc false.
-spec parse_transform([Form], [compile:option()]) -> [Form] | {error, Errors, []} when
    Form :: erl_parse:abstract_form() | erl_parse:form_info(),
    Errors :: [{file:filename(), [{erl_anno:location(), module(), term()}]}].
parse_transform(Forms, Options) ->
    State0 = #state{
        include_path = [Dir || {i, Dir} <- Options],
        embed = maps:get(embed, proplists:get_value(arizona_markdown, Options, #{}), true)
    },
    case lists:mapfoldl(fun transform_form/2, State0, Forms) of
        {Transformed, #state{errors = []}} -> Transformed;
        {_Forms, #state{errors = Errors}} -> {error, lists:reverse(Errors), []}
    end.

%% --------------------------------------------------------------------
%% Error formatting
%% --------------------------------------------------------------------

-doc false.
-spec format_error(term()) -> unicode:chardata().
format_error(Reason) ->
    #{general := Text} = arizona_markdown:format_error(Reason, []),
    Text.

%% --------------------------------------------------------------------
%% Internal functions
%% --------------------------------------------------------------------

transform_form({attribute, _, file, {File, _Line}} = Form, State) ->
    {Form, State#state{file = File}};
transform_form({function, Anno, Name, Arity, Clauses0}, State0) ->
    {Clauses, State} = transform(Clauses0, State0),
    {{function, Anno, Name, Arity, Clauses}, State};
%% A record's default is an expression too, built where the record is.
transform_form({attribute, Anno, record, {Name, Fields0}}, State0) ->
    {Fields, State} = transform(Fields0, State0),
    {{attribute, Anno, record, {Name, Fields}}, State};
transform_form(Form, State) ->
    {Form, State}.

transform(
    {call, Anno, {remote, _, {atom, _, arizona_markdown}, {atom, _, Function}}, [Arg | Rest]} =
        Call,
    State
) ->
    maybe
        ok ?= reads_file(Function, Rest),
        {ok, Path} ?= literal_path(Arg),
        {ok, Opts} ?= literal_opts(Rest),
        convert(Function, Path, Opts, Call, Anno, State)
    else
        error -> transform_call(Call, State)
    end;
transform(Tuple, State0) when is_tuple(Tuple) ->
    {Elements, State} = transform(tuple_to_list(Tuple), State0),
    {list_to_tuple(Elements), State};
transform([Head0 | Tail0], State0) ->
    {Head, State1} = transform(Head0, State0),
    {Tail, State} = transform(Tail0, State1),
    {[Head | Tail], State};
transform(Term, State) ->
    {Term, State}.

transform_call({call, Anno, Function, Args0}, State0) ->
    {Args, State} = transform(Args0, State0),
    {{call, Anno, Function, Args}, State}.

%% The functions taking a file, by the arguments after it.
reads_file(html, []) -> ok;
reads_file(html, [_Opts]) -> ok;
reads_file(load, []) -> ok;
reads_file(load, [_Opts]) -> ok;
reads_file(props, []) -> ok;
reads_file(_Function, _Rest) -> error.

%% `"path"`, `~"path"` and `<<"path">>`, as the value each is at run time: a binary holds
%% the name's bytes, whatever encoding the node reads file names in.
literal_path({string, _, Path}) ->
    {ok, Path};
literal_path({bin, _, [{bin_element, _, {string, _, Path}, default, [utf8]}]}) ->
    {ok, unicode:characters_to_binary(Path)};
literal_path({bin, _, [{bin_element, _, {string, _, Path}, default, default}]}) ->
    {ok, <<<<Byte>> || Byte <- Path>>};
literal_path(_Expr) ->
    error.

%% The options as given, or `error` when one is known only at run time.
literal_opts(Rest) ->
    try
        {ok, [erl_parse:normalise(Expr) || Expr <- Rest]}
    catch
        error:_NotLiteral -> error
    end.

convert(Function, Path, Opts, {call, _, Remote, [_ | Rest]} = Call, Anno, State) ->
    File = find(Path, State),
    try erlang:apply(arizona_markdown, Function, [File | Opts]) of
        Value when State#state.embed ->
            {abstract(Value, Anno), State};
        _Value ->
            {{call, Anno, Remote, [abstract_file(File, Anno) | Rest]}, State}
    catch
        error:{arizona_markdown, _, _} = Reason ->
            Error = {State#state.file, [{erl_anno:location(Anno), ?MODULE, Reason}]},
            {Call, State#state{errors = [Error | State#state.errors]}}
    end.

%% A file found nowhere keeps the path as written, which reading it then reports.
find(Path, #state{file = Source, include_path = IncludePath}) ->
    Candidates = [
        filename:absname(filename:join(Dir, Path))
     || Dir <- [filename:dirname(Source) | IncludePath]
    ],
    case lists:search(fun filelib:is_regular/1, Candidates) of
        {value, File} -> File;
        false -> Path
    end.

%% A string stays one: which bytes it names depends on the node that reads the file.
abstract_file(File, Anno) when is_list(File) -> {string, Anno, File};
abstract_file(File, Anno) ->
    Bytes = [{bin_element, Anno, {integer, Anno, B}, default, default} || <<B>> <= File],
    {bin, Anno, Bytes}.

%% Text is written as `~"..."` compiles, code points under `/utf8`: as raw bytes, a
%% non-ASCII literal is what Arizona's transform warns of (`latin1_binary_literal`).
abstract(Text, Anno) when is_binary(Text) ->
    String = {string, Anno, unicode:characters_to_list(Text)},
    {bin, Anno, [{bin_element, Anno, String, default, [utf8]}]};
abstract(Map, Anno) when is_map(Map) ->
    {map, Anno, [
        {map_field_assoc, Anno, {atom, Anno, Key}, abstract(Value, Anno)}
     || Key := Value <- Map
    ]};
abstract(List, Anno) when is_list(List) ->
    lists:foldr(fun(E, Tail) -> {cons, Anno, abstract(E, Anno), Tail} end, {nil, Anno}, List);
abstract(Value, Anno) ->
    erl_parse:abstract(Value, Anno).
