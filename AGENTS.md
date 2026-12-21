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
- **Releasing is release-please's.** Every push to `main` updates one standing pull request, `chore(main): release
  X.Y.Z`, with the bump and the CHANGELOG.md section worked out from the Conventional Commit subjects since the last
  release. **Merging it is the release, and only Blair merges it**: release-please tags `vX.Y.Z`, creates the GitHub
  release, and calls `release.yml`, which stamps the version into the TOC, runs `make package` and attaches
  `Passport-<version>.zip` and a `release.json` marking it as the WoW Forever (interface 16001) build. The launcher's
  Addons tab finds it because the website lists `TrinityForeverCore/addon-passport` in its `sources.json` and reads the latest release.
  A hand-pushed tag releases nothing.
- **PR titles are Conventional Commits** (`pr-title.yml` checks them): `feat(scope): …` is a minor bump while below
  1.0, `fix: …` a patch, `feat!: …` breaking; `docs`/`ci`/`build`/`refactor`/`test`/`chore`/`style` are left out of the
  changelog. The squash commit takes the PR title. A commit that reached `main` with another subject can be named for
  release-please by a `BEGIN_COMMIT_OVERRIDE` … `END_COMMIT_OVERRIDE` block in its merged PR's body (messages
  separated by a blank line; never write the opening marker anywhere else in a body).
- Release-please runs as the `blairham-release` GitHub App: `RELEASE_APP_CLIENT_ID` (variable) and
  `RELEASE_APP_PRIVATE_KEY` (secret), so its pull request triggers the checks.
