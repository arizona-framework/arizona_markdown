-module(arizona_markdown_layout).
-moduledoc "A layout titled by the page's front matter.".
-include_lib("arizona/include/arizona_stateless.hrl").

-export([render/1]).

-spec render(az:bindings()) -> az:template().
render(Bindings) ->
    ?html([
        ~"<!DOCTYPE html>",
        {html, [], [
            {head, [], [{title, [], [?get(title)]}]},
            {body, [], [?inner_content]}
        ]}
    ]).
