----------------------------------------------------------------------
-- Passport - the window: what is captured so far, what still needs a visit, and the code.
----------------------------------------------------------------------
local P = Passport
local UI = {}
P.UI = UI

local W, H = 460, 520
local f

local GREEN, AMBER, GREY = "|cff40d060", "|cffffb040", "|cff9a9a9a"

-- Profession and secondary-skill groups as the skills list names them on this client (enUS and the
-- Forever client's other Latin locales fall back to "every group but weapons, armor, languages, class").
local PROF_GROUPS = { ["Professions"] = true, ["Secondary Skills"] = true, ["Profissões"] = true, ["Habilidades secundárias"] = true }

local function professions(snap)
    local out = {}
    for _, s in ipairs(snap.skills or {}) do
        if PROF_GROUPS[s.group or ""] then out[#out + 1] = s.name end
    end
    return out
end

local function ago(t)
    if not t or not time then return "" end
    local d = time() - t
    if d < 120 then return "just now" end
    if d < 7200 then return math.floor(d / 60) .. " min ago" end
    if d < 172800 then return math.floor(d / 3600) .. " h ago" end
    return math.floor(d / 86400) .. " days ago"
end

local function count(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

-- The checklist rows for a snapshot: { text, done }.
function UI.Checklist(snap)
    local rows = {}
    local function add(done, text) rows[#rows + 1] = { done = done, text = text } end
    local bagItems = 0
    for _, bag in pairs(snap.bags or {}) do bagItems = bagItems + count(bag.slots) end
    add(snap.character ~= nil, string.format("Character, gear and bags (%d items)", count(snap.equipped) + bagItems))
    add(snap.money ~= nil, "Gold")
    if snap.bank then
        local n = 0
        for _, bag in pairs(snap.bank.bags or {}) do n = n + count(bag.slots) end
        add(true, string.format("Bank (%d items, read %s)", n, ago(snap.bank.capturedAt)))
    else
        add(false, "Bank: talk to a banker once so Passport can read it")
    end
    if snap.mail then
        add(true, string.format("Mailbox (%d letters, read %s)", #(snap.mail.letters or {}), ago(snap.mail.capturedAt)))
    else
        add(false, "Mailbox (optional): open your mailbox if items are waiting there")
    end
    for _, prof in ipairs(professions(snap)) do
        local r = snap.recipes and snap.recipes[prof]
        if r then
            add(true, string.format("%s recipes (%d)", prof, #r.ids))
        else
            add(false, string.format("%s recipes: open your %s window once", prof, prof))
        end
    end
    local q = snap.quests or {}
    add(snap.quests ~= nil, string.format("Quests (%d completed, %d in your log)", #(q.completed or {}), #(q.log or {})))
    add(snap.reputation ~= nil, string.format("Reputation (%d factions)", #(snap.reputation or {})))
    add(snap.spells ~= nil, string.format("Spells (%d) and talents (%d)", #(snap.spells or {}), #(snap.talents or {})))
    add(snap.macros ~= nil, "Macros and action bars")
    return rows
end

local function build()
    f = CreateFrame("Frame", "PassportFrame", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(W, H)
    f:SetPoint("CENTER")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    f:Hide()
    tinsert(UISpecialFrames, "PassportFrame")
    if type(f.TitleText) == "table" then f.TitleText:SetText("Passport") end   -- the template's title, when it has one

    local intro = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    intro:SetPoint("TOPLEFT", 16, -34)
    intro:SetPoint("RIGHT", -16, 0)
    intro:SetJustifyH("LEFT")
    intro:SetText("Passport saves your character as a code. Give the code to a game master on the server you're moving to.")

    f.rows = {}
    for i = 1, 16 do
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", 20, -70 - (i - 1) * 16)
        fs:SetPoint("RIGHT", -16, 0)
        fs:SetJustifyH("LEFT")
        f.rows[i] = fs
    end

    local make = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    make:SetSize(150, 24)
    make:SetPoint("BOTTOMLEFT", 16, 196)
    make:SetText("Create my code")
    make:SetScript("OnClick", function() UI:MakeCode() end)

    f.size = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.size:SetPoint("LEFT", make, "RIGHT", 10, 0)
    f.size:SetPoint("RIGHT", -16, 0)
    f.size:SetJustifyH("LEFT")

    local scroll = CreateFrame("ScrollFrame", "PassportCodeScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -(H - 186))
    scroll:SetPoint("BOTTOMRIGHT", -34, 36)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetMaxLetters(0)
    box:SetFontObject(ChatFontNormal)
    box:SetWidth(W - 60)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    -- The code is for copying, not editing: typing puts it back.
    box:SetScript("OnTextChanged", function(self, user)
        if user and f.code then self:SetText(f.code); self:HighlightText() end
    end)
    scroll:SetScrollChild(box)
    f.box = box

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", 16, 16)
    hint:SetPoint("RIGHT", -16, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText("The code is selected: press Ctrl+C (Cmd+C on a Mac) to copy it.")
    f.hint = hint
    hint:Hide()

    table.insert(P.changed, function() if f:IsShown() then UI:Paint() end end)
end

function UI:Paint()
    local snap = P:Snapshot()
    local rows = UI.Checklist(snap)
    for i, fs in ipairs(f.rows) do
        local r = rows[i]
        if r then
            fs:SetText((r.done and (GREEN .. "+ ") or (AMBER .. "- ")) .. r.text .. "|r")
            fs:Show()
        else
            fs:Hide()
        end
    end
end

function UI:Open()
    if not f then build() end
    P.Capture:Now()
    if RequestTimePlayed and not UI.askedPlayed then
        UI.askedPlayed = true
        RequestTimePlayed()
    end
    f:Show()
    self:Paint()
end

function UI:Toggle()
    if f and f:IsShown() then f:Hide() else self:Open() end
end

function UI:MakeCode()
    if not f then build() end
    local code, json = P.Codec.Encode(P.Capture:Export())
    f.code = code
    f.box:SetText(code)
    f.box:SetFocus()
    f.box:HighlightText()
    f.hint:Show()
    f.size:SetText(string.format("%d characters (%s of data)", #code, #json > 1024 and (math.floor(#json / 1024) .. " KB") or (#json .. " bytes")))
    self:Paint()
    return code
end
