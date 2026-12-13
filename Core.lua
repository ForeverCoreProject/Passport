----------------------------------------------------------------------
-- Passport - namespace, events, saved data, slash command.
--
-- PassportDB[realm][name] holds the last snapshot of each character. Most of it is read fresh whenever the
-- window opens or a code is made; the parts the game only shows at a place (the bank, the mailbox, a
-- profession's recipe list) are read when you are there and kept, with when they were read.
----------------------------------------------------------------------
Passport = Passport or {}
local P = Passport

P.VERSION = "0.0.0-dev"
P.FORMAT = 1

local frame = CreateFrame("Frame")
local handlers = {}
P.frame = frame

-- Listen for an event. Capture names both the modern and the classic spelling of some events, and a client
-- raises an error for one it does not have (WoW: Forever has no TRADE_SKILL_UPDATE), so an unknown event is
-- skipped: returns false, and fn is never called.
function P:On(event, fn)
    if not handlers[event] then
        if not pcall(frame.RegisterEvent, frame, event) then return false end
        handlers[event] = {}
    end
    table.insert(handlers[event], fn)
    return true
end

frame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event] or {}) do
        local ok, err = pcall(fn, event, ...)
        if not ok and geterrorhandler then geterrorhandler()(err) end
    end
end)

function P:Print(msg)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffPassport|r: " .. tostring(msg)) end
end

function P:After(sec, fn)
    if C_Timer and C_Timer.After then return C_Timer.After(sec, fn) end
    fn()
end

-- This character's saved snapshot (created on first use).
function P:Snapshot()
    PassportDB = PassportDB or {}
    local realm = (GetRealmName and GetRealmName()) or "?"
    local name = UnitName("player") or "?"
    PassportDB[realm] = PassportDB[realm] or {}
    PassportDB[realm][name] = PassportDB[realm][name] or {}
    return PassportDB[realm][name]
end

-- Listeners for "the snapshot changed", so the window can redraw.
P.changed = {}
function P:Changed()
    for _, fn in ipairs(self.changed) do pcall(fn) end
end

SLASH_PASSPORT1 = "/passport"
SlashCmdList.PASSPORT = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "code" then
        P.UI:Open()
        P.UI:MakeCode()
    else
        P.UI:Toggle()
    end
end
