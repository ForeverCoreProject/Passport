# Passport code format, version 1

A Passport code is text a player copies out of the game:

```
PASSPORT:1:<adler32>:
<payload, in lines of 64>
```

- `1` is the format version. A reader must refuse a version it does not know rather than guess.
- `<adler32>` is the Adler-32 checksum of the JSON, as 8 lowercase hex digits.
- `<payload>` is the JSON compressed as **raw DEFLATE** (no zlib header) and then encoded with LibDeflate's
  `EncodeForPrint`: bytes packed little-endian into 6-bit groups, each written as one character of
  `abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789()`.
- Whitespace anywhere in a code is ignored (pasting adds line breaks and spaces).

Decoding in Python (what the importer does):

```python
import re, zlib, json
A = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789()"
code = re.sub(r"\s+", "", code)
version, checksum, payload = re.fullmatch(r"PASSPORT:(\d+):([0-9a-f]{8}):(.+)", code).groups()
cache = bits = 0; raw = bytearray()
for ch in payload:
    cache |= A.index(ch) << bits; bits += 6
    while bits >= 8: raw.append(cache & 0xFF); cache >>= 8; bits -= 8
text = zlib.decompress(bytes(raw), -15)
assert "%08x" % zlib.adler32(text) == checksum
data = json.loads(text)
```

**The checksum catches a code cut short or garbled in copying. It does not stop someone editing a code on purpose**
(they can recompute it), so every transfer is reviewed by a GM, and the importer checks every value against the
server's own data.

## The JSON

Tables keyed by a slot or bag number always use **string keys** (`"0"`, `"-1"`, `"23"`). Absent sections mean
the player never opened that window (bank, mailbox, a profession).

| Field | What it is |
|---|---|
| `format` | `1` |
| `addon` | `"Passport 0.0.0-dev"` |
| `exportedAt`, `capturedAt` | Unix times: when the code was made, when the character was last read |
| `build` | `{version, build, date, interface}` of the client, e.g. `"1.60.1"`, `"71346"` |
| `character` | `{name, realm, guid, level, class, classId, race, raceId, sex, faction, xp, xpMax, rested}`; `class`/`race` are the client's file tokens (`"SHAMAN"`, `"Orc"`); `sex` is the client's `UnitSex` (2 male, 3 female) |
| `money` | copper |
| `played` | `{total, level}` seconds, when the client answered `/played` |
| `position` | `{x, y, z, map, facing, zone, bind}`: world coordinates and instance map id from `UnitPosition`, the hearth's name |
| `equipped` | `{"<slot>": item}`, the client's inventory slots `0`-`19` (`0` ammo, `1` head ... `19` tabard) |
| `bags` | `{"<bag>": {size, item?, slots: {"<slot>": item}}}`: bag `0` the backpack, `1`-`4` the bag slots (each with its own `item`), `-2` the keyring |
| `bank` | `{capturedAt, purchasedSlots, bags: {"<container>": {kind, size, item?, slots}}}`: `kind` is `main` (the bank's own storage), `tab` (a bank tab, newer clients' `Enum.BagIndex.CharacterBankTab_N`) or `bag` (a classic bank bag, with its own `item`) |
| `mail` | `{capturedAt, letters: [{sender, subject, money, cod, daysLeft, items: [item]}]}` |
| `skills` | `[{name, group, rank, max}]`, every skill line (professions, secondary skills, weapons, ...) by its localized name and group |
| `recipes` | `{"<profession name>": {capturedAt, ids: [spellId]}}`, learned recipes, read when that profession's window was open |
| `spells` | `[spellId]`, the spellbook |
| `talents` | `[{tab, tabName, index, tier, column, rank, maxRank, name}]`, talents with points, as the classic talent API shows them (for reading; the server can't map these) |
| `traits` | `{configId, treeIds, nodes: [{node, entry, rank}]}`: the active talent config as the server stores it on Classic 1.60 (`character_trait_entry`: traitNodeId, traitNodeEntryId, rank). Absent on a client without `C_Traits` |
| `reputation` | `[{factionId, name, standing}]`, `standing` the absolute reputation value |
| `quests` | `{completed: [questId], log: [{id, title, level, complete, objectives: [{text, type, finished, have, need}]}]}` |
| `titles` | `{known: [titleId], current}` |
| `macros` | `{account: [{name, icon, body}], character: [...]}`, restored client-side, not by the importer |
| `actions` | `{"<slot 1-120>": {type, id, sub}}`, restored client-side, not by the importer |
| `pet` | `{name, family, level}` when a pet was out |

An **item** is `{id, link, count}`: `link` is the client's whole item string
(`item:<id>:<enchant>:<gem1-4>:<suffix>:<unique>:<level>:<spec>:<modifiersMask>:<context>:<numBonusIDs>:<bonusID>...`),
which carries the permanent enchant and, on modern clients like Forever's, the item's bonus IDs. The server keeps
a random suffix as a bonus list (`item_instance.bonusListIDs`), so the importer takes it from the bonus IDs.

## Compatibility

New fields may be added within version 1; a reader ignores fields it does not know. Renaming or changing the
meaning of a field needs version 2.
