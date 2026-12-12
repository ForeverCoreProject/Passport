# Passport

A World of Warcraft addon that saves your character as a code, so a game master on another server can rebuild it
there: gear, bags, keyring, bank, mail, gold, level, professions and recipes, spells, talents, reputation,
completed quests and your quest log, titles, macros and action bars.

Built for the WoW: Forever client (Classic 1.60.1, `## Interface: 16001`); it also falls back to the classic
API names, so it works on older Classic clients.

## For players

1. Install Passport and log in on the character you want to bring.
2. Type `/passport`. The checklist shows what has been read and what still needs a visit:
   - **talk to a banker once** so Passport can read your bank,
   - **open each profession's window once** so it can read your recipes,
   - open your **mailbox** if items are waiting there.
3. Press **Create my code**. The code is selected: press Ctrl+C (Cmd+C on a Mac) and send it to a game master
   on the server you're moving to.

`/passport code` makes a code straight away.

Passport only reads what your own game client already shows you. It doesn't contact any server, and nothing
leaves your computer unless you copy the code yourself.

## For game masters

The code is checked and applied on the destination server by the importer (in the ForeverCoreClient website).
A code is plain text a player could edit, so **every transfer is reviewed before it is applied**; the importer
checks every value against the server's own data. [docs/FORMAT.md](docs/FORMAT.md) describes the code and its
JSON.

## Development

```sh
make test      # headless tests against a stubbed client (modern and classic APIs); refreshes tests/fixtures
make install WOW_ADDONS="/path/to/WoW/_forever_/Interface/AddOns"
make package   # dist/Passport-<version>.zip
```

`tests/fixtures/thrall.code` and `thrall.json` are a real code and its JSON, for the importer's tests.

## License

MIT. Bundles LibDeflate (zlib License) and LibStub (public domain), unmodified. See [LICENSE](LICENSE).
