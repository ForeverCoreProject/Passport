----------------------------------------------------------------------
-- Passport - the code.
--
--   PASSPORT:<format>:<adler32 of the JSON, 8 hex digits>:<payload>
--
-- payload = LibDeflate:EncodeForPrint(raw DEFLATE of the JSON). EncodeForPrint packs bytes little-endian into
-- 6-bit groups over the alphabet a-z A-Z 0-9 ( ). The code is broken into lines of 64 for pasting; whitespace
-- anywhere is ignored when reading it. The checksum catches a code cut short or garbled in copying; it does not
-- stop someone editing a code on purpose, which is why a GM reviews every transfer. docs/FORMAT.md has the JSON.
----------------------------------------------------------------------
local P = Passport
local Codec = {}
P.Codec = Codec

local function deflate()
    return LibStub and LibStub("LibDeflate", true) or _G.LibDeflate
end

local LINE = 64

function Codec.Encode(data)
    local LD = deflate()
    local json = PassportJson.Encode(data)
    local payload = LD:EncodeForPrint(LD:CompressDeflate(json, { level = 9 }))
    local lines = {}
    for i = 1, #payload, LINE do lines[#lines + 1] = payload:sub(i, i + LINE - 1) end
    local head = string.format("PASSPORT:%d:%08x:", P.FORMAT, LD:Adler32(json))
    return head .. "\n" .. table.concat(lines, "\n"), json
end

-- Returns the data, or nil and why.
function Codec.Decode(code)
    local LD = deflate()
    code = tostring(code or ""):gsub("%s+", "")
    local fmt, sum, payload = code:match("^PASSPORT:(%d+):(%x%x%x%x%x%x%x%x):(.+)$")
    if not fmt then return nil, "This isn't a Passport code." end
    if tonumber(fmt) ~= P.FORMAT then return nil, "This code is from a different Passport version (" .. fmt .. ")." end
    local raw = LD:DecodeForPrint(payload)
    local json = raw and LD:DecompressDeflate(raw)
    if not json then return nil, "The code is damaged (it may have been cut short when copying)." end
    if string.format("%08x", LD:Adler32(json)) ~= sum:lower() then
        return nil, "The code doesn't match its checksum (it was changed or cut short)."
    end
    local ok, data = pcall(PassportJson.Decode, json)
    if not ok then return nil, "The code's contents can't be read." end
    return data
end
