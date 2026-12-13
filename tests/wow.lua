-- A stand-in WoW client for headless tests: one character, Thrall, with gear, bags, a bank, mail, two
-- professions, quests, reputation, spells, talents, macros and action bars. `modern` (the default) gives the
-- WoW: Forever client's C_* APIs; `classic` removes them so every fallback runs instead.
local M = { events = {}, frames = {}, timers = {} }
-- Events the client does not have; registering one raises, as the real client does. WoW: Forever lacks this one.
M.unknown = { TRADE_SKILL_UPDATE = true }

unpack = unpack or table.unpack
tinsert = table.insert
strmatch = string.match
local frameMT = {}
frameMT.__index = function(t, k)
    if k == "SetScript" then return function(self, n, fn) self.__s[n] = fn end end
    if k == "RegisterEvent" then return function(self, e)
        if M.unknown[e] then error('Frame:RegisterEvent(): Attempt to register unknown event "' .. e .. '"') end
        M.events[e] = M.events[e] or {}; table.insert(M.events[e], self)
    end end
    if k == "IsShown" then return function(self) return self.__shown end end
    if k == "Show" then return function(self) self.__shown = true end end
    if k == "Hide" then return function(self) self.__shown = false end end
    if k == "SetText" then return function(self, v) self.__text = v end end
    if k == "GetText" then return function(self) return self.__text end end
    if k == "CreateFontString" then return function() return M.frame() end end
    if type(k) == "string" and k:match("^%u") then return function() end end
end
function M.frame()
    local f = setmetatable({ __s = {}, __shown = false }, frameMT)
    table.insert(M.frames, f)
    return f
