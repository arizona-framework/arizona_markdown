-module(arizona_markdown_front_matter).
-moduledoc """
Decodes the front matter of a markdown file: flat `key: value` lines, a subset
of YAML. Whatever YAML would read differently from how this module reads it is
refused, never taken as text, so a file means the same to any other YAML tool.

- A key is lowercase letters, digits and underscores, starting with a letter,
  and becomes an atom.
- A value is text, as a binary. An integer and `true`/`false` keep their type.
- Anything else some YAML version reads as other than text must be quoted: `yes`,
  `True`, `1.2`, `007`, `2026-01-31`, a value holding `: ` or ` #`, or one starting
  with a character YAML gives a meaning. A quoted value is always text, and holds no
  quote of its own kind and no backslash.
- Blank lines and `#` comment lines are skipped. A tab beside a key or value is refused.
""".

%% --------------------------------------------------------------------
%% API function exports
%% --------------------------------------------------------------------

-export([decode/1]).

%% --------------------------------------------------------------------
%% Types exports
%% --------------------------------------------------------------------

-export_type([props/0]).
-export_type([value/0]).
-export_type([reason/0]).

%% --------------------------------------------------------------------
%% Types definitions
%% --------------------------------------------------------------------

-nominal props() :: #{atom() => value()}.

-nominal value() :: binary() | integer() | boolean().

-nominal reason() ::
    not_key_value
    | control_character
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
    case decode_line(string:trim(Line, trailing, " \r")) of
        skip ->
            decode_lines(Rest, Number + 1, Props);
        {ok, Key, _Value} when is_map_key(Key, Props) ->
            {error, {Number, {duplicate_key, Key}}};
        {ok, Key, Value} ->
            decode_lines(Rest, Number + 1, Props#{Key => Value});
        {error, Reason} ->
            {error, {Number, Reason}}
    end.

%% YAML refuses these characters, or ends the line at one (CR, NEL, U+2028, U+2029). A tab
%% beside a value only some parsers take.
decode_line(Line) ->
    Refused =
        ~"[\\x{0}-\\x{8}\\n-\\x{1F}\\x{7F}-\\x{9F}\\x{2028}\\x{2029}\\x{FEFF}\\x{FFFE}-\\x{FFFF}]",
    maybe
        nomatch ?= re:run(Line, Refused, [unicode, {capture, none}]),
        %% Blank or a comment, indented or not.
        {content, nomatch} ?= {content, re:run(Line, ~"^[ \\t]*(?:#|\\z)", [{capture, none}])},
        nomatch ?= binary:match(Line, ~"\t"),
        decode_content(Line)
    else
        {content, match} -> skip;
        _Found -> {error, control_character}
    end.

decode_content(Line) ->
    %% YAML needs the space: `a:b` is one scalar.
    case re:run(Line, ~"^([^:]*):(?: +(.*))?$", [{capture, all_but_first, binary}]) of
        {match, [Name]} -> decode_pair(Name, <<>>);
        {match, [Name, Text]} -> decode_pair(Name, Text);
        nomatch -> {error, not_key_value}
    end.

%% An atom holds at most 255 characters.
decode_pair(Name, Text) ->
    case re:run(Name, ~"^[a-z][a-z0-9_]{0,254}\\z", [{capture, none}]) of
        match ->
            case is_yaml_typed(Name) of
                true -> {error, {invalid_key, Name}};
                false -> decode_value(binary_to_atom(Name), Text)
            end;
        nomatch ->
            {error, {invalid_key, Name}}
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
%% (`-`, `?` and `:` only before a space), and the two sequences that end one: a comment
%% and a nested mapping.
decode_text(Key, Text) ->
    Syntax = ~"^[\\[\\]{},&*!|>%@`#]|^[-?:](?:\\s|\\z)|\\s#|:(?:\\s|\\z)",
    case re:run(Text, Syntax, [{capture, none}]) =:= match orelse is_yaml_typed(Text) of
        true -> {error, {unsupported_value, Key, Text}};
        false -> {ok, Key, Text}
    end.

%% Whether YAML 1.1 or 1.2 reads the plain scalar as a null, a boolean, a number or a
%% date. Parsers differ on which of the two they follow.
is_yaml_typed(Text) ->
    Typed =
        ~"""
    ^(?:
        ~ | null | true | false | yes | no | on | off | y | n
      | [-+]? 0b [01_]+
      | [-+]? 0x [0-9a-f_]+
      | [-+]? 0o [0-7_]+
      | [-+]? [0-9][0-9_]* (?: : [0-5]?[0-9] )+ (?: \. [0-9_]* )?
      | [-+]? (?: [0-9][0-9_]* (?: \. [0-9_]* )? | \. [0-9_]* ) (?: e [-+]? [0-9]+ )?
      | [-+]? \. inf
      | \. nan
      | [0-9]{4} - [0-9]{1,2} - [0-9]{1,2} (?: (?: t | [ \t]+ ) [0-9] .* )?
      | = | <<
    )\z
    """,
    re:run(Text, Typed, [extended, caseless, {capture, none}]) =:= match.
