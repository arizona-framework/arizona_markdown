-module(arizona_markdown_page).
-moduledoc "A page rendering the bindings `arizona_markdown:load/1` gives it.".
-include_lib("arizona/include/arizona_stateful.hrl").

-export([mount/1]).
-export([render/1]).

-spec mount(az:bindings()) -> az:mount_ret().
mount(#{title := Title, content := Content, pages := Pages}) ->
    {#{id => ~"page", title => Title, content => Content, pages => Pages}, #{}}.

-spec render(az:bindings()) -> az:template().
render(Bindings) ->
    ?html(
        {main, [{id, ?get(id)}], [
            {nav, [], [
                ?each(
                    fun(#{title := Title, path := Path}) -> {a, [{href, Path}], [Title]} end,
                    ?get(pages)
                )
            ]},
            {h1, [], [?get(title)]},
            {article, [], [?get(content)]}
        ]}
    ).