end
function CreateFrame(_, name) local f = M.frame(); if name then _G[name] = f end; return f end
UIParent = M.frame()
UISpecialFrames, SlashCmdList = {}, {}
ChatFontNormal = {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
function geterrorhandler() return function(e) error(e, 0) end end
function time() return 1765540000 end
C_Timer = { After = function(_, fn) fn() end }

function M.fire(event, ...)
    for _, f in ipairs(M.events[event] or {}) do
        if f.__s.OnEvent then f.__s.OnEvent(f, event, ...) end
    end
end

local function link(id, name, q) return string.format("|cff%s|Hitem:%d:0:0:0:0:0:0:0:60:0:0:0|h[%s]|h|r", q or "a335ee", id, name) end
M.link = link

-- Thrall's things -----------------------------------------------------------
local equipped = { [1] = link(16963, "Helm of Wrath"), [5] = link(16966, "Breastplate of Wrath"),
                   [16] = link(19019, "Thunderfury, Blessed Blade of the Windseeker", "ff8000"), [0] = link(19316, "Ice Threaded Arrow", "ffffff"),
                   [20] = link(14156, "Bottomless Bag"), [21] = link(4500, "Traveler's Backpack") }
local containers = {
    [0] = { size = 16, items = { [1] = { link(6948, "Hearthstone", "ffffff"), 1 }, [2] = { link(13446, "Major Healing Potion", "ffffff"), 5 } } },
    [1] = { size = 18, items = { [3] = { link(12360, "Arcanite Bar", "1eff00"), 20 } } },
    [2] = { size = 16, items = {} },
    [3] = { size = 0, items = {} }, [4] = { size = 0, items = {} },
    [-2] = { size = 4, items = { [1] = { link(5396, "Key to Searing Gorge", "ffffff"), 1 } } },
    [-1] = { size = 24, items = { [1] = { link(18564, "Bindings of the Windseeker", "ff8000"), 1 } } },
    [5] = { size = 14, items = { [2] = { link(7076, "Essence of Earth", "1eff00"), 10 } } },
    -- Newer clients' bank tabs (Enum.BagIndex.CharacterBankTab_N); tab 2 bought but empty, tab 3 not bought.
    [6] = { size = 98, items = { [5] = { link(12811, "Righteous Orb", "1eff00"), 3 } } },
    [7] = { size = 98, items = {} },
    [8] = { size = 0, items = {} },
}
-- Every slot of bag 2 full: a full bag must still encode as an object keyed by slot.
for s = 1, 16 do containers[2].items[s] = { link(2589, "Linen Cloth", "ffffff"), 20 } end
local invOfBag = { [1] = 20, [2] = 21, [3] = 22, [4] = 23, [5] = 67 }
equipped[67] = link(14155, "Mooncloth Bag")

GetInventoryItemLink = function(_, slot) return equipped[slot] end
GetInventoryItemCount = function(_, slot) return slot == 0 and 200 or 1 end
NUM_BAG_SLOTS, NUM_BANKBAGSLOTS, BANK_CONTAINER, KEYRING_CONTAINER = 4, 1, -1, -2

UnitName = function(u) if u == "player" then return "Thrall" elseif u == "pet" then return "Wolfie" end end
UnitClass = function() return "Shaman", "SHAMAN", 7 end
UnitRace = function() return "Orc", "Orc", 2 end
UnitGUID = function() return "Player-70-00000042" end
UnitLevel = function(u) return u == "pet" and 58 or 60 end
UnitSex = function() return 2 end
UnitFactionGroup = function() return "Horde" end
UnitXP, UnitXPMax = function() return 0 end, function() return 1 end
UnitExists = function(u) return u == "pet" end
UnitCreatureFamily = function() return "Wolf" end
UnitPosition = function() return 1648.0, -4409.9, 28.25, 1 end
GetXPExhaustion = function() return nil end
GetRealmName = function() return "Forever" end
GetMoney = function() return 12345678 end
GetBuildInfo = function() return "1.60.1", "71346", "Dec 1 2026", 16001 end
GetRealZoneText = function() return "Orgrimmar" end
GetBindLocation = function() return "Orgrimmar" end
GetPlayerFacing = function() return 1.5 end
RequestTimePlayed = function() end

local skillLines = {
    { "Professions", true }, { "Mining", false, 300, 300 }, { "Blacksmithing", false, 300, 300 },
    { "Secondary Skills", true }, { "First Aid", false, 225, 225 },
    { "Weapon Skills", true }, { "Swords", false, 300, 300 },
}
GetNumSkillLines = function() return #skillLines end
GetSkillLineInfo = function(i) local s = skillLines[i]; return s[1], s[2], true, s[3], 0, 0, s[4] end
ExpandSkillHeader = function() end

GetNumTalentTabs = function() return 2 end
GetTalentTabInfo = function(t) return ({ "Elemental", "Enhancement" })[t] end
GetNumTalents = function() return 2 end
GetTalentInfo = function(t, i) if t == 2 and i == 1 then return "Ancestral Knowledge", "", 1, 2, 5, 5 end return "Other", "", 1, 1, 0, 5 end

GetNumTitles = function() return 3 end
IsTitleKnown = function(i) return i == 2 end
GetCurrentTitle = function() return 2 end
GetNumMacros = function() return 1, 1 end
MAX_ACCOUNT_MACROS = 120
GetMacroInfo = function(i) if i == 1 then return "Heal", 136052, "/cast Healing Wave" end if i == 121 then return "Wolf", 136095, '/cast Ghost Wolf\n/say "Ride!"' end end
GetActionInfo = function(slot) if slot == 1 then return "spell", 403 end if slot == 12 then return "macro", 121 end end

-- Modern APIs (the Forever client) ------------------------------------------------
function M.modern()
    Enum = { BagIndex = { CharacterBankTab_1 = 6, CharacterBankTab_2 = 7, CharacterBankTab_3 = 8 } }
    C_ClassTalents = { GetActiveConfigID = function() return 7001 end }
    C_Traits = {
        GetConfigInfo = function(id) if id == 7001 then return { ID = 7001, treeIDs = { 380 } } end end,
        GetTreeNodes = function() return { 90001, 90002, 90003 } end,
        GetNodeInfo = function(_, node)
            if node == 90001 then return { ID = node, ranksPurchased = 5, activeEntry = { entryID = 91001, rank = 5 }, entryIDs = { 91001 } } end
            if node == 90002 then return { ID = node, ranksPurchased = 1, entryIDs = { 91002, 91003 }, activeEntry = { entryID = 91003, rank = 1 } } end
            return { ID = node, ranksPurchased = 0, entryIDs = { 91004 } }
        end,
    }
    C_Container = {
        GetContainerNumSlots = function(b) return containers[b] and containers[b].size or 0 end,
        GetContainerItemInfo = function(b, s)
            local it = containers[b] and containers[b].items[s]
            if it then return { hyperlink = it[1], stackCount = it[2] } end
        end,
        ContainerIDToInventoryID = function(b) local inv = invOfBag[b]; if not inv then error("bad bag") end; return inv end,
    }
    C_QuestLog = {
        GetAllCompletedQuestIDs = function() return { 7, 33, 5 } end,
        GetNumQuestLogEntries = function() return 2 end,
        GetInfo = function(i)
            if i == 1 then return { isHeader = true, title = "Durotar" } end
            return { questID = 840, title = "Conscript of the Horde", level = 10, isHeader = false }
        end,
        IsComplete = function() return false end,
        GetQuestObjectives = function() return { { text = "Kolkar Bloodcharger slain: 3/7", type = "monster", finished = false, numFulfilled = 3, numRequired = 7 } } end,
    }
    C_Reputation = {
        ExpandAllFactionHeaders = function() end,
        GetNumFactions = function() return 3 end,
        GetFactionDataByIndex = function(i)
            if i == 1 then return { isHeader = true, name = "Horde", factionID = 67 } end
            if i == 2 then return { factionID = 76, name = "Orgrimmar", currentStanding = 42999 } end
            return { factionID = 530, name = "Darkspear Trolls", currentStanding = 3000 }
        end,
    }
    C_SpellBook = {
        GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 2 } end,
        GetSpellBookItemInfo = function(i) return { spellID = ({ 403, 2645 })[i], itemType = 1 } end,
    }
    C_TradeSkillUI = {
        GetAllRecipeIDs = function() return { 16728, 16729, 99999 } end,
        GetBaseProfessionInfo = function() return { professionName = "Blacksmithing" } end,
        GetRecipeInfo = function(id) return { learned = id ~= 99999 } end,
    }
