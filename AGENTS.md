# AGENTS.md — Passport

A WoW addon (Lua 5.1, WoW: Forever client `## Interface: 16001`) that exports a character as a code for transfer
to a ForeverCore server. The cross-tree agreements in `~/Developer/github.com/blairham/AGENTS.md` apply.

## Quick reference

| Target | Does |
|---|---|
| `make test` | headless tests (`lua tests/run.lua . tests/fixtures`), also rewrites the fixtures |
| `make check` | same as test |
| `make install WOW_ADDONS=...` | symlink into the game's AddOns folder |
| `make package` | `dist/Passport-<version>.zip` |

## Layout

- `Libs/`: LibStub and LibDeflate 1.0.2-release, **unmodified** (the zlib License requires altered versions to be
  marked). Update by replacing the file with an upstream release.
- `Json.lua`: strict JSON encode/decode; sorted keys, so a character encodes the same way every time.
- `Codec.lua`: the code (`PASSPORT:<v>:<adler32>:<payload>`). `docs/FORMAT.md` is the contract with the importer.
- `Capture.lua`: reading the character. Modern `C_*` APIs first, classic names as fallback, every call guarded.
- `UI.lua`: the window (checklist + code). `Core.lua`: namespace, events, `PassportDB`, `/passport`.

## Rules

- **`docs/FORMAT.md` is a contract.** Adding a field is fine within a version; renaming or changing a field's
  meaning needs a new format version, and the importer must be updated in the same change.
- Read only what the player's own client shows. No network calls, no automation, nothing that acts in the game.
- Slot- and bag-keyed tables use string keys so they always encode as JSON objects.
- Every capture change gets a test in both the modern and the classic stub (`tests/wow.lua`).

## CI and release

- `.github/workflows/ci.yml` runs `make test` under Lua 5.1 (the game's version) on every push and PR.
- **Releasing is a `vX.Y.Z` tag** (the first is `v0.0.0`). `release.yml` stamps the tag's version into the TOC,
  runs `make package`, and publishes `Passport-<version>.zip` with a `release.json` marking it as the WoW Forever
  (interface 16001) build. The launcher's Addons tab finds it because the website lists `blairham/Passport` in its
  `sources.json` and reads the latest release, so a new tag is all an update needs.
