# Passport - a World of Warcraft addon; nothing to compile.
#   make test      headless tests (Lua 5.1+ with a stubbed WoW API); refreshes tests/fixtures
#   make install   link this checkout into the game's AddOns folder (set WOW_ADDONS)
#   make package   dist/Passport-<version>.zip, ready to unzip into AddOns

VERSION := $(shell awk '/^.. Version:/ { print $$3 }' Passport.toc)
LUA ?= lua

.PHONY: test check install package clean

test:
	$(LUA) tests/run.lua . tests/fixtures

check: test

install:
	@test -n "$(WOW_ADDONS)" || { echo "Set WOW_ADDONS to the game's Interface/AddOns folder"; exit 1; }
	ln -sfn "$(CURDIR)" "$(WOW_ADDONS)/Passport"

package:
	rm -rf dist && mkdir -p dist/Passport
	cp -R Passport.toc LICENSE README.md Libs Json.lua Core.lua Codec.lua Capture.lua UI.lua dist/Passport/
	cd dist && zip -qr Passport-$(VERSION).zip Passport
	@echo dist/Passport-$(VERSION).zip

clean:
	rm -rf dist
