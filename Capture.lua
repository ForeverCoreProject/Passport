----------------------------------------------------------------------
-- Passport - reading the character.
--
-- Every section reads only what this player's own client shows. Each tries the modern API first (C_Container,
-- C_QuestLog, C_Reputation, C_SpellBook, which the WoW: Forever client has) and falls back to the classic one.
-- Sections the game only shows at a place are read there and kept:
--   bank      when the bank window opens (and as it changes while open)
--   mail      when the mailbox opens
--   recipes   when a profession's window opens (one list per profession)
-- Tables keyed by a slot or bag number use string keys ("0", "-1", "23"), so they always encode as JSON objects,
-- never as arrays, however full they are. docs/FORMAT.md describes every field.
----------------------------------------------------------------------
local P = Passport
local Capture = {}
P.Capture = Capture

local function now() return time and time() or 0 end

----------------------------------------------------------------------
-- Items
----------------------------------------------------------------------
-- "|cff...|Hitem:19019:0:...|h[Name]|h|r" -> "item:19019:0:...", 19019
local function itemString(link)
    if type(link) ~= "string" then return nil end
    local s = link:match("|H(item:[^|]+)|h") or link:match("^(item:[%d:%-]+)")
    local id = s and tonumber(s:match("^item:(%d+)"))
    return s, id
end
Capture.itemString = itemString

local function item(link, count)
    local s, id = itemString(link)
    if not id then return nil end
    return { id = id, link = s, count = count or 1 }
end

local function numSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

local function slotItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then return item(info.hyperlink, info.stackCount) end
        return nil
    end
    if GetContainerItemInfo then
        local _, count, _, _, _, _, link = GetContainerItemInfo(bag, slot)
        return item(link, count)
    end
end

local function bagInventorySlot(bag)
    local fn = (C_Container and C_Container.ContainerIDToInventoryID) or ContainerIDToInventoryID
    if not fn then return nil end
    local ok, inv = pcall(fn, bag)
    return ok and inv or nil
end

-- One container: its own item (for a bag that sits in a bag slot), its size and what is in it.
local function readBag(bag, withBagItem)
    local size = numSlots(bag)
    local out = { size = size, slots = {} }
    if withBagItem then
        local inv = bagInventorySlot(bag)
        if inv then out.item = item(GetInventoryItemLink("player", inv), 1) end
    end
    for slot = 1, size do
        local it = slotItem(bag, slot)
        if it then out.slots[tostring(slot)] = it end
    end
    return out
end

function Capture.Equipped()
    local out = {}
    for slot = 0, 19 do
        local link = GetInventoryItemLink("player", slot)
        if link then
            local count = GetInventoryItemCount and GetInventoryItemCount("player", slot) or 1
            out[tostring(slot)] = item(link, (slot == 0 and count) or 1)   -- slot 0 is ammo: count it
        end
    end
    return out
end

function Capture.Bags()
    local out = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        out[tostring(bag)] = readBag(bag, bag > 0)
    end
    local keyring = KEYRING_CONTAINER
    if keyring and numSlots(keyring) > 0 then out[tostring(keyring)] = readBag(keyring, false) end
    return out
end