end

-- Classic APIs only (no C_* namespaces) ------------------------------------------------
function M.classic()
    C_Container, C_QuestLog, C_Reputation, C_SpellBook, C_TradeSkillUI = nil, nil, nil, nil, nil
    Enum, C_ClassTalents, C_Traits = nil, nil, nil
    GetContainerNumSlots = function(b) return containers[b] and containers[b].size or 0 end
    GetContainerItemInfo = function(b, s)
        local it = containers[b] and containers[b].items[s]
        if it then return "tex", it[2], false, 4, false, false, it[1] end
    end
    ContainerIDToInventoryID = function(b) local inv = invOfBag[b]; if not inv then error("bad bag") end; return inv end
    GetQuestsCompleted = function() return { [7] = true, [33] = true, [5] = true } end
    GetNumQuestLogEntries = function() return 2 end
    GetQuestLogTitle = function(i)
        if i == 1 then return "Durotar", 0, nil, true end
        return "Conscript of the Horde", 10, nil, false, false, nil, 0, 840
    end
    GetNumQuestLeaderBoards = function() return 1 end
    GetQuestLogLeaderBoard = function() return "Kolkar Bloodcharger slain: 3/7", "monster", false end
    GetNumFactions = function() return 3 end
    GetFactionInfo = function(i)
        if i == 1 then return "Horde", "", 0, 0, 0, 0, false, false, true, false, false, false, false, 67 end
        if i == 2 then return "Orgrimmar", "", 8, 42000, 43000, 42999, false, false, false, false, false, false, false, 76 end
        return "Darkspear Trolls", "", 5, 3000, 9000, 3000, false, false, false, false, false, false, false, 530
    end
    GetNumSpellTabs = function() return 1 end
    GetSpellTabInfo = function() return "General", "", 0, 2 end
    BOOKTYPE_SPELL = "spell"
    GetSpellBookItemInfo = function(i) return "SPELL", ({ 403, 2645 })[i] end
    GetNumTradeSkills = function() return 2 end
    GetTradeSkillLine = function() return "Blacksmithing" end
    GetTradeSkillInfo = function(i) return i == 1 and "Weapons" or "Arcanite Reaper", i == 1 and "header" or "optimal" end
    GetTradeSkillRecipeLink = function() return "|cffffd000|Henchant:16994|h[Arcanite Reaper]|h|r" end
    GetNumCrafts = function() return 1 end
    GetCraftDisplaySkillLine = function() return "Enchanting" end
    GetCraftInfo = function() return "Enchant Weapon - Crusader", "", "optimal" end
    GetCraftRecipeLink = function() return "|cffffd000|Henchant:20034|h[Enchant Weapon - Crusader]|h|r" end
end

-- Mail and bank -------------------------------------------------------------------
GetInboxNumItems = function() return 1 end
GetInboxHeaderInfo = function() return nil, nil, "Auctionhouse", "Auction won: Black Lotus", 0, 0, 29, 1 end
GetInboxItemLink = function(_, a) if a == 1 then return link(13468, "Black Lotus", "1eff00") end end
GetInboxItem = function() return "Black Lotus", 13468, "tex", 1 end
GetNumBankSlots = function() return 1 end
ATTACHMENTS_MAX_RECEIVE = 16

function M.load(root)
    local toc = io.open(root .. "/Passport.toc"):read("*a")
    for line in toc:gmatch("[^\n]+") do
        if not line:match("^%s*#") and line:match("%.lua%s*$") then
            assert(loadfile(root .. "/" .. line:gsub("\\", "/"):gsub("%s+$", "")))("Passport", {})
        end
    end
end

return M
