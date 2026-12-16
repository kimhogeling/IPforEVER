# Makefile for IPforEVER: checking the addon before you push, and releases.
#
#   make check                         the tests in Docker, with Lua 5.1 (like the game) and 5.4
#   make test                          the tests with the Lua on your computer (no Docker)
#   make zip VERSION=0.8.0             the release zip from tag v0.8.0, checked against the .toc
#   make release VERSION=0.8.0 NOTES=notes.md
#                                      everything in "Releases" (CLAUDE.md) in one go
#
# There's no CI for this project: run `make check` before every push.

LUA   ?= lua
LUAC  ?= luac
IMAGE ?= alpine:3.21

# The globals the addon may set. Everything else must be local or in ns.
ALLOWED_GLOBALS = IPforEVERDB SLASH_IPFOREVER1 SLASH_IPFOREVER2 SLASH_IPFOREVER3

ZIP = IPforEVER-$(VERSION).zip

.PHONY: help check test lint docker-test zip release need-version

help:
	@sed -n '3,9p' Makefile

# All three test suites. Each one stops make with an error if a test fails.
test:
	$(LUA) Tests/run.lua
	$(LUA) Tests/WindowTest.lua
	$(LUA) Tests/GuildSimulation.lua

# Every .lua file compiles, and no file sets a global it shouldn't.
# luac -l lists the compiled code; SETTABUP _ENV "x" means "sets the global x".
lint:
	@for f in *.lua Tests/*.lua Libs/*/*.lua; do $(LUAC) -p "$$f" || exit 1; done
	@found=$$(for f in *.lua; do $(LUAC) -l -l -p "$$f" | grep SETTABUP | grep -oE '_ENV "[A-Za-z_0-9]+"' | cut -d'"' -f2; done | sort -u); \
	for name in $$found; do \
		case " $(ALLOWED_GLOBALS) " in *" $$name "*) ;; *) echo "Global set by accident: $$name"; exit 1;; esac; \
	done; \
	echo "No accidental globals."

# The tests in a fresh Linux container, which is removed afterwards (--rm).
# The files go in through tar instead of a shared folder, so Docker needs no
# access to the addon's folder, and the container can't change your files.
check:
	tar -c --exclude .git --exclude .idea --exclude .vscode --exclude docs --exclude '*.zip' . | \
	docker run -i --rm $(IMAGE) sh -c '\
		apk add --no-cache -q lua5.1 lua5.4 make && \
		mkdir /addon && cd /addon && tar -x && \
		make docker-test'

# Runs inside the container (see check).
docker-test:
	@echo "=== Lua 5.1, like the game"
	$(MAKE) test LUA=lua5.1
	@echo "=== Lua 5.4"
	$(MAKE) test LUA=lua5.4
	$(MAKE) lint LUAC=luac5.4
	@echo "=== All checks passed."

need-version:
	@test -n "$(VERSION)" || { echo "Say which version, like: make $(MAKECMDGOALS) VERSION=0.8.0"; exit 1; }

# The zip colleagues install, built from the tag (git archive leaves out what
# .gitattributes marks export-ignore). Then: is every file the .toc loads in it?
zip: need-version
	git archive --format=zip --prefix=IPforEVER/ -o $(ZIP) v$(VERSION)
	@missing=0; \
	for f in IPforEVER.toc $$(git show v$(VERSION):IPforEVER.toc | tr -d '\r' | grep -v '^#' | grep -v '^[[:space:]]*$$'); do \
		unzip -l $(ZIP) "IPforEVER/$$f" >/dev/null 2>&1 || { echo "Missing in the zip: $$f"; missing=1; }; \
	done; \
	test $$missing = 0 && echo "$(ZIP): every file the .toc loads is in it."

# The steps in "Releases" (CLAUDE.md). Stops before changing anything if the
# notes are missing, files are uncommitted, or a check fails.
release: need-version
	@test -n "$(NOTES)" -a -f "$(NOTES)" || { echo "Write the release notes in a file, then: make release VERSION=$(VERSION) NOTES=<file>"; exit 1; }
	@test "$$(git branch --show-current)" = main || { echo "Releases are made from main."; exit 1; }
	@git diff --quiet && git diff --cached --quiet || { echo "Commit or stash your changes first."; exit 1; }
	@! git rev-parse -q --verify "refs/tags/v$(VERSION)" >/dev/null || { echo "Tag v$(VERSION) exists already."; exit 1; }
	git pull --ff-only
	$(MAKE) check
	sed -i.bak 's/^## Version: .*/## Version: $(VERSION)/' IPforEVER.toc && rm IPforEVER.toc.bak
	git commit -m "Version $(VERSION)" IPforEVER.toc
	git tag v$(VERSION)
	git push origin main v$(VERSION)
	$(MAKE) zip VERSION=$(VERSION)
	gh release create v$(VERSION) $(ZIP) --title "IPforEVER $(VERSION)" --notes-file "$(NOTES)" --verify-tag
