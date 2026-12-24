-module(arizona_markdown_front_matter).
-moduledoc """
Decodes the front matter of a markdown file: flat `key: value` lines, a subset
of YAML. Whatever YAML would read differently from how this module reads it is
refused, never taken as text, so a file means the same to any other YAML tool.

- A key is lowercase letters, digits and underscores, starting with a letter,
  and becomes an atom.
- A value is text, as a binary. An integer and `true`/`false` keep their type;
  quote one to have it as text.
- A value holding `: ` or ` #`, or starting with a character YAML gives a
  meaning, must be quoted. A quoted value holds no quote of its own kind and no
  backslash.
- Blank lines and `#` comment lines are skipped.
""".

%% --------------------------------------------------------------------
%% API function exports
%% --------------------------------------------------------------------

-export([decode/1]).

%% --------------------------------------------------------------------
%% Types exports
%% --------------------------------------------------------------------

-export_type([props/0]).
-export_type([reason/0]).

%% --------------------------------------------------------------------
%% Types definitions
%% --------------------------------------------------------------------

-nominal props() :: #{atom() => binary() | integer() | boolean()}.

-nominal reason() ::
    not_key_value
    | {invalid_key, binary()}
    | {duplicate_key, atom()}
    | {missing_value, atom()}
    | {unsupported_value, atom(), binary()}.

%% --------------------------------------------------------------------
%% API Functions
%% --------------------------------------------------------------------

%% A key becomes an atom: front matter is the author's own (see `arizona_markdown`, "Trust").
-elvis([{elvis_style, no_common_caveats_call, disable}]).

-doc """
Decodes the text between the `---` lines. An error names the line, counted from
1 at the first one of `Source`.
""".
-spec decode(Source) -> {ok, props()} | {error, {Line, reason()}} when
    Source :: binary(),
    Line :: pos_integer().
decode(Source) ->
    decode_lines(binary:split(Source, ~"\n", [global]), 1, #{}).

%% --------------------------------------------------------------------
%% Internal functions
%% --------------------------------------------------------------------

decode_lines([], _Number, Props) ->
    {ok, Props};
decode_lines([Line | Rest], Number, Props) ->
    case decode_line(string:trim(Line, trailing, " \t\r")) of
        skip ->
            decode_lines(Rest, Number + 1, Props);
        {ok, Key, _Value} when is_map_key(Key, Props) ->
            {error, {Number, {duplicate_key, Key}}};
        {ok, Key, Value} ->
            decode_lines(Rest, Number + 1, Props#{Key => Value});
        {error, Reason} ->
            {error, {Number, Reason}}
    end.

decode_line(<<>>) ->
    skip;
decode_line(<<"#", _Comment/binary>>) ->
    skip;
decode_line(Line) ->
    %% YAML needs the space: `a:b` is one scalar.
    case re:run(Line, ~"^([^:]*):(?:[ \\t]+(.*))?$", [{capture, all_but_first, binary}]) of
        {match, [Name]} -> decode_pair(Name, <<>>);
        {match, [Name, Text]} -> decode_pair(Name, Text);
        nomatch -> {error, not_key_value}
    end.

decode_pair(Name, Text) ->
    case re:run(Name, ~"^[a-z][a-z0-9_]*\\z", [{capture, none}]) of
        match -> decode_value(binary_to_atom(Name), Text);
        nomatch -> {error, {invalid_key, Name}}
    end.

decode_value(Key, <<>>) ->
    {error, {missing_value, Key}};
decode_value(Key, <<Quote, Rest/binary>> = Text) when Quote =:= $"; Quote =:= $' ->
    case binary:split(Rest, [<<Quote>>, ~"\\"]) of
        [Value, <<>>] when binary_part(Text, byte_size(Text), -1) =:= <<Quote>> ->
            {ok, Key, Value};
        _Unsupported ->
            {error, {unsupported_value, Key, Text}}
    end;
decode_value(Key, ~"true") ->
    {ok, Key, true};
decode_value(Key, ~"false") ->
    {ok, Key, false};
decode_value(Key, Text) ->
    case re:run(Text, ~"^(?:0|-?[1-9][0-9]*)\\z", [{capture, none}]) of
        match -> {ok, Key, binary_to_integer(Text)};
        nomatch -> decode_text(Key, Text)
    end.

%% The characters YAML refuses or reads as syntax at the start of a plain scalar
%% (`-`, `?` and `:` only before a space), its null, and the two sequences that end
%% one: a comment and a nested mapping.
decode_text(Key, Text) ->
    Syntax = ~"^[\\[\\]{},&*!|>%@`#]|^[-?:](?:\\s|\\z)|^(?:~|null|Null|NULL)\\z|\\s#|:(?:\\s|\\z)",
    case re:run(Text, Syntax, [{capture, none}]) of
        match -> {error, {unsupported_value, Key, Text}};
        nomatch -> {ok, Key, Text}
    end.
