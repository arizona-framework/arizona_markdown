%% The HTML of a markdown file, spliced as markup into a content slot. Include it
%% beside arizona_stateful.hrl or arizona_stateless.hrl.
-define(markdown(File), arizona_template:raw(arizona_markdown:html(File))).
