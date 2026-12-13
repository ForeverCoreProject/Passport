-- Headless tests: lua tests/run.lua . [fixtures-dir]
local root = arg and arg[1] or "."
package.path = root .. "/tests/?.lua;" .. package.path
local W = require("wow")

local passed, failed = 0, 0
local function check(c, what) if c then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end end
local function eq(a, b, what) check(a == b, what .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")") end

W.modern()
W.load(root)
local P = Passport
local J = PassportJson

------------------------------------------------------------------ events
-- Loading got here, so Capture's TRADE_SKILL_UPDATE (unknown to this client, see wow.lua) did not raise.
eq(P:On("TRADE_SKILL_UPDATE", function() end), false, "an event the client lacks is skipped")
eq(W.events.TRADE_SKILL_UPDATE, nil, "and never registered")
local heard = 0
eq(P:On("PASSPORT_TEST_EVENT", function() heard = heard + 1 end), true, "a known event registers")
W.fire("PASSPORT_TEST_EVENT")
eq(heard, 1, "and its handler runs")

------------------------------------------------------------------ JSON
eq(J.Encode({ 1, 2, 3 }), "[1,2,3]", "an array")
eq(J.Encode({ b = 1, a = "x" }), '{"a":"x","b":1}', "an object, keys sorted")
eq(J.Encode({ ["3"] = 1, ["1"] = 2 }), '{"1":2,"3":1}', "string-number keys stay an object")
eq(J.Encode({ [1] = "a", [3] = "c" }), '{"1":"a","3":"c"}', "a sparse table is an object")
eq(J.Encode('say "hi"\n\t\\'), '"say \\"hi\\"\\n\\t\\\\"', "string escapes")
eq(J.Encode(1.5), "1.5", "a float")
eq(J.Encode(12345678), "12345678", "a big integer stays exact")
eq(J.Encode({}), "{}", "an empty table")
local odd = { name = "Ünïcødé ☃", body = '/cast X\n/say "Ride!"', n = -3, list = { 1, { a = true } } }
local back = J.Decode(J.Encode(odd))
eq(back.name, odd.name, "UTF-8 round trips")
eq(back.body, odd.body, "quotes and newlines round trip")
eq(back.list[2].a, true, "nested values round trip")
check(not pcall(J.Decode, '{"a":1'), "truncated JSON is refused")