-- The bank's containers on this client, in order: the bank's own storage, then any bank tabs (newer
-- clients: Enum.BagIndex.CharacterBankTab_N), then classic bank bags. Each listed once.
function Capture.BankContainers()
    local out, seen = {}, {}
    local function add(id, kind) if id and not seen[id] then seen[id] = true; out[#out + 1] = { id = id, kind = kind } end end
    local idx = Enum and Enum.BagIndex
    add(BANK_CONTAINER or (idx and idx.Bank) or -1, "main")
    if idx then
        local i = 1
        while idx["CharacterBankTab_" .. i] do
            add(idx["CharacterBankTab_" .. i], "tab")
            i = i + 1
        end
    end
    local first = (NUM_BAG_SLOTS or 4) + 1
    for bag = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do
        if not seen[bag] and bagInventorySlot(bag) then add(bag, "bag") end
    end
    return out
end

function Capture.Bank()
    local bank = { capturedAt = now(), bags = {} }
    for _, c in ipairs(Capture.BankContainers()) do
        local b = readBag(c.id, c.kind == "bag")
        b.kind = c.kind
        if b.size > 0 or c.kind == "main" then bank.bags[tostring(c.id)] = b end
    end
    if GetNumBankSlots then bank.purchasedSlots = GetNumBankSlots() end
    return bank
end

function Capture.Mail()
    local out = { capturedAt = now(), letters = {} }
    if not GetInboxNumItems then return out end
    local maxAttach = ATTACHMENTS_MAX_RECEIVE or 16
    for i = 1, GetInboxNumItems() do
        local _, _, sender, subject, money, cod, daysLeft, itemCount = GetInboxHeaderInfo(i)
        local letter = { sender = sender, subject = subject, money = money or 0, cod = cod or 0,
                         daysLeft = daysLeft, items = {} }
        if itemCount and itemCount > 0 then
            for a = 1, maxAttach do
                local link = GetInboxItemLink and GetInboxItemLink(i, a)
                if link then
                    local _, _, _, count = GetInboxItem(i, a)
                    letter.items[#letter.items + 1] = item(link, count)
                end
            end
        end
        out.letters[#out.letters + 1] = letter
    end
    return out
end

----------------------------------------------------------------------
-- Skills, recipes, spells, talents
----------------------------------------------------------------------
function Capture.Skills()
    local out = {}
    if not (GetNumSkillLines and GetSkillLineInfo) then return out end
    if ExpandSkillHeader then pcall(ExpandSkillHeader, 0) end   -- 0 = every header
    local group
    for i = 1, GetNumSkillLines() do
        local name, isHeader, _, rank, _, _, maxRank = GetSkillLineInfo(i)
        if isHeader then
            group = name
        elseif name then
            out[#out + 1] = { name = name, group = group, rank = rank or 0, max = maxRank or 0 }
        end
    end
    return out
end

local function spellFromLink(link)
    if type(link) ~= "string" then return nil end
    return tonumber(link:match("|Henchant:(%d+)") or link:match("|Hspell:(%d+)") or link:match("enchant:(%d+)"))
end

-- The open profession window's recipes: name, { spellId, ... }. Modern C_TradeSkillUI, else the classic
-- trade skill and craft (Enchanting, Beast Training) windows.
function Capture.OpenRecipes(kind)
    if kind ~= "craft" and C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then
        local ok, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
        if ok and type(ids) == "table" and #ids > 0 then
            local info = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
            local learned = {}
            for _, id in ipairs(ids) do
                local r = C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(id)
                if not r or r.learned ~= false then learned[#learned + 1] = id end
            end
            return info and info.professionName, learned
        end
    end
    local ids = {}
    if kind == "craft" and GetNumCrafts then
        local name = (GetCraftDisplaySkillLine and GetCraftDisplaySkillLine()) or (GetCraftName and GetCraftName())
        for i = 1, GetNumCrafts() do
            local _, _, kindOf = GetCraftInfo(i)
            if kindOf ~= "header" then
                local id = spellFromLink((GetCraftRecipeLink and GetCraftRecipeLink(i)) or (GetCraftItemLink and GetCraftItemLink(i)))
                if id then ids[#ids + 1] = id end
            end
        end
        return name, ids
    end
    if GetNumTradeSkills then
        local name = GetTradeSkillLine and GetTradeSkillLine()
        for i = 1, GetNumTradeSkills() do
            local _, kindOf = GetTradeSkillInfo(i)
            if kindOf ~= "header" then
                local id = spellFromLink(GetTradeSkillRecipeLink and GetTradeSkillRecipeLink(i))
                if id then ids[#ids + 1] = id end
            end
        end
        return name, ids
    end
end

function Capture.Spells()
    local out, seen = {}, {}
    local function add(id) if id and not seen[id] then seen[id] = true; out[#out + 1] = id end end
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemInfo then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local li = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if li and not li.offSpecID then
                for i = li.itemIndexOffset + 1, li.itemIndexOffset + li.numSpellBookItems do
                    local info = C_SpellBook.GetSpellBookItemInfo(i, bank)
                    if info and info.spellID and not info.isOffSpec then add(info.spellID) end
                end
            end
        end
        return out
    end
    if GetNumSpellTabs and GetSpellBookItemInfo then
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, count = GetSpellTabInfo(tab)
            for i = offset + 1, offset + count do
                local kind, id = GetSpellBookItemInfo(i, BOOKTYPE_SPELL or "spell")
                if kind == "SPELL" then add(id) end
            end
        end
    end
    return out
end

-- Talents as the server stores them on Classic 1.60: the active trait config's nodes with points
-- (character_trait_entry: traitNodeId, traitNodeEntryId, rank). Nil on a client without C_Traits.
function Capture.Traits()
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo) then return nil end
    local configId = C_ClassTalents.GetActiveConfigID()
    local info = configId and C_Traits.GetConfigInfo(configId)
    if not info then return nil end
    local out = { configId = configId, treeIds = info.treeIDs or {}, nodes = {} }
    for _, treeId in ipairs(info.treeIDs or {}) do
        for _, nodeId in ipairs(C_Traits.GetTreeNodes(treeId) or {}) do
            local n = C_Traits.GetNodeInfo(configId, nodeId)
            local rank = n and (n.ranksPurchased or (n.activeEntry and n.activeEntry.rank)) or 0
            if rank > 0 then
                local entry = (n.activeEntry and n.activeEntry.entryID) or (n.entryIDs and n.entryIDs[1])
                out.nodes[#out.nodes + 1] = { node = nodeId, entry = entry, rank = rank }
            end
        end
    end
    return out
end

function Capture.Talents()
    local out = {}
    if not (GetNumTalentTabs and GetTalentInfo) then return out end
    for tab = 1, GetNumTalentTabs() do
        local tabName = GetTalentTabInfo and select(1, GetTalentTabInfo(tab))
        for i = 1, (GetNumTalents and GetNumTalents(tab) or 0) do
            local name, _, tier, column, rank, maxRank = GetTalentInfo(tab, i)
            if rank and rank > 0 then
                out[#out + 1] = { tab = tab, tabName = tabName, index = i, tier = tier, column = column,
                                  rank = rank, maxRank = maxRank, name = name }
            end
        end
    end
    return out
end

----------------------------------------------------------------------
-- Reputation, quests, titles
----------------------------------------------------------------------
function Capture.Reputation()
    local out = {}
    if C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetFactionDataByIndex then
        if C_Reputation.ExpandAllFactionHeaders then pcall(C_Reputation.ExpandAllFactionHeaders) end
        for i = 1, C_Reputation.GetNumFactions() do
            local f = C_Reputation.GetFactionDataByIndex(i)
            if f and f.factionID and f.factionID > 0 and not (f.isHeader and not f.isHeaderWithRep) then
                out[#out + 1] = { factionId = f.factionID, name = f.name, standing = f.currentStanding or 0 }
            end
        end
        return out
    end
    if GetNumFactions and GetFactionInfo then
        if ExpandAllFactionHeaders then pcall(ExpandAllFactionHeaders) elseif ExpandFactionHeader then pcall(ExpandFactionHeader, 0) end
        for i = 1, GetNumFactions() do
            local name, _, _, _, _, value, _, _, isHeader, _, hasRep, _, _, factionId = GetFactionInfo(i)
            if factionId and (not isHeader or hasRep) then
                out[#out + 1] = { factionId = factionId, name = name, standing = value or 0 }
            end
        end
    end
    return out
end

function Capture.CompletedQuests()
    local out = {}
    if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
        local ids = C_QuestLog.GetAllCompletedQuestIDs()
        if type(ids) == "table" then
            for _, id in ipairs(ids) do out[#out + 1] = id end
            table.sort(out)
            return out
        end
    end
    if GetQuestsCompleted then
        local t = GetQuestsCompleted()
        for id, done in pairs(t or {}) do if done then out[#out + 1] = id end end
    end
    table.sort(out)
    return out
end

-- "Kobold Candle: 3/8" -> 3, 8
local function counts(text)
    local have, need = tostring(text or ""):match("(%d+)%s*/%s*(%d+)")
    return tonumber(have), tonumber(need)
end

function Capture.QuestLog()
    local out = {}
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        for i = 1, C_QuestLog.GetNumQuestLogEntries() do
            local q = C_QuestLog.GetInfo(i)
            if q and not q.isHeader and q.questID and q.questID > 0 then
                local entry = { id = q.questID, title = q.title, level = q.level,
                                complete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(q.questID) or false,
                                objectives = {} }
                for _, o in ipairs(C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(q.questID) or {}) do
                    entry.objectives[#entry.objectives + 1] = { text = o.text, type = o.type, finished = o.finished,
                                                                have = o.numFulfilled, need = o.numRequired }
                end
                out[#out + 1] = entry
            end
        end
        return out
    end
    if GetNumQuestLogEntries and GetQuestLogTitle then
        if ExpandQuestHeader then pcall(ExpandQuestHeader, 0) end
        for i = 1, GetNumQuestLogEntries() do
            local title, level, _, isHeader, _, isComplete, _, questId = GetQuestLogTitle(i)
            if not isHeader and questId then
                local entry = { id = questId, title = title, level = level, complete = isComplete == 1, objectives = {} }
                for j = 1, (GetNumQuestLeaderBoards and GetNumQuestLeaderBoards(i) or 0) do
                    local text, kind, finished = GetQuestLogLeaderBoard(j, i)
                    local have, need = counts(text)
                    entry.objectives[#entry.objectives + 1] = { text = text, type = kind, finished = finished and true or false,
                                                                have = have, need = need }
                end
                out[#out + 1] = entry
            end
        end
    end
    return out
end

function Capture.Titles()
    local out = { known = {} }
    if GetNumTitles and IsTitleKnown then
        for i = 1, GetNumTitles() do
            if IsTitleKnown(i) then out.known[#out.known + 1] = i end
        end
    end
    if GetCurrentTitle then out.current = GetCurrentTitle() end
    return out
end

----------------------------------------------------------------------
-- Client-side things (restored by Passport itself on the new server, not by the importer)
----------------------------------------------------------------------
function Capture.Macros()
    local out = { account = {}, character = {} }
    if not (GetNumMacros and GetMacroInfo) then return out end
    local accountMax = MAX_ACCOUNT_MACROS or 120
    local numAccount, numChar = GetNumMacros()
    for i = 1, numAccount or 0 do
        local name, icon, body = GetMacroInfo(i)
        if name then out.account[#out.account + 1] = { name = name, icon = icon, body = body } end
    end
    for i = accountMax + 1, accountMax + (numChar or 0) do
        local name, icon, body = GetMacroInfo(i)
        if name then out.character[#out.character + 1] = { name = name, icon = icon, body = body } end
    end
    return out
end

function Capture.Actions()
    local out = {}
    if not GetActionInfo then return out end
    for slot = 1, 120 do
        local kind, id, sub = GetActionInfo(slot)
        if kind then out[tostring(slot)] = { type = kind, id = id, sub = sub } end
    end
    return out
end

----------------------------------------------------------------------
-- The whole character
----------------------------------------------------------------------
function Capture.Character()
    local _, classFile, classId = UnitClass("player")
    local _, raceFile, raceId = UnitRace("player")
    local guid = UnitGUID and UnitGUID("player")
    local c = {
        name = UnitName("player"), realm = GetRealmName and GetRealmName(), guid = guid,
        level = UnitLevel("player"), class = classFile, classId = classId, race = raceFile, raceId = raceId,
        sex = UnitSex("player"), faction = UnitFactionGroup and UnitFactionGroup("player"),
        xp = UnitXP and UnitXP("player"), xpMax = UnitXPMax and UnitXPMax("player"),
        rested = GetXPExhaustion and GetXPExhaustion() or 0,
    }
    return c
end

function Capture.Position()
    local pos = {}
    if UnitPosition then
        local y, x, z, instance = UnitPosition("player")
        pos.x, pos.y, pos.z, pos.map = x, y, z, instance
    end
    pos.facing = GetPlayerFacing and GetPlayerFacing()
    pos.zone = GetRealZoneText and GetRealZoneText()
    pos.bind = GetBindLocation and GetBindLocation()
    return pos
end

-- Read everything the client shows right now into the snapshot.
function Capture:Now()
    local snap = P:Snapshot()
    local build = {}
    if GetBuildInfo then build.version, build.build, build.date, build.interface = GetBuildInfo() end
    snap.build = build
    snap.character = Capture.Character()
    snap.money = GetMoney and GetMoney() or 0
    snap.position = Capture.Position()
    snap.equipped = Capture.Equipped()
    snap.bags = Capture.Bags()
    snap.skills = Capture.Skills()
    snap.spells = Capture.Spells()
    snap.talents = Capture.Talents()
    snap.traits = Capture.Traits()
    snap.reputation = Capture.Reputation()
    snap.quests = { completed = Capture.CompletedQuests(), log = Capture.QuestLog() }
    snap.titles = Capture.Titles()
    snap.macros = Capture.Macros()
    snap.actions = Capture.Actions()
    if UnitExists and UnitExists("pet") then
        snap.pet = { name = UnitName("pet"), family = UnitCreatureFamily and UnitCreatureFamily("pet"), level = UnitLevel("pet") }
    else
        snap.pet = nil
    end
    snap.capturedAt = now()
    P:Changed()
    return snap
end

-- What goes into a code: the snapshot plus the format's header fields.
function Capture:Export()
    local snap = self:Now()
    local data = {}
    for k, v in pairs(snap) do data[k] = v end
    data.format = P.FORMAT
    data.addon = "Passport " .. P.VERSION
    data.exportedAt = now()
    return data
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local bankOpen = false
local function saveBank()
    if not bankOpen then return end
    P:Snapshot().bank = Capture.Bank()
    P:Changed()
end

P:On("BANKFRAME_OPENED", function() bankOpen = true; saveBank() end)
P:On("BANKFRAME_CLOSED", function() bankOpen = false end)
P:On("PLAYERBANKSLOTS_CHANGED", saveBank)
P:On("BAG_UPDATE_DELAYED", saveBank)

P:On("MAIL_INBOX_UPDATE", function()
    P:Snapshot().mail = Capture.Mail()
    P:Changed()
end)

local function saveRecipes(kind)
    local name, ids = Capture.OpenRecipes(kind)
    if not name or not ids or #ids == 0 then return end
    local snap = P:Snapshot()
    snap.recipes = snap.recipes or {}
    snap.recipes[name] = { capturedAt = now(), ids = ids }
    P:Changed()
end
for _, ev in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE" }) do
    P:On(ev, function() saveRecipes("trade") end)
end
for _, ev in ipairs({ "CRAFT_SHOW", "CRAFT_UPDATE" }) do
    P:On(ev, function() saveRecipes("craft") end)
end

P:On("TIME_PLAYED_MSG", function(_, total, level)
    P:Snapshot().played = { total = total, level = level }
    P:Changed()
end)
