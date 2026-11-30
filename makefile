.PHONY: compile test install docs clean build benchmark tickets tickets-test

BUILD_LOCK := /tmp/opencode/freer-lib-build.lock

compile:
	raco make -j 8 main.rkt

test: clean
	raco test -j 8 .

install: clean compile docs
	raco pkg install --auto --link

docs:
	raco scribble --htmls +m --dest-name docs --redirect-main http://docs.racket-lang.org/ scribblings/manual.scrbl

clean:
	find . -type f -wholename "*/compiled/*" -delete

build: clean test compile docs

benchmark:
	raco make benchmark/run.rkt
	racket benchmark/run.rkt $(CASE)

tickets:
	racket ~/.config/opencode/skills/ticketing/tickets.rkt check

tickets-test: tickets
	@flock $(BUILD_LOCK) raco test -j 8 --quiet ~/.config/opencode/skills/ticketing/ticket-test.rkt