------------------------------------------------------------------ capture (modern client)
local data = P.Capture:Export()
eq(data.format, 1, "the format number")
eq(data.character.name, "Thrall", "the name")
eq(data.character.class, "SHAMAN", "the class")
eq(data.character.raceId, 2, "the race id")
eq(data.money, 12345678, "the gold")
eq(data.equipped["16"].id, 19019, "the main hand")
eq(data.equipped["16"].link, "item:19019:0:0:0:0:0:0:0:60:0:0:0", "an item keeps its whole item string (enchants, suffix)")
eq(data.equipped["0"].count, 200, "ammo is counted")
eq(data.bags["0"].slots["2"].count, 5, "a stack's count")
eq(data.bags["1"].item.id, 14156, "a bag knows which bag it is")
eq(data.bags["-2"].slots["1"].id, 5396, "the keyring")
local full = J.Encode(data.bags["2"].slots)
check(full:sub(1, 1) == "{", "a full bag still encodes as an object keyed by slot")
eq(#data.quests.completed, 3, "completed quests")
eq(data.quests.completed[1], 5, "completed quests are sorted")
eq(data.quests.log[1].id, 840, "a quest in the log")
eq(data.quests.log[1].objectives[1].have, 3, "an objective's progress")
eq(#data.reputation, 2, "reputation without the bare header")
eq(data.reputation[1].standing, 42999, "a standing")
eq(#data.spells, 2, "spells")
eq(#data.talents, 1, "only talents with points")
eq(data.talents[1].rank, 5, "a talent's rank")
eq(data.traits and data.traits.configId, 7001, "the active trait config")
eq(data.traits and #data.traits.nodes, 2, "trait nodes with points, none without")
eq(data.traits.nodes[1].rank, 5, "a node's rank")
eq(data.traits.nodes[2].entry, 91003, "a choice node keeps the chosen entry, not the first")
eq(#data.skills, 4, "skills without headers")
eq(data.skills[2].group, "Professions", "a skill's group")
eq(data.titles.known[1], 2, "a known title")
eq(data.macros.character[1].name, "Wolf", "a character macro")
eq(data.actions["12"].type, "macro", "an action bar slot")
eq(data.pet.family, "Wolf", "the pet")
eq(data.position.map, 1, "the map")

------------------------------------------------------------------ places: bank, mail, recipes
eq(P:Snapshot().bank, nil, "no bank before a visit")
W.fire("BANKFRAME_OPENED")
local bank = P:Snapshot().bank
check(bank ~= nil, "visiting the bank reads it")
eq(bank.bags["-1"].slots["1"].id, 18564, "the bank's own slots")
eq(bank.bags["5"].item.id, 14155, "a bank bag")
eq(bank.bags["5"].slots["2"].count, 10, "a bank bag's contents")
eq(bank.bags["5"].kind, "bag", "a classic bank bag is marked as one")
eq(bank.bags["-1"].kind, "main", "the bank's own storage is marked main")
eq(bank.bags["6"] and bank.bags["6"].slots["5"].id, 12811, "a bank tab's contents (newer clients)")
eq(bank.bags["6"].kind, "tab", "a bank tab is marked as one")
check(bank.bags["7"] ~= nil, "a bought but empty tab is kept")
eq(bank.bags["8"], nil, "a tab not bought (no slots) is left out")
W.fire("MAIL_INBOX_UPDATE")
eq(P:Snapshot().mail.letters[1].items[1].id, 13468, "mail attachments")
W.fire("TRADE_SKILL_SHOW")
local bs = P:Snapshot().recipes.Blacksmithing
eq(bs and #bs.ids, 2, "recipes from the profession window, unlearned ones left out")
local rows = P.UI.Checklist(P:Snapshot())
local text = {}
for _, r in ipairs(rows) do text[#text + 1] = (r.done and "+" or "-") .. r.text end
local all = table.concat(text, "\n")
check(all:find("+Bank", 1, true) ~= nil, "the checklist ticks the bank")
check(all:find("+Blacksmithing recipes", 1, true) ~= nil, "and Blacksmithing")
check(all:find("-Mining recipes", 1, true) ~= nil, "and asks for Mining")
check(all:find("-First Aid recipes", 1, true) ~= nil, "and First Aid (a secondary skill)")
check(not all:find("Swords recipes", 1, true), "but not weapon skills")

------------------------------------------------------------------ the code
local exportData = P.Capture:Export()
local code, json = P.Codec.Encode(exportData)
check(code:match("^PASSPORT:1:%x%x%x%x%x%x%x%x:\n") ~= nil, "the code's header")
local decoded, why = P.Codec.Decode(code)
check(decoded ~= nil, "a code decodes (" .. tostring(why) .. ")")
eq(decoded and decoded.character.name, "Thrall", "and holds the character")
eq(decoded and decoded.bank.bags["5"].item.id, 14155, "and the bank")
eq(J.Encode(decoded), json, "decoding gives back exactly what was encoded")
local spaced = code:gsub("(.)", "%1 "):gsub("\n", "\r\n")
check(P.Codec.Decode(spaced) ~= nil, "spaces and line endings from pasting don't matter")
local cut = code:sub(1, #code - 40)
check(select(2, P.Codec.Decode(cut)) ~= nil, "a code cut short is refused")
-- Change one payload character: the checksum (or the decompressor) catches it.
local body = code:match("^PASSPORT:1:%x+:\n(.*)$")
local flip = body:sub(1, 100) .. (body:sub(101, 101) == "a" and "b" or "a") .. body:sub(102)
check(select(2, P.Codec.Decode("PASSPORT:1:" .. code:match("^PASSPORT:1:(%x+):") .. ":" .. flip)) ~= nil, "a changed code is refused")
-- A valid payload under another code's checksum: only the checksum can catch this (a payload that was
-- edited and re-compressed decompresses fine).
local otherCode = P.Codec.Encode({ format = 1, character = { name = "Jaina" } })
local swapped = "PASSPORT:1:" .. code:match("^PASSPORT:1:(%x+):") .. ":" .. otherCode:match("^PASSPORT:1:%x+:\n(.*)$")
eq(select(2, P.Codec.Decode(swapped)), "The code doesn't match its checksum (it was changed or cut short).",
   "a re-compressed payload under the wrong checksum is refused by the checksum")
check(select(2, P.Codec.Decode("hello")) ~= nil, "not a code at all")
check(select(2, P.Codec.Decode(code:gsub("^PASSPORT:1:", "PASSPORT:9:"))) ~= nil, "a newer format is refused, not misread")
check(#code < #json, "the code is smaller than the data (" .. #code .. " vs " .. #json .. ")")

-- The importer's tests use this exact code and its JSON.
local fixtures = arg and arg[2]
if fixtures then
    io.open(fixtures .. "/thrall.code", "w"):write(code)
    io.open(fixtures .. "/thrall.json", "w"):write(json)
end

------------------------------------------------------------------ the window
P.UI:Open()
local made = P.UI:MakeCode()
check(P.Codec.Decode(made) ~= nil, "the window's code decodes")

------------------------------------------------------------------ classic client: every fallback
PassportDB = nil
W.classic()
local c = P.Capture:Export()
eq(c.bags["1"].slots["3"].count, 20, "classic: containers")
eq(c.quests.completed[3], 33, "classic: completed quests")
eq(c.quests.log[1].objectives[1].need, 7, "classic: objective counts from the text")
eq(#c.reputation, 2, "classic: reputation")
eq(c.reputation[2].factionId, 530, "classic: faction ids")
eq(#c.spells, 2, "classic: spells")
eq(c.traits, nil, "classic: no traits without C_Traits")
W.fire("TRADE_SKILL_SHOW")
eq(P:Snapshot().recipes.Blacksmithing.ids[1], 16994, "classic: trade skill recipes from their links")
W.fire("CRAFT_SHOW")
eq(P:Snapshot().recipes.Enchanting.ids[1], 20034, "classic: Enchanting's craft window")
check(P.Codec.Decode(P.Codec.Encode(c)) ~= nil, "classic: the code decodes")

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
