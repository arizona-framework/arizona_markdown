%% The HTML of a markdown file, spliced as markup into a content slot. Include it
%% beside arizona_stateful.hrl or arizona_stateless.hrl, in either order.
%%
%% The transform converts a file named by a literal path as the module compiles.
-compile({parse_transform, arizona_markdown_transform}).

-define(markdown(File), arizona_template:raw(arizona_markdown:html(File))).
-define(markdown(File, Opts), arizona_template:raw(arizona_markdown:html(File, Opts))).
