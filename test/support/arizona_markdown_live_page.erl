-module(arizona_markdown_live_page).
-moduledoc "A live page that swaps the markdown it shows, beside a counter.".
-include_lib("arizona/include/arizona_stateful.hrl").

-export([mount/1]).
-export([render/1]).
-export([handle_event/3]).

-spec mount(az:bindings()) -> az:mount_ret().
mount(#{content := Content}) ->
    {#{id => ~"page", content => Content, seen => 0}, #{}}.

-spec render(az:bindings()) -> az:template().
render(Bindings) ->
    ?html(
        {main, [{id, ?get(id)}], [
            {p, [], [?get(seen)]},
            {article, [], [?get(content)]}
        ]}
    ).

-spec handle_event(az:event_name(), az:event_payload(), az:bindings()) -> az:handle_event_ret().
handle_event(~"seen", _Payload, #{seen := Seen} = Bindings) ->
    {Bindings#{seen => Seen + 1}, #{}, []};
handle_event(~"show", #{content := Content}, Bindings) ->
    {Bindings#{content => Content}, #{}, []}.
