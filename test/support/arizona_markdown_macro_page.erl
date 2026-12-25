-module(arizona_markdown_macro_page).
-moduledoc "A page splicing a markdown file with `?markdown`.".
-include_lib("arizona/include/arizona_stateful.hrl").
-include("arizona_markdown.hrl").

-export([mount/1]).
-export([render/1]).

-spec mount(az:bindings()) -> az:mount_ret().
mount(#{file := File}) ->
    #{title := Title} = arizona_markdown:props(File),
    {#{id => ~"page", file => File, title => Title}, #{}}.

-spec render(az:bindings()) -> az:template().
render(Bindings) ->
    ?html(
        {main, [{id, ?get(id)}], [
            {h1, [], [?get(title)]},
            {article, [], [?markdown(?get(file))]},
            {aside, [], [?markdown(?get(file), #{link_attrs => [az_navigate]})]}
        ]}
    ).
