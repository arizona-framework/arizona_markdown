.PHONY: all compile fmt check test cover doc clean

all: compile

compile:
	rebar3 compile

fmt:
	rebar3 fmt

check:
	rebar3 fmt --check
	rebar3 lint
	rebar3 xref
	rebar3 hank
	rebar3 dialyzer

test:
	rebar3 test

cover: test
	rebar3 check_cover

doc:
	rebar3 ex_doc

clean:
	rebar3 clean
