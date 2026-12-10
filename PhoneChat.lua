-- PhoneChat: hides the game's chat windows and shows chat as a smartphone that buzzes.
-- The game's chat frames keep running on a hidden parent. Whatever opens their edit box
-- (Enter, /, R, a name click) hands the typing to the phone's reply box instead, which
-- sends chat and runs slash commands. Secure ones (/cast, /target) only the game's box
-- or a macro can run, so the phone says so.

BINDING_HEADER_PHONECHAT = "PhoneChat"
BINDING_NAME_PHONECHAT_TOGGLE = "Open / close the phone"
BINDING_NAME_PHONECHAT_POLESTAR = "Open Polestar on the phone"

local Send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
local getLastTell = ChatEdit_GetLastTellTarget or (ChatFrameUtil and ChatFrameUtil.GetLastTellTarget)
-- While the game blocks addon chat (some fights), only its own chat box can send.
local function locked()
    return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() or false
end
local getFilters = ChatFrame_GetMessageEventFilters or (ChatFrameUtil and ChatFrameUtil.GetMessageEventFilters)
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

-- Phone geometry before the size setting scales it.
local W, H = 262, 540
local SW, SH = W - 20, H - 20 -- screen
local SR = 32 -- screen corner radius (the phone model's)
local LIST_W, LIST_TOP = SW - 20, 74
local ROW = 38
local MAX_ITEMS = 100
local KEEP, KEEP_CONVS, SENT_MAX, CONV_ROW = 50, 30, 20, 54

local WALLPAPERS = {
    { top = { 0.20, 0.14, 0.45 }, bottom = { 0.04, 0.05, 0.14 } }, -- night
    { top = { 0.05, 0.40, 0.62 }, bottom = { 0.02, 0.08, 0.20 } }, -- ocean
    { top = { 0.90, 0.42, 0.32 }, bottom = { 0.28, 0.08, 0.32 } }, -- sunset
    { top = { 0.12, 0.50, 0.34 }, bottom = { 0.03, 0.12, 0.10 } }, -- forest
    { top = { 0.32, 0.32, 0.36 }, bottom = { 0.07, 0.07, 0.08 } }, -- graphite
    { top = { 0.85, 0.45, 0.65 }, bottom = { 0.30, 0.10, 0.32 } }, -- rose
    { top = { 0.66, 0.85, 0.98 }, bottom = { 0.14, 0.36, 0.70 } }, -- sky
    { top = { 0.20, 0.28, 0.12 }, bottom = { 0.02, 0.03, 0.02 } }, -- murk (Blight)
    { top = { 0.30, 0.18, 0.55 }, bottom = { 0.05, 0.03, 0.16 } }, -- night violet (Moonwell)
    { top = { 0.20, 0.35, 0.85 }, bottom = { 0.04, 0.08, 0.28 } }, -- royal blue (Lionheart)
    { top = { 0.10, 0.55, 0.55 }, bottom = { 0.02, 0.14, 0.16 } }, -- teal (Cogwork)
    { top = { 0.95, 0.45, 0.10 }, bottom = { 0.15, 0.05, 0.03 } }, -- forge (Anvil)
    { top = { 0.60, 0.05, 0.05 }, bottom = { 0.06, 0.01, 0.01 } }, -- blood (Warcry)
    { top = { 0.95, 0.70, 0.25 }, bottom = { 0.30, 0.16, 0.06 } }, -- plains amber (Totem)
    { top = { 0.08, 0.50, 0.45 }, bottom = { 0.02, 0.12, 0.14 } }, -- jungle teal (Voodoo)
}
local ACCENTS = {
    { color = { 0.04, 0.52, 1.00 } }, { color = { 0.20, 0.78, 0.35 } }, { color = { 0.69, 0.32, 0.87 } },
    { color = { 1.00, 0.58, 0.00 } }, { color = { 1.00, 0.22, 0.37 } }, { color = { 0.19, 0.69, 0.78 } },
    { color = { 0.30, 0.75, 1.00 } }, -- sky
    { color = { 0.55, 0.80, 0.15 } }, -- plague green (Blight)
    { color = { 0.78, 0.68, 1.00 } }, -- moonlight lavender (Moonwell)
    { color = { 1.00, 0.82, 0.25 } }, -- gold (Lionheart)
    { color = { 0.85, 0.65, 0.25 } }, -- brass (Cogwork)
    { color = { 0.80, 0.50, 0.22 } }, -- bronze (Anvil)
    { color = { 0.85, 0.12, 0.12 } }, -- Horde red (Warcry)
    { color = { 0.15, 0.78, 0.72 } }, -- turquoise (Totem)
    { color = { 0.62, 0.30, 0.85 } }, -- voodoo purple (Voodoo)
}
-- Buzz sounds; only those this client has are offered.
local SOUNDS = { { "Whisper", "TELL_MESSAGE" }, { "Ping", "MAP_PING" }, { "Invite", "IG_PLAYER_INVITE" },
    { "Ready check", "READY_CHECK" }, { "Raid warning", "RAID_WARNING" }, { "Click", "IG_MAINMENU_OPTION_CHECKBOX_ON" } }
local DEFAULTS = { model = "modern", scale = 1, font = 13, wallpaper = 1, accent = 1, sound = 1, preview = 5, locked = false, alertName = true, keywords = "", hideWords = "", spamFilter = true, slide = false, lockSize = false, wallPic = "none", wallClassColor = false }

-- dock = position in the home screen dock; the rest go in the grid.
-- icon = a white glyph in PhoneChat\icons (drawn by tools\make_icons.js) over the app's colour.
local BUILTIN = {
    { key = "Messages", letter = "M", icon = "bubble", color = { 0.20, 0.78, 0.35 }, buzz = true, sound = true, dock = 1, threads = true },
    { key = "Guild", letter = "G", icon = "banner", color = { 0.35, 0.34, 0.84 }, buzz = true, dock = 2 },
    { key = "Party", letter = "P", icon = "people", color = { 0.04, 0.52, 1.00 }, buzz = true, dock = 3 },
    { key = "Nearby", letter = "N", icon = "pin", color = { 1.00, 0.62, 0.04 } },
    { key = "Quests", letter = "Q", icon = "quest", color = { 0.98, 0.72, 0.10 }, buzz = true, sound = true, readonly = true, quests = true },
    { key = "Integrations", letter = "I", icon = "plug", color = { 0.19, 0.67, 0.89 }, readonly = true, integrations = true },
    { key = "Notifications", letter = "!", icon = "bell", color = { 1.00, 0.23, 0.19 }, readonly = true },
    { key = "Settings", letter = "S", icon = "gear", color = { 0.56, 0.56, 0.60 }, settings = true, dock = 4 },
}
-- Channel glyph and colour by name ("Trade (Services)"), then by first word ("General - Elwynn Forest").
local CHANNELS = {
    general = { "hash", { 0.10, 0.66, 0.62 } },
    trade = { "bag", { 0.90, 0.66, 0.08 } },
    ["trade (services)"] = { "hammer", { 0.78, 0.42, 0.20 } },
    localdefense = { "shield", { 0.80, 0.22, 0.26 } },
    lookingforgroup = { "glass", { 0.60, 0.40, 0.90 } },
    world = { "globe", { 0.15, 0.55, 0.95 } },
}
local CHANNEL_OTHER = { "hash", { 0.60, 0.40, 0.90 } }

-- Chat type (event minus "CHAT_MSG_") -> app. Channels get one app each, made on first message.
local ROUTE = {
    WHISPER = "Messages", WHISPER_INFORM = "Messages", BN_WHISPER = "Messages", BN_WHISPER_INFORM = "Messages",
    GUILD = "Guild", OFFICER = "Guild", GUILD_ACHIEVEMENT = "Guild",
    PARTY = "Party", PARTY_LEADER = "Party", RAID = "Party", RAID_LEADER = "Party", RAID_WARNING = "Party",
    INSTANCE_CHAT = "Party", INSTANCE_CHAT_LEADER = "Party",
    SAY = "Nearby", YELL = "Nearby", EMOTE = "Nearby", TEXT_EMOTE = "Nearby",
    CHANNEL = "channel",
}
-- Types every app's detail page can switch, in display order: { type, label, true = text-only event with no sender }.
-- Like the game's chat tabs, a type can be on in several apps, and on in none it shows nowhere. By default the
-- first group is on in its ROUTE app and the second in Notifications.
local MSGTYPES = {
    { "GUILD", "Guild" }, { "OFFICER", "Officer" }, { "GUILD_ACHIEVEMENT", "Guild achievements" },
    { "PARTY", "Party" }, { "PARTY_LEADER", "Party leader" }, { "RAID", "Raid" }, { "RAID_LEADER", "Raid leader" },
    { "RAID_WARNING", "Raid warning" }, { "INSTANCE_CHAT", "Instance" }, { "INSTANCE_CHAT_LEADER", "Instance leader" },
    { "SAY", "Say" }, { "YELL", "Yell" }, { "EMOTE", "Emote" }, { "TEXT_EMOTE", "Text emotes" },
    { "COMBAT_XP_GAIN", "Experience", true }, { "LOOT", "Loot", true }, { "MONEY", "Money", true },
    { "SKILL", "Skill", true }, { "SYSTEM", "System", true }, { "COMBAT_FACTION_CHANGE", "Reputation", true },
    { "ACHIEVEMENT", "Achievements", true },
}
for _, m in ipairs(MSGTYPES) do MSGTYPES[m[1]] = m end
local TAG = {
    OFFICER = "Officer", PARTY_LEADER = "Leader", RAID = "Raid", RAID_LEADER = "Raid Leader",
    RAID_WARNING = "Raid Warning", INSTANCE_CHAT = "Instance", INSTANCE_CHAT_LEADER = "Instance Leader", YELL = "yells",
}
local TOOLTIP_LINKS = { item = true, spell = true, quest = true, achievement = true, enchant = true }
-- Chat types an app can send as instead of its own ("/o " in the box makes Guild send to officers).
local SEND_AS = { OFFICER = "Officer", RAID = "Raid", RAID_WARNING = "Raid Warning", INSTANCE_CHAT = "Instance",
    YELL = "Yell", EMOTE = "Emote" }

local DB, HIST -- HIST = PhoneChatHistory (H is the phone height)
local apps, order = {}, {}
local page, current, lastBuzz, detailApp, dimTimer
local words, hideList = {}, {} -- lowercase mention words; words that hide a message
local sounds = {}
local themed = {} -- callbacks re-run when the wallpaper or accent changes
local detailSwitches = {}
local phone, screen, pages, buzzBtn, shake, toast, MODEL, MODELS
local showPopup, openApp, refreshConvs, playerMenu

-- Is a MSGTYPES type switched on in this app? DB.on[type][appKey] over the default app.
local function isOn(chatType, key)
    local v = DB.on[chatType] and DB.on[chatType][key]
    if v ~= nil then return v end
    return key == (ROUTE[chatType] or "Notifications")
end

local function pack(...) return { n = select("#", ...), ... } end
local function lerp(a, b, t) return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t } end
local function shade(c, k) return { math.min(1, c[1] * k), math.min(1, c[2] * k), math.min(1, c[3] * k) } end
local function accent() return (ACCENTS[DB.accent] or ACCENTS[1]).color end
local function wallpaper()
    local c = DB.wallClassColor and RAID_CLASS_COLORS and RAID_CLASS_COLORS[select(2, UnitClass("player"))]
    if c then return { top = { c.r, c.g, c.b }, bottom = { c.r * 0.2, c.g * 0.2, c.b * 0.2 } } end
    return WALLPAPERS[DB.wallpaper] or WALLPAPERS[1]
end

-- Pure helpers (no game API): safe to unit test outside the game.
-- Wraps http://, https:// and www. words in a phonechaturl hyperlink. Words that already hold a |H link or |c colour are left alone.
local function linkify(s)
    return (s:gsub("%S+", function(w)
        if w:find("|", 1, true) then return end
        local u, tail = w:match("^(.-)([%.,;:!%?%)]*)$")
        if u:find("^https?://%S") or u:find("^www%.%S") then
            return "|cffa8d4ff|Hphonechaturl:" .. u .. "|h[" .. u .. "]|h|r" .. tail
        end
    end))
end

-- Visible text only: no colour codes, textures or link wrappers.
local function plain(s)
    s = s:gsub("|Hphonechaturl:[^|]*|h%[(.-)%]|h", "%1")
    s = s:gsub("|H.-|h(.-)|h", "%1")
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    return (s)
end

-- This client colours item links with named codes (|cnIQ2: = quality 2), which a plain FontString draws
-- uncoloured until something redraws it; hex codes always show. Odd pipe runs only (|| is an escaped pipe).
-- Poor and common links (grey, white) get the URL link tint, or they'd look like plain bubble text.
-- Secret text can't be changed, so it comes back as it is.
local LINK_TINT = "|cffa8d4ff"
local function hexColors(s)
    local ok, out = pcall(string.gsub, s, "(|+)cn([^:|]*):", function(pipes, name)
        if #pipes % 2 == 0 then return end
        local q = tonumber(name:match("^IQ(%d+)$"))
        if q and q <= 1 then return pipes:sub(2) .. LINK_TINT end
        local c
        if q then c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] else c = _G[name] end
        if type(c) ~= "table" or type(c.r) ~= "number" then return end
        local function b(v) return math.floor(v * 255 + 0.5) end
        return pipes:sub(2) .. ("|cff%02x%02x%02x"):format(b(c.r), b(c.g), b(c.b))
    end)
    if not ok then return s end
    -- Hex-coded white/grey links (older history, other formats) get the tint too.
    ok, out = pcall(string.gsub, out, "(|+)c[fF][fF](%x%x%x%x%x%x)|H", function(pipes, hex)
        if #pipes % 2 == 0 then return end
        hex = hex:lower()
        if hex == "ffffff" or hex == "9d9d9d" then return pipes:sub(2) .. LINK_TINT .. "|H" end
    end)
    return ok and out or s
end

-- words are lowercase; plain substring match.
local function hasMention(msg, list)
    local low = msg:lower()
    for _, w in ipairs(list) do if low:find(w, 1, true) then return true end end
    return false
end

-- Gold-seller filter, BadBoy-style: lookalike letters and digits are mapped back ("G0ld", "C0M",
-- Cyrillic "о"), then a site (3) plus gold (2) or payment words (1 each) must reach 5 points,
-- so "selling gold ore" or "see wowhead.com" alone never trip it.
local isSpam -- in a block: the file is at Lua's 200-local limit
do
    local LOOKALIKE = { ["0"] = "o", ["1"] = "l", ["3"] = "e", ["4"] = "a", ["5"] = "s", ["7"] = "t", ["@"] = "a",
        ["а"] = "a", ["в"] = "b", ["е"] = "e", ["к"] = "k", ["м"] = "m", ["н"] = "h", ["о"] = "o", ["р"] = "p",
        ["с"] = "c", ["т"] = "t", ["у"] = "y", ["х"] = "x", ["і"] = "i", ["ѕ"] = "s", ["А"] = "a", ["В"] = "b",
        ["Е"] = "e", ["К"] = "k", ["М"] = "m", ["Н"] = "h", ["О"] = "o", ["Р"] = "p", ["С"] = "c", ["Т"] = "t", ["Х"] = "x" }
    local SITE = { "www", "[%.,<%(%[{]com%f[%A]", "dotcom", "%(dot%)" }
    local PAY = { "%f[%a]usd%f[%A]", "%f[%a]paypal", "%f[%a]deliver", "%f[%a]discount", "%f[%a]coupon", "%f[%a]website",
        "%f[%a]powerlevel", "%f[%a]cheapest" }
    local function spamScore(msg)
        local low = plain(msg):lower()
        local money = (low:find("%$") or low:find("€")) and 1 or 0 -- before "$" is lost below
        local t = low:gsub("[\208\209][\128-\191]", LOOKALIKE):gsub("[013457@]", LOOKALIKE)
        local packed = t:gsub("%s+", "") -- "w w w . x . c o m"
        local score = money
        for _, pat in ipairs(SITE) do if t:find(pat) or packed:find(pat) then score = score + 3 break end end
        if t:find("%f[%a]go[li]d") then score = score + 2 end
        for _, pat in ipairs(PAY) do if t:find(pat) then score = score + 1 end end
        return score
    end
    local recent = {} -- sender .. message -> time, to drop the same public message repeated within a minute
    function isSpam(chatType, msg, sender, guid)
        if not DB.spamFilter then return false end
        if chatType ~= "WHISPER" and chatType ~= "CHANNEL" and chatType ~= "SAY" and chatType ~= "YELL" and chatType ~= "EMOTE" then return false end
        if guid and ((C_FriendList and C_FriendList.IsFriend and C_FriendList.IsFriend(guid)) or (IsGuildMember and IsGuildMember(guid))) then return false end
        if spamScore(msg) >= 5 then
            DB.spamLog = DB.spamLog or {}
            table.insert(DB.spamLog, 1, date("%a %H:%M") .. "  " .. Ambiguate(sender, "short") .. ": " .. plain(msg))
            DB.spamLog[31] = nil
            return true
        end
        if chatType == "WHISPER" then return false end
        local key, now = sender .. "\0" .. msg, GetTime()
        local seen = recent[key]
        recent[key] = now
        if math.random(50) == 1 then -- now and then, forget old repeats
            for k, t in pairs(recent) do if now - t > 60 then recent[k] = nil end end
        end
        return seen ~= nil and now - seen < 60
    end
end

local function lineOf(d)
    if d.earlier then return nil end
    local ok, s = pcall(function()
        return (d.time or "") .. " " .. (d.note and "" or ((d.who and plain(d.who) or "You") .. ": ")) .. plain(d.msg)
    end)
    return ok and s or nil
end

local function chatText(t)
    local out = {}
    for _, d in ipairs(t.lines or {}) do out[#out + 1] = lineOf(d) end
    if t.list then
        out = {}
        for _, it in ipairs(t.list.items) do out[#out + 1] = lineOf(it.d) end
    end
    return table.concat(out, "\n")
end

local function rebuildWords()
    words = {}
    local n = DB.alertName and UnitName("player")
    if n then words[1] = n:lower() end
    for w in (DB.keywords or ""):gmatch("[^,]+") do
        w = strtrim(w):lower()
        if #w > 1 then words[#words + 1] = w end
    end
    hideList = {}
    for w in (DB.hideWords or ""):gmatch("[^,]+") do
        w = strtrim(w):lower()
        if #w > 1 then hideList[#hideList + 1] = w end
    end
end

---------------------------------------------------------------- fonts

local function newFont(name, size)
    local f = CreateFont(name)
    local file, _, flags = ChatFontNormal:GetFont()
    f:SetFont(file, size, flags or "")
    f:SetTextColor(1, 1, 1)
    f:SetShadowColor(0, 0, 0, 0.5)
    f:SetShadowOffset(1, -1)
    return f
end
local chatFont = newFont("PhoneChatFont", 13)
local smallFont = newFont("PhoneChatSmallFont", 10)
local labelFont = newFont("PhoneChatLabelFont", 13)
local titleFont = newFont("PhoneChatTitleFont", 15)
local iconFont = newFont("PhoneChatIconFont", 24)
local iconSmallFont = newFont("PhoneChatIconSmallFont", 15)

local function text(parent, font, layer)
    local t = parent:CreateFontString(nil, layer or "OVERLAY")
    t:SetFontObject(font)
    return t
end

---------------------------------------------------------------- shapes

-- Rounded rectangle from 3 strips and 4 masked quarter circles (no overlap, so alpha works).
local RR = {}
RR.__index = RR
local CORNERS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }

local function roundRect(f, radius, layer, sub)
    local o = setmetatable({ f = f, parts = {}, corners = {} }, RR)
    local function tex()
        local t = f:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
        o.parts[#o.parts + 1] = t
        return t
    end
    o.mid, o.left, o.right = tex(), tex(), tex()
    for i, pt in ipairs(CORNERS) do
        local t, m = tex(), f:CreateMaskTexture()
        m:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        t:AddMaskTexture(m)
        o.corners[i] = { t = t, m = m, pt = pt }
    end
    o:Radius(radius)
    return o
end

function RR:Radius(r)
    if r == self.r then return end
    self.r = r
    self.mid:ClearAllPoints()
    self.mid:SetPoint("TOPLEFT", r, 0)
    self.mid:SetPoint("BOTTOMRIGHT", -r, 0)
    self.left:ClearAllPoints()
    self.left:SetPoint("TOPLEFT", 0, -r)
    self.left:SetPoint("BOTTOMLEFT", 0, r)
    self.left:SetWidth(r)
    self.right:ClearAllPoints()
    self.right:SetPoint("TOPRIGHT", 0, -r)
    self.right:SetPoint("BOTTOMRIGHT", 0, r)
    self.right:SetWidth(r)
    for _, c in ipairs(self.corners) do
        c.t:ClearAllPoints()
        c.t:SetPoint(c.pt)
        c.t:SetSize(r, r)
        c.m:ClearAllPoints()
        c.m:SetPoint(c.pt)
        c.m:SetSize(r * 2, r * 2)
    end
end

function RR:Color(r, g, b, a)
    for _, t in ipairs(self.parts) do t:SetColorTexture(r, g, b, a or 1) end
end

function RR:SetShown(shown)
    for _, t in ipairs(self.parts) do t:SetShown(shown) end
end

local function grad(t, top, bottom)
    t:SetColorTexture(1, 1, 1, 1)
    if not pcall(t.SetGradient, t, "VERTICAL", CreateColor(bottom[1], bottom[2], bottom[3], 1),
            CreateColor(top[1], top[2], top[3], 1)) then
        t:SetColorTexture(top[1], top[2], top[3], 1)
    end
end

-- Vertical gradient; the side strips and corners take the middle's color at their height so no seams show.
-- Needs the frame's size set explicitly.
function RR:Gradient(top, bottom)
    local h, r = self.f:GetHeight(), self.r
    local k = h > 0 and r / h or 0
    grad(self.mid, top, bottom)
    grad(self.left, lerp(top, bottom, k), lerp(top, bottom, 1 - k))
    grad(self.right, lerp(top, bottom, k), lerp(top, bottom, 1 - k))
    for _, c in ipairs(self.corners) do
        local col = lerp(top, bottom, c.pt:find("^TOP") and k / 2 or 1 - k / 2)
        c.t:SetColorTexture(col[1], col[2], col[3], 1)
    end
end

-- Path of a game icon, or nil if this client doesn't have the file.
local function iconFile(name)
    if not name then return nil end
    local path = "Interface\\Icons\\" .. name
    if GetFileIDFromPath and not GetFileIDFromPath(path) then return nil end
    return path
end

local function circle(parent, size, r, g, b, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetSize(size, size)
    t:SetColorTexture(r, g, b)
    local m = parent:CreateMaskTexture()
    m:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(t)
    t:AddMaskTexture(m)
    return t
end

-- A child frame inset into its parent, with a rounded background.
local function inset(parent, by, radius)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(parent:GetWidth() - by * 2, parent:GetHeight() - by * 2)
    f:SetPoint("CENTER")
    f.rr = roundRect(f, radius)
    return f
end

local function badge(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(18, 18)
    f:SetFrameLevel(parent:GetFrameLevel() + 5)
    circle(f, 18, 1, 0.23, 0.19):SetPoint("CENTER")
    f.text = text(f, smallFont)
    f.text:SetPoint("CENTER")
    f:Hide()
    return f
end

local function setBadge(b, n)
    b.text:SetText(n > 99 and "99+" or n)
    b:SetShown(n > 0)
end

local function appIcon(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.rr = roundRect(f, math.floor(size * 0.24))
    f.letter = text(f, size >= 40 and iconFont or iconSmallFont)
    f.letter:SetPoint("CENTER", 0, 1)
    f.glyph = f:CreateTexture(nil, "OVERLAY")
    f.glyph:SetSize(math.floor(size * 0.6), math.floor(size * 0.6))
    f.glyph:SetPoint("CENTER")
    function f:Set(app)
        self.rr:Gradient(shade(app.color, 1.15), shade(app.color, 0.8))
        self.glyph:SetTexture(app.icon and "Interface\\AddOns\\PhoneChat\\icons\\" .. app.icon or nil)
        self.letter:SetText(app.icon and "" or app.letter)
    end
    return f
end

---------------------------------------------------------------- settings data

local function cfg(app)
    local c = DB.apps[app.key]
    if not c then
        c = { buzz = app.buzz or false, sound = app.sound or false, hidden = false, channel = app.isChannel or nil }
        DB.apps[app.key] = c
    end
    return c
end

local function playSound()
    local s = sounds[DB.sound]
    if s then PlaySound(SOUNDKIT[s[2]]) end
end

---------------------------------------------------------------- message lists

local function onLink(_, link, txt, button)
    local url = link:match("^phonechaturl:(.+)")
    if url then return showPopup(url, false) end
    -- The game's own player menu can fail to show here, so a right-clicked name opens ours.
    local who, lineID = link:match("^player:([^:]+):?(%d*)")
    if who and button == "RightButton" then return playerMenu(who, tonumber(lineID)) end
    SetItemRef(link, txt, button, DEFAULT_CHAT_FRAME)
end
local function onLinkEnter(self, link)
    if not TOOLTIP_LINKS[link:match("^(%a+)") or ""] then return end
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    if not pcall(GameTooltip.SetHyperlink, GameTooltip, link) then GameTooltip:Hide() end
end
local function onLinkLeave() GameTooltip:Hide() end

local function linky(f)
    f:EnableMouse(true)
    f:SetHyperlinksEnabled(true)
    f:SetScript("OnHyperlinkClick", onLink)
    f:SetScript("OnHyperlinkEnter", onLinkEnter)
    f:SetScript("OnHyperlinkLeave", onLinkLeave)
end

-- The jump pill shows for the open list when new messages came in while scrolled up ("N new"),
-- or once it is scrolled more than a screen up from the bottom ("Latest").
local function updateJump(list)
    local j = pages.jump
    if not (j and current and current.list == list) then return end
    if not list then return j:Hide() end
    local n = list.newCount or 0
    local far = list.sf:GetVerticalScroll() < list.max - list.sf:GetHeight()
    j.text:SetText(n > 0 and (n .. " new  v") or "Latest  v")
    j:SetShown(n > 0 or far)
end

local function scrollBy(list, delta)
    local sf = list.sf
    sf:SetVerticalScroll(math.max(0, math.min(list.max, sf:GetVerticalScroll() - delta * 40)))
    if sf:GetVerticalScroll() >= list.max - 8 then list.newCount = 0 end
    updateJump(list)
end

local function scrollBottom(list)
    list.sf:UpdateScrollChildRect()
    list.sf:SetVerticalScroll(list.max)
    list.newCount = 0
    updateJump(list)
end

local function newItem(list)
    local it = CreateFrame("Frame", nil, list.content)
    it:SetWidth(LIST_W)
    linky(it)
    it.name = text(it, smallFont)
    it.name:SetTextColor(0.56, 0.56, 0.58)
    it.bubble = CreateFrame("Frame", nil, it)
    linky(it.bubble)
    it.bg = roundRect(it.bubble, 12)
    it.text = text(it.bubble, chatFont)
    local wheel = function(_, d) scrollBy(list, d) end
    it:EnableMouseWheel(true)
    it:SetScript("OnMouseWheel", wheel)
    it.bubble:EnableMouseWheel(true)
    it.bubble:SetScript("OnMouseWheel", wheel)
    return it
end

local function bubbleColor(it)
    if it.d.mine then it.bg:Color(unpack(accent()))
    elseif it.d.hl then it.bg:Color(unpack(lerp({ 0.23, 0.23, 0.25 }, accent(), 0.55))) -- mention: accent-tinted
    else it.bg:Color(0.23, 0.23, 0.25) end
end

local function measure(fs, maxW)
    local ok, w, h = pcall(function()
        return math.min(math.ceil(fs:GetUnboundedStringWidth()) + 2, maxW), math.ceil(fs:GetStringHeight())
    end)
    if ok then return w, h end
    return maxW, 30
end

-- Bubbles: yours on the right in the accent color, others on the left in grey.
-- Notes (emotes, achievements) are centered grey text without a bubble.
local function layoutItem(it)
    local d = it.d
    local note = d.note
    local maxW = note and LIST_W - 24 or math.floor(LIST_W * 0.78) - 18
    local fs = it.text
    fs:SetWidth(maxW)
    fs:SetJustifyH(note and "CENTER" or "LEFT")
    fs:SetText(hexColors(d.msg))
    local w, h = measure(fs, maxW)
    if note then w = maxW end
    fs:SetWidth(w)
    local px, py = note and 0 or 9, note and 1 or 6
    it.bubble:SetSize(w + px * 2, h + py * 2)
    it.bg:Radius(math.max(4, math.min(14, math.floor(h / 2 + py))))
    it.bg:SetShown(not note)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", px, -py)
    if note then fs:SetTextColor(0.62, 0.62, 0.66) else
        fs:SetTextColor(1, 1, 1)
        bubbleColor(it)
    end
    it.name:SetText(note and "" or ((d.who and (d.who .. "  ") or "") .. "|cff8e8e93" .. d.time .. "|r"))
    local top = note and 0 or 15
    local side = note and "TOP" or d.mine and "TOPRIGHT" or "TOPLEFT"
    local x = note and 0 or d.mine and -2 or 2
    it.name:ClearAllPoints()
    it.name:SetPoint(side, it, side, x * 3, 0)
    it.bubble:ClearAllPoints()
    it.bubble:SetPoint(side, it, side, x, -top)
    it:SetHeight(top + h + py * 2 + 6)
end

local function reflow(list)
    local y = 6
    for _, it in ipairs(list.items) do
        it:ClearAllPoints()
        it:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -y)
        y = y + it:GetHeight()
    end
    list.content:SetHeight(y)
    list.max = math.max(0, y - list.sf:GetHeight())
end

-- Keeps the last KEEP items of a list for the next login (skipped for strings the game hides from addons).
local function keep(h, d)
    if type(d.msg) ~= "string" or not pcall(string.len, d.msg) then return end
    h[#h + 1] = d
    if #h > KEEP then table.remove(h, 1) end
end

-- batch: the caller reflows once after adding many (a reflow per item is O(n^2) and trips "script ran too long").
local function addItem(app, d, skipSave, batch)
    local list = app.list
    if list.hist and not skipSave then keep(list.hist, d) end
    local atBottom = list.sf:GetVerticalScroll() >= list.max - 8
    local it = #list.items >= MAX_ITEMS and table.remove(list.items, 1) or (list.free and table.remove(list.free)) or newItem(list)
    it:Show()
    list.items[#list.items + 1] = it
    it.d = d
    layoutItem(it)
    if batch then return end
    reflow(list)
    if atBottom or d.mine then scrollBottom(list) else
        list.newCount = (list.newCount or 0) + 1
        updateJump(list)
    end
end

local function relayout(app)
    if not app.list then return end
    for _, it in ipairs(app.list.items) do layoutItem(it) end
    reflow(app.list)
    scrollBottom(app.list)
end

-- Empties a chat: its bubbles (kept hidden for reuse), its saved history and a thread's preview line.
local function clearChat(app)
    if app.log then app.log:Clear() end
    local list = app.list
    if list then
        list.free = list.free or {}
        for _, it in ipairs(list.items) do
            it:Hide()
            list.free[#list.free + 1] = it
        end
        wipe(list.items)
        if list.hist then wipe(list.hist) end
        list.newCount = 0
        reflow(list)
        scrollBottom(list)
    end
    if app.saved then app.saved.preview = "" end
end

-- Messages: a scrolling list of conversation rows instead of one message list.
local function newConvList(app)
    local sf = CreateFrame("ScrollFrame", nil, pages.chat)
    sf:SetPoint("TOPLEFT", 10, -LIST_TOP)
    sf:SetSize(LIST_W, SH - LIST_TOP - 24)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(LIST_W, 1)
    sf:SetScrollChild(content)
    local cl = { sf = sf, content = content, rows = {}, max = 0 }
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(_, d) scrollBy(cl, d) end)
    cl.empty = text(sf, labelFont)
    cl.empty:SetPoint("TOP", sf, "TOP", 0, -40)
    cl.empty:SetTextColor(0.56, 0.56, 0.58)
    cl.empty:SetText("No conversations yet")
    app.cl, app.frame = cl, sf
    sf:Hide()
end

local function newConvRow(cl)
    local r = CreateFrame("Button", nil, cl.content)
    r:SetSize(LIST_W, CONV_ROW)
    r.name = text(r, labelFont)
    r.name:SetPoint("TOPLEFT", 8, -8)
    r.name:SetWidth(LIST_W - 70)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.time = text(r, smallFont)
    r.time:SetTextColor(0.56, 0.56, 0.58)
    r.time:SetPoint("TOPRIGHT", -6, -11)
    r.prev = text(r, smallFont)
    r.prev:SetTextColor(0.56, 0.56, 0.58)
    r.prev:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -5)
    r.prev:SetWidth(LIST_W - 50)
    r.prev:SetJustifyH("LEFT")
    r.prev:SetWordWrap(false)
    r.badge = badge(r)
    r.badge:SetPoint("BOTTOMRIGHT", -8, 8)
    local line = r:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 1, 1, 0.08)
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", 8, 0)
    line:SetPoint("BOTTOMRIGHT")
    r:SetScript("OnMouseDown", function() r:SetAlpha(0.6) end)
    r:SetScript("OnMouseUp", function() r:SetAlpha(1) end)
    r:SetScript("OnClick", function() openApp(r.t) end)
    return r
end

-- Newest conversation first.
function refreshConvs(app)
    local cl, sorted = app.cl, {}
    for _, t in pairs(app.threads) do sorted[#sorted + 1] = t end
    table.sort(sorted, function(a, b)
        local x, y = a.saved.t or 0, b.saved.t or 0
        if x ~= y then return x > y end
        return a.id < b.id
    end)
    local today = date("%Y%j")
    for i, t in ipairs(sorted) do
        local r = cl.rows[i] or newConvRow(cl)
        cl.rows[i] = r
        local s = t.saved
        r.t = t
        r:SetPoint("TOPLEFT", 0, -(i - 1) * CONV_ROW)
        r.name:SetText("|c" .. (s.hex or "ffd8d8d8") .. s.label .. "|r")
        r.prev:SetText(hexColors(s.preview or ""))
        r.time:SetText(s.t and date(date("%Y%j", s.t) == today and "%H:%M" or "%m/%d", s.t) or "")
        setBadge(r.badge, t.unread)
        r:Show()
    end
    for i = #sorted + 1, #cl.rows do cl.rows[i]:Hide() end
    cl.empty:SetShown(#sorted == 0)
    cl.content:SetHeight(#sorted * CONV_ROW)
    cl.max = math.max(0, #sorted * CONV_ROW - cl.sf:GetHeight())
end

local function newList(app)
    if app.threads then return newConvList(app) end
    local h = SH - LIST_TOP - (app.readonly and 24 or 58)
    if app.readonly then
        local log = CreateFrame("ScrollingMessageFrame", nil, pages.chat)
        log:SetPoint("TOPLEFT", 10, -LIST_TOP)
        log:SetSize(LIST_W, h)
        log:SetFontObject(chatFont)
        log:SetJustifyH("LEFT")
        log:SetFading(false)
        log:SetMaxLines(500)
        linky(log)
        log:EnableMouseWheel(true)
        log:SetScript("OnMouseWheel", function(self, d)
            if IsShiftKeyDown() then
                if d > 0 then self:ScrollToTop() else self:ScrollToBottom() end
            elseif d > 0 then self:ScrollUp() else self:ScrollDown() end
        end)
        app.log, app.frame = log, log
    else
        local sf = CreateFrame("ScrollFrame", nil, pages.chat)
        sf:SetPoint("TOPLEFT", 10, -LIST_TOP)
        sf:SetSize(LIST_W, h)
        local content = CreateFrame("Frame", nil, sf)
        content:SetSize(LIST_W, 1)
        sf:SetScrollChild(content)
        local list = { sf = sf, content = content, items = {}, max = 0 }
        sf:EnableMouseWheel(true)
        sf:SetScript("OnMouseWheel", function(_, d) scrollBy(list, d) end)
        app.list, app.frame = list, sf
    end
    app.frame:Hide()
end

---------------------------------------------------------------- navigation

local layoutHome, refreshBadges

local function showPage(name)
    for k, p in pairs(pages.all) do p:SetShown(k == name) end
    page = name
    if name ~= "chat" then
        if current then current.frame:Hide() end
        current = nil
        pages.input:ClearFocus()
    end
end

local function goHome() showPage("home") end

local function setTitle()
    if not current then return end
    local as = current.sendAs and SEND_AS[current.sendAs]
    pages.chatTitle:SetText(as and (current.key .. " (" .. as .. ")") or current.key)
end

-- app is an app, or a Messages conversation (app.conv).
function openApp(app)
    if app.settings then return showPage("settings") end
    if current and current ~= app then current.frame:Hide() end
    showPage("chat")
    current = app
    app.frame:Show()
    pages.inputBar:SetShown(not app.readonly and not app.threads)
    pages.copy:SetShown(not app.threads and not app.quests)
    pages.more:SetShown(app.conv and not app.saved.bn and app.saved.name ~= nil and true or false) -- game characters only, not Battle.net
    setTitle()
    if app.threads then refreshConvs(app) else relayout(app) end
    if not app.threads then app.unread = 0 end
    updateJump(app.list)
    refreshBadges()
end

local function openDetail(app)
    detailApp = app
    pages.detailTitle:SetText(app.key)
    for _, sw in ipairs(detailSwitches) do sw:Refresh() end
    pages.detailTypes(app)
    showPage("detail")
end

function PhoneChat_Toggle()
    if phone:IsShown() then return phone:Hide() end
    if lastBuzz and lastBuzz.unread > 0 then openApp(lastBuzz)
    elseif page == "chat" and current then openApp(current)
    else showPage(page or "home") end
    phone:Show()
end

---------------------------------------------------------------- apps

function refreshBadges()
    local total = 0
    local m = apps.Messages
    if m then
        m.unread = 0
        for _, t in pairs(m.threads) do m.unread = m.unread + t.unread end
    end
    for _, app in ipairs(order) do
        setBadge(app.tile.badge, app.unread)
        if not app.settings and cfg(app).buzz then total = total + app.unread end
    end
    setBadge(buzzBtn.badge, total)
end

function layoutHome()
    local grid, dock = {}, {}
    for _, app in ipairs(order) do
        local show = app.settings or not cfg(app).hidden
        app.tile:SetShown(show)
        if show then table.insert(app.dock and dock or grid, app) end
    end
    table.sort(dock, function(a, b) return a.dock < b.dock end)
    local cell, rowH = 58, 74 -- a tile with its label is ~62 high
    local left = (SW - 4 * cell) / 2
    -- Full-size rows above the dock (84 high, from 20 above the bottom); apps that don't fit go on further
    -- home pages, turned with the mouse wheel or the dots above the dock. State lives on `pages`: the main
    -- chunk has no locals to spare.
    local per = 4 * math.max(1, math.floor((SH - 50 - 110) / rowH))
    local count = math.max(1, math.ceil(#grid / per))
    pages.homeAt = math.max(1, math.min(pages.homeAt or 1, count))
    for i, app in ipairs(grid) do
        local k = (i - 1) % per
        app.tile:SetShown(math.ceil(i / per) == pages.homeAt)
        app.tile:ClearAllPoints()
        app.tile:SetPoint("TOPLEFT", pages.home, "TOPLEFT", left + (k % 4) * cell, -50 - math.floor(k / 4) * rowH)
        app.tile.label:Show()
    end
    pages.homeDots = pages.homeDots or {}
    for d = 1, math.max(count, #pages.homeDots) do
        local dot = pages.homeDots[d]
        if not dot then
            dot = CreateFrame("Button", nil, pages.home)
            dot:SetSize(14, 14)
            circle(dot, 7, 1, 1, 1):SetPoint("CENTER")
            dot:SetScript("OnClick", function() pages.homeAt = d layoutHome() end)
            pages.homeDots[d] = dot
        end
        dot:SetShown(count > 1 and d <= count)
        dot:ClearAllPoints()
        dot:SetPoint("BOTTOM", pages.dock, "TOP", (d - (count + 1) / 2) * 14, 2)
        dot:SetAlpha(d == pages.homeAt and 1 or 0.4)
    end
    if not pages.homeWheel then
        pages.homeWheel = true
        pages.home:EnableMouseWheel(true)
        pages.home:SetScript("OnMouseWheel", function(_, delta)
            pages.homeAt = (pages.homeAt or 1) - delta
            layoutHome()
        end)
    end
    local gap = (pages.dock:GetWidth() - #dock * 48) / (#dock + 1)
    for i, app in ipairs(dock) do
        app.tile:ClearAllPoints()
        app.tile:SetPoint("TOPLEFT", pages.dock, "TOPLEFT", gap + (i - 1) * (48 + gap) - 5, -9)
        app.tile.label:Show()
    end
end

local function makeTile(app)
    local b = CreateFrame("Button", nil, pages.home)
    b:SetSize(58, 70)
    b.icon = appIcon(b, 48)
    b.icon:SetPoint("TOP")
    b.icon:Set(app)
    b.label = text(b, smallFont)
    b.label:SetPoint("TOP", b.icon, "BOTTOM", 0, -4)
    b.label:SetWidth(62)
    b.label:SetWordWrap(false)
    b.label:SetText(app.key)
    b.badge = badge(b)
    b.badge:SetPoint("CENTER", b.icon, "TOPRIGHT", -3, -3)
    b:SetScript("OnMouseDown", function() b.icon:SetAlpha(0.7) end)
    b:SetScript("OnMouseUp", function() b.icon:SetAlpha(1) end)
    b:SetScript("OnClick", function() openApp(app) end)
    return b
end

-- Puts saved items back as plain bubbles (no unread, no buzz), then a faint "Earlier" line.
local function restore(t)
    local h = t.list.hist
    for _, d in ipairs(h) do addItem(t, d, true, true) end
    if #h > 0 then addItem(t, { note = true, mine = true, earlier = true, msg = "|cff6e6e73Earlier|r", time = "" }, true, true) end
    reflow(t.list)
    scrollBottom(t.list)
end

local function newApp(def)
    local app = { key = def.key, letter = def.letter, icon = def.icon, color = def.color, buzz = def.buzz, sound = def.sound,
        readonly = def.readonly, quests = def.quests or def.integrations, integrations = def.integrations, settings = def.settings, dock = def.dock, isChannel = def.isChannel, unread = 0,
        threads = def.threads and {} or nil }
    if not app.settings then
        newList(app)
        cfg(app)
    end
    if app.list then
        HIST.apps[app.key] = HIST.apps[app.key] or {}
        app.list.hist = HIST.apps[app.key]
        restore(app)
    end
    app.tile = makeTile(app)
    apps[app.key] = app
    order[#order + 1] = app
    layoutHome()
    return app
end

-- One app per channel: "General - Duskwood" and "General - Elwynn Forest" are both "General".
local function channelApp(name)
    local ok, short = pcall(function() return (name:gsub("%s+%-%s+.*$", "")) end)
    if ok and short ~= "" then name = short end
    if apps[name] then return apps[name] end
    local base = name:match("^(%S+)") or name
    local look = CHANNELS[name:lower()] or CHANNELS[base:lower()] or CHANNEL_OTHER
    return newApp({ key = name, letter = name:sub(1, 1):upper(), icon = look[1], color = look[2], isChannel = true })
end

-- One Messages thread per person; s is its saved record (label, hex, bn, name, t, preview, items).
local function threadFor(app, id, s)
    local t = app.threads[id]
    if t then return t end
    t = { conv = true, id = id, key = s.label, saved = s, parent = app, color = app.color, letter = app.letter, icon = app.icon, unread = 0 }
    newList(t)
    t.list.hist = s.items
    app.threads[id] = t
    restore(t)
    return t
end

---------------------------------------------------------------- buzz

local function idleScreen()
    local wp = wallpaper()
    buzzBtn.screen.rr:Gradient(wp.top, wp.bottom)
end

local function showToast(app, d, t)
    if DB.preview <= 0 then return end
    toast.app = t or app
    toast.icon:Set(app)
    toast.title:SetText(app.key:upper())
    toast.body:SetText(hexColors(d.preview or d.msg))
    toast:ClearAllPoints()
    local x = buzzBtn:GetCenter()
    if x and x > UIParent:GetWidth() / 2 then
        toast:SetPoint("BOTTOMRIGHT", buzzBtn, "BOTTOMLEFT", -10, 0)
    else
        toast:SetPoint("BOTTOMLEFT", buzzBtn, "BOTTOMRIGHT", 10, 0)
    end
    toast:Show()
    toast.fade:Play()
    if toast.timer then toast.timer:Cancel() end
    toast.timer = C_Timer.NewTimer(DB.preview, function() toast:Hide() end)
end

local function buzz(app, d, t)
    lastBuzz = t or app
    if not shake:IsPlaying() then shake:Play() end
    buzzBtn.screen.rr:Gradient(shade(app.color, 1.2), app.color)
    if dimTimer then dimTimer:Cancel() end
    dimTimer = C_Timer.NewTimer(2.5, idleScreen)
    if cfg(app).sound or d.hl then if d.snd then PlaySound(d.snd) else playSound() end end
    showToast(app, d, t)
end

-- t: the Messages conversation the item belongs to, if any.
local function deliver(app, d, t)
    t = t or app
    if app.log then
        app.log:AddMessage(d.msg, d.r, d.g, d.b)
        app.lines = app.lines or {}
        app.lines[#app.lines + 1] = d
        if #app.lines > 200 then table.remove(app.lines, 1) end
    else addItem(t, d) end
    if d.mine or d.quiet or (phone:IsShown() and page == "chat" and current == t) then return end
    t.unread = t.unread + 1
    if cfg(app).buzz or d.hl then buzz(app, d, t) end
    refreshBadges()
end

local function hint(app, msg)
    addItem(app, { note = true, mine = true, msg = "|cffffcc33" .. msg .. "|r", time = date("%H:%M") }, true)
    return true -- the phone stays open so it can be read
end

-- Calls fn with each of the game's typed words for a command key ("/P", "/PARTY" for PARTY).
local function slashes(key, fn)
    for i = 1, 20 do
        local s = _G["SLASH_" .. key .. i]
        if type(s) ~= "string" then return end
        fn(s:upper())
    end
end

-- Commands the game's chat box answers itself rather than through SlashCmdList, by typed word.
local CHAT_TYPES = { "SAY", "PARTY", "RAID", "GUILD", "OFFICER", "YELL", "EMOTE", "RAID_WARNING", "INSTANCE_CHAT" }
local typed
local function buildTyped()
    typed = {}
    for _, t in ipairs(CHAT_TYPES) do slashes(t, function(s) typed[s] = { chat = t } end) end
    slashes("WHISPER", function(s) typed[s] = { whisper = true } end)
    slashes("REPLY", function(s) typed[s] = { reply = true } end)
    for i = 1, MAXEMOTEINDEX or 1000 do
        local token = _G["EMOTE" .. i .. "_TOKEN"]
        for j = 1, token and 10 or 0 do
            local c = _G["EMOTE" .. i .. "_CMD" .. j]
            if type(c) ~= "string" then break end
            typed[c:upper()] = typed[c:upper()] or { emote = token }
        end
    end
end

-- The game caches each command it has run in hash_SlashCmdList and takes it out of pairs(SlashCmdList).
local function slashHandler(cmd)
    local hash = _G.hash_SlashCmdList
    if type(hash) == "table" and hash[cmd] then return hash[cmd] end
    for key, fn in pairs(SlashCmdList) do
        local hit
        slashes(key, function(s) hit = hit or s == cmd end)
        if hit then return fn end
    end
end

local function whisper(app, who, msg, bn)
    if not who or msg == "" then return hint(app, "Whisper who? /w Name message") end
    bn = bn or (BNet_GetBNetIDAccount and BNet_GetBNetIDAccount(who))
    if bn and BNSendWhisper then BNSendWhisper(bn, msg) else Send(msg, "WHISPER", nil, who) end
end

-- Runs a typed slash line from addon code: chat commands, emotes and addon/game commands
-- work; secure ones are refused before the game blocks them.
local function slash(app, line)
    if not typed then buildTyped() end
    local word, rest = line:match("^(/%S+)%s*(.-)%s*$")
    if not word then return end
    local cmd = word:upper()
    local t = typed[cmd]
    local num = tonumber(cmd:sub(2))
    if num then
        if rest ~= "" then Send(rest, "CHANNEL", nil, num) end
    elseif t and t.chat then
        if rest ~= "" then Send(rest, t.chat) end
    elseif t and t.whisper then
        local who, msg = rest:match("^(%S+)%s*(.*)$")
        return whisper(app, who, msg or "")
    elseif t and t.reply then
        local who, kind = getLastTell and getLastTell()
        if not who or who == "" then return hint(app, "Nobody to reply to.") end
        return whisper(app, who, rest, kind == "BN_WHISPER" and BNet_GetBNetIDAccount and BNet_GetBNetIDAccount(who))
    elseif t and t.emote then
        DoEmote(t.emote, rest ~= "" and rest or nil)
    elseif IsSecureCmd and IsSecureCmd(cmd) then
        return hint(app, word .. " can't run from the phone. The game only lets its own chat box or a macro do it.")
    else
        local fn = slashHandler(cmd)
        if not fn then return hint(app, "Unknown command: " .. word) end
        fn(rest, nil)
    end
end

-- Returns true when it showed a hint instead of sending.
local function sendFrom(app, msg)
    if msg:sub(1, 1) == "/" then return slash(app, msg) end
    local key = app.key
    if app.conv then
        local s = app.saved
        if s.bn and BNSendWhisper then BNSendWhisper(s.bn, msg)
        elseif s.name then Send(msg, "WHISPER", nil, s.name)
        else return hint(app, "Nobody to reply to.") end
    elseif app.sendAs then
        Send(msg, app.sendAs)
        -- Like the game's box: officer/raid stay picked, a yell or raid warning is one line.
        local info = ChatTypeInfo and ChatTypeInfo[app.sendAs]
        if not (info and info.sticky == 1) then
            app.sendAs = nil
            setTitle()
        end
    elseif key == "Guild" then Send(msg, "GUILD")
    elseif key == "Party" then
        local instance = LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
        Send(msg, instance and "INSTANCE_CHAT" or IsInRaid() and "RAID" or "PARTY")
    elseif key == "Nearby" then Send(msg, "SAY")
    elseif app.isChannel then
        local num = app.channel or GetChannelName(key)
        if num and num > 0 then Send(msg, "CHANNEL", nil, num) else return hint(app, "You're not in this channel.") end
    end
end

---------------------------------------------------------------- chat events

-- Other addons' chat filters (spam blockers) also apply to the phone.
local function runFilters(event, args)
    local list = getFilters and getFilters(event)
    for _, f in ipairs(list or {}) do
        local r = pack(pcall(f, DEFAULT_CHAT_FRAME, event, unpack(args, 1, args.n)))
        if r[1] then
            if r[2] then return nil end
            if r[3] ~= nil then args = pack(unpack(r, 3, r.n)) end
        end
    end
    return args
end

local function classHex(guid)
    local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
    local c = ok and class and RAID_CLASS_COLORS[class]
    return c and c.colorStr or "ffd8d8d8"
end

local function nameLink(chatType, sender, lineID, guid)
    if chatType:find("^BN_") then return "|cff82c5ff" .. sender .. "|r" end
    return "|Hplayer:" .. sender .. ":" .. (lineID or 0) .. ":" .. chatType .. "|h|c" .. classHex(guid)
        .. Ambiguate(sender, "short") .. "|r|h"
end

local function linked(msg)
    local ok, s = pcall(linkify, msg)
    return ok and s or msg
end

local function makeItem(chatType, msg, sender, lineID, guid, mine)
    -- Text-only events: a centred note that never buzzes or counts as unread.
    if MSGTYPES[chatType] and MSGTYPES[chatType][3] then
        local s = linked(msg)
        local c = ChatTypeInfo and ChatTypeInfo[chatType] -- Notifications' log prints it in the game's colour
        return { time = date("%H:%M"), note = true, quiet = true, msg = s, preview = s, r = c and c.r, g = c and c.g, b = c and c.b }
    end
    local who = nameLink(chatType, sender, lineID, guid)
    local d = { time = date("%H:%M"), mine = mine }
    if chatType == "TEXT_EMOTE" then d.note, d.msg = true, linked(msg)
    elseif chatType == "EMOTE" then d.note, d.msg = true, who .. " " .. linked(msg)
    elseif chatType == "GUILD_ACHIEVEMENT" then d.note, d.msg = true, msg:format(who)
    else
        d.msg = linked(msg)
        if chatType:find("INFORM$") then d.who = "To " .. who
        elseif not mine then d.who = who end
        if TAG[chatType] and d.who then d.who = d.who .. " |cff8e8e93" .. TAG[chatType] .. "|r" end
    end
    d.preview = d.note and d.msg or (who .. ": " .. msg)
    return d
end

-- The Messages conversation for this sender (made on first message); an "Unknown" one if the name is hidden.
local function getThread(app, chatType, sender, bnID, guid)
    local ok, t = pcall(function()
        local bn = chatType:find("^BN_") ~= nil
        local id = (bn and "bn:" or "w:") .. Ambiguate(sender, "none"):lower()
        local s = HIST.convs[id]
        if not s then
            s = { label = bn and sender or Ambiguate(sender, "short"), items = {}, hex = bn and "ff82c5ff" or nil }
            HIST.convs[id] = s
        end
        s.bn, s.name = bn and bnID or nil, sender
        if not bn and guid and guid ~= "" and guid ~= UnitGUID("player") then s.guid = guid end -- for Report when the chat line is gone
        if chatType == "WHISPER" and not s.hex then
            local h = classHex(guid)
            if h ~= "ffd8d8d8" then s.hex = h end
        end
        return threadFor(app, id, s)
    end)
    if ok then return t end
    HIST.convs["?"] = HIST.convs["?"] or { label = "Unknown", items = {} }
    return threadFor(app, "?", HIST.convs["?"])
end

local function onChat(event, ...)
    local args = runFilters(event, pack(...))
    if not args then return end
    local msg, sender, _, _, _, _, _, chanNum, chanName, _, lineID, guid, bnID = unpack(args, 1, args.n)
    local chatType = event:sub(10)
    local route = ROUTE[chatType]
    local targets = { apps[route or ""] }
    if MSGTYPES[chatType] then
        targets = {}
        for _, a in ipairs(order) do if not a.threads and not a.quests and isOn(chatType, a.key) then targets[#targets + 1] = a end end
    end
    if #targets == 0 and route ~= "channel" then return end -- switched off everywhere, or no such app
    local okMine, mine = pcall(function() return chatType:find("INFORM$") ~= nil or guid == UnitGUID("player") end)
    mine = okMine and mine
    -- Hide-word filter: others' messages only, before any app (or conversation) sees them.
    if not mine and #hideList > 0 and select(2, pcall(function() return hasMention(plain(msg), hideList) end)) == true then return end
    if not mine and select(2, pcall(isSpam, chatType, msg, sender, guid)) == true then return end
    if route == "channel" then
        targets[1] = channelApp(chanName)
        targets[1].channel = chanNum
    end
    for _, app in ipairs(targets) do -- each app gets its own item: deliver marks it read, unread, mentioned
        local t = app.threads and getThread(app, chatType, sender, bnID, guid)
        local ok, d = pcall(makeItem, chatType, msg, sender, lineID, guid, mine)
        if not ok then d = { msg = msg, time = date("%H:%M"), mine = mine, preview = msg } end
        if app.log and not d.note then -- a log (Notifications) prints one coloured line, name first, as the game's chat does
            d.msg, d.who, d.note = (d.who and (d.who .. ": ") or (mine and "You: " or "")) .. d.msg, nil, true
            local c = ChatTypeInfo and ChatTypeInfo[chatType]
            if c then d.r, d.g, d.b = c.r, c.g, c.b end
        end
        if not mine and not d.quiet and #words > 0 then
            local okM, hit = pcall(hasMention, msg, words)
            d.hl = okM and hit or nil
        end
        if t then
            t.saved.t = time()
            local okP, p = pcall(plain, d.msg)
            t.saved.preview = okP and ((mine and "You: " or "") .. p) or ""
        end
        deliver(app, d, t)
        if t and current == app then refreshConvs(app) end
    end
end

---------------------------------------------------------------- hide the game's chat

local attic = CreateFrame("Frame")
attic:Hide()
local gameBoxes = {} -- the game's chat edit boxes
local function stash(f)
    if f and f.SetParent and f:GetParent() ~= attic then f:SetParent(attic) end
end

local EXTRAS = { "GeneralDockManager", "ChatFrameMenuButton", "ChatFrameChannelButton", "ChatFrameToggleVoiceDeafenButton",
    "ChatFrameToggleVoiceMuteButton", "QuickJoinToastButton", "FriendsMicroButton" }

local function hideChat()
    -- IM chat style shows the edit box only while typing; "classic" keeps it on screen all the time.
    local getCVar = C_CVar and C_CVar.GetCVar or GetCVar
    local setCVar = C_CVar and C_CVar.SetCVar or SetCVar
    local wasClassic = getCVar("chatStyle") ~= "im"
    if wasClassic then setCVar("chatStyle", "im") end
    local names = {}
    for i = 1, NUM_CHAT_WINDOWS or 10 do names[#names + 1] = "ChatFrame" .. i end
    for _, n in ipairs(CHAT_FRAMES or {}) do names[#names + 1] = n end
    for _, n in ipairs(names) do
        stash(_G[n])
        stash(_G[n .. "Tab"])
        -- The edit box lives on UIParent, invisible, so the game's own keys still open it
        -- (a box on a hidden parent could take the keyboard unseen); the watcher below moves
        -- the typing to the phone.
        local eb = _G[n .. "EditBox"] or (_G[n] and _G[n].editBox)
        if eb and eb:GetParent() ~= UIParent then eb:SetParent(UIParent) end
        if eb and not eb:HasFocus() then eb:Hide() end
        if eb then
            gameBoxes[eb] = true
            eb:SetAlpha(0)
        end
    end
    for _, n in ipairs(EXTRAS) do stash(_G[n]) end
end

-- The phone was closed when typing started: it closes again after Enter or Escape, like the game's box.
local keyOpened = false

-- "/g ", "/o ", "/1 ", "/w Name ", "/r " at the start of the box switch it to that chat, like the
-- game's box. Returns the app to open (its sendAs set) and the text after the command, or nil
-- and a hint to show (said once, as the space after the command is typed).
local function retarget(text)
    local word, rest = text:match("^(/%S+)%s(.*)$")
    if not word then return end
    if not typed then buildTyped() end
    local cmd = word:upper()
    local t = typed[cmd]
    local num = tonumber(cmd:sub(2))
    if num then
        local id, name = GetChannelName(num)
        if not (id and id > 0 and name) then
            return nil, rest == "" and ("You're not in channel " .. num .. ".") or nil
        end
        for _, app in ipairs(order) do
            if app.isChannel and app.channel == id then return app, rest end
        end
        local app = channelApp(name)
        app.channel = id
        return app, rest
    elseif t and t.chat then
        local app = apps[ROUTE[t.chat] or ""] -- sending to a chat goes through its own app, wherever its messages show
        if not app then return end
        app.sendAs = SEND_AS[t.chat] and t.chat or nil
        return app, rest
    elseif t and t.whisper then
        local who, after = rest:match("^(%S+)%s(.*)$")
        if not who then return end
        local bn = BNet_GetBNetIDAccount and BNet_GetBNetIDAccount(who)
        return getThread(apps.Messages, bn and "BN_WHISPER" or "WHISPER", who, bn), after
    elseif t and t.reply then
        local who, kind = nil, nil
        if getLastTell then who, kind = getLastTell() end
        if not who or who == "" then return end
        local bn = kind == "BN_WHISPER" and BNet_GetBNetIDAccount and BNet_GetBNetIDAccount(who)
        return getThread(apps.Messages, bn and "BN_WHISPER" or "WHISPER", who, bn), rest
    end
end

-- Typing goes to app, else to the open app, else to Nearby (home, Settings, Notifications, the thread list).
local function startTyping(app, text)
    keyOpened = not phone:IsShown()
    if keyOpened then PhoneChat_Toggle() end
    if app then openApp(app)
    elseif page ~= "chat" or not current or current.readonly or current.threads then openApp(apps.Nearby) end
    pages.input:SetFocus()
    if text and text ~= "" then
        pages.input:SetText(text)
        pages.input:SetCursorPosition(#text)
    end
end

-- Whatever opens the game's chat box (Enter, Shift+Enter, /, R, a name click, another addon),
-- the phone takes the typing: a whisper opens that person's thread, typed text ("/") carries over.
-- Polled rather than hooked, so nothing runs inside the game's chat code. The game sets the box's
-- alpha itself and leaves it shown after it loses focus, so every frame a shown box is made
-- invisible and, once unfocused, hidden (else it would block clicks there). While the game
-- blocks addon chat its own box is shown and left to work.
local function takeTyping()
    if not pages then return end
    local open = locked()
    for box in pairs(gameBoxes) do
        -- IsShown/HasFocus can come back secret on this client, so they're checked in pcall.
        pcall(function()
            if not box:IsShown() then return end
            box:SetAlpha(open and 1 or 0)
            if not open and not box:HasFocus() then box:Hide() end
        end)
    end
    local eb = GetCurrentKeyBoardFocus()
    if open or not (eb and gameBoxes[eb]) then return end
    eb:SetAlpha(0)
    local ok = pcall(function()
        local kind, who, text = eb:GetAttribute("chatType"), eb:GetAttribute("tellTarget"), eb:GetText()
        local thread
        if (kind == "WHISPER" or kind == "BN_WHISPER") and who and who ~= "" then
            local bn = kind == "BN_WHISPER" and BNet_GetBNetIDAccount and BNet_GetBNetIDAccount(who)
            thread = getThread(apps.Messages, kind, who, bn)
        end
        startTyping(thread, text)
    end)
    if not ok then startTyping() end
end
CreateFrame("Frame"):SetScript("OnUpdate", takeTyping)

-- Chat addons that also take over the chat window. PhoneChat offers to turn them off
-- for this character (the game's addon list turns them back on).
local RIVALS = { "DaylightUI_Chat", "Prat-3.0", "Chattynator", "WIM", "Chatter", "Glass", "BasicChatMods" }

local function rivals()
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    local out = {}
    for _, name in ipairs(RIVALS) do if isLoaded(name) then out[#out + 1] = name end end
    return out
end

-- DisableAddOn's character argument is the player's GUID on this client; the name does nothing.
local rivalCard

local function buildRivalCard()
    local f = CreateFrame("Frame", "PhoneChatRivals", UIParent)
    f:SetSize(300, 176)
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:Hide()
    tinsert(UISpecialFrames, "PhoneChatRivals") -- Escape closes it
    roundRect(f, 18):Color(0.13, 0.13, 0.15, 0.98)
    f.text = text(f, labelFont)
    f.text:SetPoint("TOP", 0, -18)
    f.text:SetWidth(260)

    local function pill(label, x, y, w, template)
        local b = CreateFrame("Button", nil, f, template)
        b:SetSize(w, 30)
        b:SetPoint("BOTTOM", x, y)
        b.rr = roundRect(b, 15)
        local t = text(b, labelFont)
        t:SetPoint("CENTER")
        t:SetText(label)
        return b
    end
    local yes = pill("Turn off & reload", 0, 52, 268)
    yes:SetScript("OnClick", function()
        local disable = C_AddOns and C_AddOns.DisableAddOn or DisableAddOn
        local me = UnitGUID("player")
        for _, name in ipairs(f.names or {}) do disable(name, me) end
        ReloadUI()
    end)
    themed[#themed + 1] = function() yes.rr:Color(unpack(accent())) end
    local later = pill("Not now", -70, 16, 128)
    later.rr:Color(0.23, 0.23, 0.25)
    later:SetScript("OnClick", function() f:Hide() end)
    local never = pill("Don't ask again", 70, 16, 128)
    never.rr:Color(0.23, 0.23, 0.25)
    never:SetScript("OnClick", function()
        DB.ignoreRivals = true
        f:Hide()
    end)
    rivalCard = f
end

local function askRivals(names)
    rivalCard.names = names
    rivalCard.text:SetText("PhoneChat\n\n|cffc8c8cc" .. table.concat(names, ", ")
        .. " also changes the chat window. Turn it off for this character and reload?|r")
    rivalCard:Show()
end

---------------------------------------------------------------- theme

-- Game picture over the gradient: on the home page under the tiles, and on the closed phone icon's screen.
-- sz = { picture, 3D face, 3D body width, 3D body height, y offset }. No animations: they walk every region.
local function wallPic(parent, sz)
    local w = {}
    w.tex = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
    w.tex:SetSize(sz[1], sz[1])
    w.tex:SetPoint("CENTER", 0, sz[5])
    w.face = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
    w.face:SetSize(sz[1], sz[1])
    w.face:SetPoint("CENTER", 0, sz[5])
    local m = parent:CreateMaskTexture()
    m:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(w.face)
    w.face:AddMaskTexture(m)
    w.model = CreateFrame("PlayerModel", nil, parent)
    w.model:SetFrameLevel(parent:GetFrameLevel()) -- tiles and the badge sit above it
    w.model:SetPoint("CENTER", 0, sz[5])
    -- A model given its unit while hidden can come up blank, so it is set again whenever it appears.
    w.model:SetScript("OnShow", function(self)
        pcall(self.SetUnit, self, "player")
        if self.SetPortraitZoom then pcall(self.SetPortraitZoom, self, self.zoom or 0) end
    end)
    w.sz = sz
    return w
end

local function showWallPic(w)
    w.tex:Hide()
    w.face:Hide()
    w.model:Hide()
    local pic, sz = DB.wallPic, w.sz
    if pic == "class" then
        local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[select(2, UnitClass("player"))]
        if c then
            w.tex:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
            w.tex:SetTexCoord(unpack(c))
            w.tex:Show()
        end
    elseif pic == "icon" and DB.wallIcon then
        w.tex:SetTexture(DB.wallIcon)
        w.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        w.tex:Show()
    elseif pic == "face2d" then
        SetPortraitTexture(w.face, "player")
        w.face:Show()
    elseif pic == "face3d" or pic == "body3d" then
        local face = pic == "face3d"
        w.model:SetSize(face and sz[2] or sz[3], face and sz[2] or sz[4])
        w.model.zoom = face and 1 or 0
        w.model:Show()
        pcall(w.model.SetUnit, w.model, "player")
        if w.model.SetPortraitZoom then pcall(w.model.SetPortraitZoom, w.model, w.model.zoom) end
    end
end

local function refreshWallPic()
    if not (pages and pages.home and buzzBtn) then return end
    pages.wall = pages.wall or wallPic(pages.home, { 140, 170, 220, 330, 10 })
    buzzBtn.wall = buzzBtn.wall or wallPic(buzzBtn.screen, { 18, 22, 22, 44, 0 })
    showWallPic(pages.wall)
    showWallPic(buzzBtn.wall)
end

local function applyTheme()
    local wp = wallpaper()
    screen.rr:Gradient(wp.top, wp.bottom)
    idleScreen()
    refreshWallPic()
    for _, f in ipairs(themed) do f() end
    for _, app in ipairs(order) do
        for _, t in pairs(app.threads or {}) do
            for _, it in ipairs(t.list.items) do if not it.d.note then bubbleColor(it) end end
        end
        if app.list then
            for _, it in ipairs(app.list.items) do if not it.d.note then bubbleColor(it) end end
        end
    end
    if pages.jump then pages.jump.rr:Color(unpack(accent())) end
end

local function applyFont()
    local file, _, flags = ChatFontNormal:GetFont()
    chatFont:SetFont(file, DB.font, flags or "")
    for _, app in ipairs(order) do
        relayout(app)
        for _, t in pairs(app.threads or {}) do relayout(t) end
    end
end

-- Text and 3D models keep the size they were drawn at, so a new size redraws them: every font, every chat's
-- layout, and the wallpaper portrait.
local function applyScale()
    phone:SetScale(DB.scale)
    for _, f in ipairs({ smallFont, labelFont, titleFont, iconFont, iconSmallFont }) do f:SetFont(f:GetFont()) end
    applyFont()
    refreshWallPic()
end

---------------------------------------------------------------- widgets

local function switch(parent, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(44, 26)
    local track = roundRect(b, 13)
    local knob = circle(b, 22, 1, 1, 1, "OVERLAY")
    function b:Refresh()
        local on = get()
        if on then track:Color(unpack(accent())) else track:Color(0.28, 0.28, 0.30) end
        knob:ClearAllPoints()
        knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
    end
    b:SetScript("OnClick", function()
        set(not get())
        b:Refresh()
    end)
    themed[#themed + 1] = function() b:Refresh() end
    b:Refresh()
    return b
end

local function separator(f)
    local sep = f:CreateTexture(nil, "ARTWORK")
    sep:SetColorTexture(1, 1, 1, 0.08)
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", 14, 0)
    sep:SetPoint("TOPRIGHT")
end

local function row(sec, y, label, sep)
    local r = CreateFrame("Button", nil, sec)
    r:SetHeight(ROW)
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetPoint("TOPRIGHT", 0, -y)
    r.label = text(r, labelFont)
    r.label:SetPoint("LEFT", 14, 0)
    r.label:SetText(label)
    if sep then separator(r) end
    return r
end

local function valueText(r)
    local v = text(r, labelFont)
    v:SetTextColor(0.56, 0.56, 0.58)
    v:SetPoint("RIGHT", -14, 0)
    return v
end

-- Grouped settings section with a small caption above it, chained under the previous one.
local function section(content, prev, title, height)
    local cap = text(content, smallFont)
    cap:SetTextColor(0.56, 0.56, 0.58)
    cap:SetText(title:upper())
    if prev then cap:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 10, -18) else cap:SetPoint("TOPLEFT", content, "TOPLEFT", 22, -10) end
    local s = CreateFrame("Frame", nil, content)
    s:SetSize(SW - 24, height)
    s:SetPoint("TOPLEFT", cap, "BOTTOMLEFT", -10, -6)
    roundRect(s, 12):Color(0.11, 0.11, 0.12)
    return s
end

-- onRelease: apply only when the mouse is let go (the phone size, which would move the slider under the mouse).
local function slider(sec, y, label, minV, maxV, step, key, fmt, apply, onRelease)
    local holder = CreateFrame("Frame", nil, sec)
    holder:SetPoint("TOPLEFT", 0, -y)
    holder:SetPoint("TOPRIGHT", 0, -y)
    holder:SetHeight(56)
    if y > 0 then separator(holder) end
    local l = text(holder, labelFont)
    l:SetPoint("TOPLEFT", 14, -10)
    l:SetText(label)
    local v = text(holder, labelFont)
    v:SetTextColor(0.56, 0.56, 0.58)
    v:SetPoint("TOPRIGHT", -14, -10)
    local s = CreateFrame("Slider", nil, holder)
    s:SetOrientation("HORIZONTAL")
    s:SetHeight(20)
    s:SetPoint("BOTTOMLEFT", 14, 6)
    s:SetPoint("BOTTOMRIGHT", -14, 6)
    local width = SW - 24 - 28
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(0.30, 0.30, 0.32)
    track:SetHeight(4)
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    local fill = s:CreateTexture(nil, "ARTWORK")
    fill:SetHeight(4)
    fill:SetPoint("LEFT")
    s:SetThumbTexture(circle(s, 20, 1, 1, 1, "OVERLAY"))
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    local function show(val)
        v:SetText(fmt(val))
        fill:SetWidth(math.max(1, (val - minV) / (maxV - minV) * width))
    end
    s:SetScript("OnValueChanged", function(_, val)
        val = math.floor(val / step + 0.5) * step
        show(val)
        if not s.ready then return end
        DB[key] = val
        if apply and not onRelease then apply() end
    end)
    if onRelease then s:SetScript("OnMouseUp", function() apply() end) end
    s:SetValue(DB[key])
    show(DB[key])
    s.ready = true
    -- The value can change elsewhere (the phone's resize handles), so read it again whenever the page shows.
    holder:SetScript("OnShow", function()
        s.ready = false
        s:SetValue(DB[key])
        show(DB[key])
        s.ready = true
    end)
    themed[#themed + 1] = function() fill:SetColorTexture(unpack(accent())) end
    return s
end

-- Swatch size and the section height for count swatches: 30px up to 6, else 27px, 7 to a row.
local function swatchSize(count)
    if count <= 6 then return 30, 48 end
    local rows = math.ceil(count / 7)
    return 27, 18 + rows * 27 + (rows - 1) * 5
end

local function swatches(sec, list, key)
    local buttons = {}
    local function refresh() for i, b in ipairs(buttons) do b.ring:SetShown(DB[key] == i) end end
    local n = swatchSize(#list)
    local per = #list <= 6 and #list or 7
    for i, p in ipairs(list) do
        local b = CreateFrame("Button", nil, sec)
        b:SetSize(n, n)
        b:SetPoint("TOPLEFT", 14 + ((i - 1) % per) * (n + 2), -(9 + math.floor((i - 1) / per) * (n + 5)))
        b.ring = circle(b, n, 1, 1, 1, "BACKGROUND")
        b.ring:SetPoint("CENTER")
        circle(b, n - 4, 0.11, 0.11, 0.12, "BORDER"):SetPoint("CENTER")
        local c = p.top or p.color
        circle(b, n - 8, c[1], c[2], c[3], "ARTWORK"):SetPoint("CENTER")
        b:SetScript("OnClick", function()
            DB[key] = i
            refresh()
            applyTheme()
        end)
        buttons[i] = b
    end
    refresh()
end

local function header(p, title, backText, onBack)
    roundRect(p, SR):Color(0.02, 0.02, 0.03, 0.97)
    local back = CreateFrame("Button", nil, p)
    back:SetSize(80, 24)
    back:SetPoint("TOPLEFT", 14, -38)
    local t = text(back, labelFont)
    t:SetPoint("LEFT")
    t:SetText("< " .. backText)
    back:SetScript("OnClick", onBack)
    themed[#themed + 1] = function() t:SetTextColor(unpack(accent())) end
    local ttl = text(p, titleFont)
    ttl:SetPoint("TOP", 0, -42)
    ttl:SetWidth(110)
    ttl:SetWordWrap(false)
    ttl:SetText(title)
    local line = p:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 1, 1, 0.08)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 0, -68)
    line:SetPoint("TOPRIGHT", 0, -68)
    return ttl
end

---------------------------------------------------------------- phone models

-- Screen frame at (x, y) from the parent's top left, MODEL's screen size.
local function screenAt(parent, x, y)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(SW, SH)
    f:SetPoint("TOPLEFT", x, -y)
    f:SetFrameLevel(parent:GetFrameLevel() + 4)
    f.rr = roundRect(f, SR)
    return f
end

-- Frosted sky-blue shell: a pale rim under a see-through body (they add up where they overlap).
local function frosted(parent, r)
    roundRect(parent, r):Color(0.92, 0.97, 1, 0.35)
    local b = inset(parent, 2, r - 2)
    b.rr:Color(0.72, 0.86, 0.97, 0.40)
    return b
end

local function maskedIcon(parent, size, file, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetSize(size, size)
    t:SetTexture(file)
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local m = parent:CreateMaskTexture()
    m:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(t)
    t:AddMaskTexture(m)
    return t
end

-- The Skyborne cyclone, faint, filling a shell body.
local function swirl(body, size, alpha)
    local file = iconFile("Spell_Nature_Cyclone")
    if not file then return end
    local t = body:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    t:SetPoint("CENTER")
    t:SetTexture(file)
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    t:SetAlpha(alpha)
end

-- Glowing key at (x, y) from the parent's top left; a Button, so callers can give it OnClick.
local KEY_TINT = { 0.45, 0.85, 1 }
local function glowKey(parent, x, y, w, h, r, label, font, tint)
    tint = tint or KEY_TINT
    local lvl = parent:GetFrameLevel()
    local g = CreateFrame("Frame", nil, parent)
    g:SetSize(w + 6, h + 6)
    g:SetPoint("TOPLEFT", x - 3, -(y - 3))
    g:SetFrameLevel(lvl + 2)
    roundRect(g, r + 3):Color(tint[1], tint[2], tint[3], 0.16)
    local k = CreateFrame("Button", nil, parent)
    k:SetSize(w, h)
    k:SetPoint("TOPLEFT", x, -y)
    k:SetFrameLevel(lvl + 3)
    k.rr, k.tint = roundRect(k, r), tint
    k.rr:Color(tint[1], tint[2], tint[3], 0.55)
    if label then
        k.label = text(k, font or labelFont)
        k.label:SetPoint("CENTER")
        k.label:SetText(label)
        k.label:SetTextColor(0.04, 0.22, 0.38)
    end
    return k
end

-- Brief light-up, for clicks and for the real keyboard's keystrokes.
local function flashKey(k)
    k.rr:Color(0.85, 0.97, 1, 0.95)
    C_Timer.After(0.12, function() k.rr:Color(k.tint[1], k.tint[2], k.tint[3], k.alpha or 0.55) end)
end

-- Shared pieces of the phone models, in one table (a chunk may only hold 200 locals).
-- tap = the multi-tap in progress; keys = the T9 keypad's keys; shift = "#" pressed.
local PM = { tap = {}, keys = {}, shift = false, green = { 0.45, 0.95, 0.55 }, red = { 1, 0.50, 0.50 } }

-- Delete the character before the cursor (UTF-8 safe).
function PM.backspace(input)
    local t, pos = input:GetText(), input:GetCursorPosition()
    if pos == 0 then return end
    local s = pos -- back over UTF-8 continuation bytes to the start of the character
    while s > 1 and t:byte(s) >= 0x80 and t:byte(s) < 0xC0 do s = s - 1 end
    input:SetText(t:sub(1, s - 1) .. t:sub(pos + 1))
    input:SetCursorPosition(s - 1)
end

-- The phone's call keys: green sends what is typed (else opens Messages), red puts the phone away.
local function callKeys(k1, k2)
    k1:SetScript("OnClick", function(k)
        flashKey(k)
        local input = pages.input
        PM.tap.k = nil
        if input:GetText() ~= "" then input:GetScript("OnEnterPressed")(input) else openApp(apps.Messages) end
    end)
    k2:SetScript("OnClick", function(k) flashKey(k); phone:Hide() end)
end

-- Zephyr's keyboard: types into the reply box (opening Nearby from the home screen).
local KB_ROWS = { abc = { "qwertyuiop", "asdfghjkl", "zxcvbnm,.?" }, sym = { "1234567890", "@#$%&*-+(", ")!'\":;/=_?" } }
local kb = { keys = {}, shift = false, sym = false }

local function kbLabels()
    local rows = KB_ROWS[kb.sym and "sym" or "abc"]
    for _, k in ipairs(kb.keys) do if k.row then
        local c = rows[k.row]:sub(k.col, k.col)
        k.char = kb.shift and c:upper() or c
        k.label:SetText(k.char)
    end end
end

local function kbPress(k)
    flashKey(k)
    local input = pages.input
    if not input:HasFocus() then startTyping() end
    local a = k.action
    if a == "shift" or a == "sym" then
        kb[a] = not kb[a]
        return kbLabels()
    elseif a == "send" then
        return input:GetScript("OnEnterPressed")(input)
    elseif a == "del" then
        return PM.backspace(input)
    end
    input:Insert(a == "space" and " " or k.char)
    input:GetScript("OnTextChanged")(input, true) -- lets "/1 " switch app, as typing does
    if kb.shift and a ~= "space" then
        kb.shift = false
        kbLabels()
    end
end

-- Lights the on-screen key for a character typed on the real keyboard.
local function kbEcho(ch)
    for _, k in ipairs(kb.keys) do
        if (k.char and k.char:lower() == ch:lower()) or (k.action == "space" and ch == " ") then flashKey(k) end
    end
    for _, k in ipairs(PM.keys) do
        if k.cycle and ch ~= "" and k.cycle:find(ch:lower(), 1, true) then flashKey(k) end
    end
    PM.tap.k = nil -- real typing ends a multi-tap
end

-- The shared QWERTY (Zephyr's), x, y = its top left in parent. tint / lc = key colour and label colour.
function PM.qwerty(p, x0, y0, tint, lc)
    local function key(x, y, w, label, action, row, col)
        local k = glowKey(p, x0 + x, y0 + y, w, 24, 5, label, smallFont, tint)
        if lc then k.label:SetTextColor(lc[1], lc[2], lc[3]) end
        k.action, k.row, k.col = action, row, col
        k:SetScript("OnClick", kbPress)
        kb.keys[#kb.keys + 1] = k
    end
    for r = 1, 3 do
        for c = 1, 10 do
            if r == 2 and c == 10 then key(228, 28, 21, "del", "del")
            else key(12 + (c - 1) * 24, (r - 1) * 28, 21, "", nil, r, c) end
        end
    end
    key(12, 84, 40, "shift", "shift")
    key(55, 84, 36, "sym", "sym")
    key(94, 84, 108, "", "space")
    key(205, 84, 44, "send", "send")
    kbLabels()
end

-- Multi-tap T9: digit, its letters, then the digit again. Key 1 holds punctuation (with "/" for commands).
PM.PAD = { { "1", ".,?!/'-1", ".,?!/" }, { "2", "abc2", "abc" }, { "3", "def3", "def" }, { "4", "ghi4", "ghi" },
    { "5", "jkl5", "jkl" }, { "6", "mno6", "mno" }, { "7", "pqrs7", "pqrs" }, { "8", "tuv8", "tuv" },
    { "9", "wxyz9", "wxyz" }, { "*", nil, "del" }, { "0", " 0", "space" }, { "#", nil, "abc" } }

function PM.padLabels()
    for _, k in ipairs(PM.keys) do if k.action == "shift" then k.sub:SetText(PM.shift and "ABC" or "abc") end end
end

function PM.tapPress(k)
    flashKey(k)
    local input, tap = pages.input, PM.tap
    if not input:HasFocus() then startTyping() end
    if k.action == "del" then
        tap.k = nil
        return PM.backspace(input)
    elseif k.action == "shift" then
        PM.shift, tap.k = not PM.shift, nil
        return PM.padLabels()
    end
    local now = GetTime()
    if tap.k == k and now - tap.t < 1.0 then -- same key again: swap the last character for the next in its cycle
        tap.i = tap.i % #k.cycle + 1
        PM.backspace(input)
    else
        tap.i, tap.up, PM.shift = 1, PM.shift, false
        PM.padLabels()
    end
    local ch = k.cycle:sub(tap.i, tap.i)
    input:Insert(tap.up and ch:upper() or ch)
    input:GetScript("OnTextChanged")(input, true)
    tap.k, tap.t = k, now
end

-- Flat key (a plain rounded cell, no glow); same fields as glowKey's, so flashKey works.
function PM.flatKey(parent, x, y, w, h, r, label, font, tint)
    local k = CreateFrame("Button", nil, parent)
    k:SetSize(w, h)
    k:SetPoint("TOPLEFT", x, -y)
    k:SetFrameLevel(parent:GetFrameLevel() + 3)
    k.rr, k.tint, k.alpha = roundRect(k, r), tint, 0.92
    k.rr:Color(tint[1], tint[2], tint[3], 0.92)
    if label then
        k.label = text(k, font or labelFont)
        k.label:SetPoint("CENTER")
        k.label:SetText(label)
    end
    k:SetScript("OnMouseDown", function() k.rr:Color(1, 1, 1, 0.6) end)
    k:SetScript("OnMouseUp", function() k.rr:Color(tint[1], tint[2], tint[3], 0.92) end)
    return k
end

-- 4 x 3 T9 keypad at (x, y) in parent. opt.flat = flat cells, opt.font = digit font.
function PM.keypad(p, x, y, kw, kh, gx, gy, r, tint, lc, opt)
    opt = opt or {}
    lc = lc or { 0.04, 0.22, 0.38 }
    for i, d in ipairs(PM.PAD) do
        local px, py = x + ((i - 1) % 3) * (kw + gx), y + math.floor((i - 1) / 3) * (kh + gy)
        local k = (opt.flat and PM.flatKey or glowKey)(p, px, py, kw, kh, r, d[1], opt.font, tint)
        k.label:ClearAllPoints()
        k.label:SetPoint("CENTER", 0, kh * 0.15)
        k.label:SetTextColor(lc[1], lc[2], lc[3])
        k.sub = text(k, smallFont)
        k.sub:SetPoint("CENTER", 0, -kh * 0.28)
        k.sub:SetText(d[3])
        k.sub:SetTextColor(lc[1], lc[2], lc[3], 0.8)
        k.cycle, k.action = d[2], i == 10 and "del" or i == 12 and "shift" or nil
        k:SetScript("OnClick", PM.tapPress)
        PM.keys[#PM.keys + 1] = k
    end
end

-- Rounded slab (x, y from the parent's top left) at frame level +lvl; lvl 1-3 sit under the screen (+4).
function PM.slab(p, x, y, w, h, r, lvl, c, c2)
    local f = CreateFrame("Frame", nil, p)
    f:SetSize(w, h)
    f:SetPoint("TOPLEFT", x, -y)
    f:SetFrameLevel(p:GetFrameLevel() + lvl)
    f.rr = roundRect(f, r)
    if c2 then f.rr:Gradient(c, c2) else f.rr:Color(c[1], c[2], c[3], c[4]) end
    return f
end

-- A full-size frame above the screen's level: keys, buttons and emblems go on it.
function PM.deck(p)
    local d = CreateFrame("Frame", nil, p)
    d:SetAllPoints(p)
    d:SetFrameLevel(p:GetFrameLevel() + 20)
    return d
end

-- Round hardware button; rim and face are {r, g, b}. Dims while pressed.
function PM.round(d, x, y, size, rim, face, label, font)
    local b = CreateFrame("Button", nil, d)
    b:SetSize(size, size)
    b:SetPoint("TOPLEFT", x, -y)
    b:SetFrameLevel(d:GetFrameLevel() + 3)
    circle(b, size, rim[1], rim[2], rim[3], "BACKGROUND"):SetPoint("CENTER")
    b.face = circle(b, size - 6, face[1], face[2], face[3], "BORDER")
    b.face:SetPoint("CENTER")
    if label then
        b.label = text(b, font or smallFont)
        b.label:SetPoint("CENTER")
        b.label:SetText(label)
    end
    b:SetScript("OnMouseDown", function() b.face:SetVertexColor(0.65, 0.65, 0.65) end)
    b:SetScript("OnMouseUp", function() b.face:SetVertexColor(1, 1, 1) end)
    return b
end

-- Round emblem with a ring: the first icon (by name) this client has; nothing if none.
function PM.emblem(d, x, y, size, ring, ...)
    for i = 1, select("#", ...) do
        local file = iconFile((select(i, ...)))
        if file then
            local rg = circle(d, size + 6, ring[1], ring[2], ring[3], "BORDER")
            rg:SetPoint("TOPLEFT", x - 3, -(y - 3))
            maskedIcon(d, size, file, "ARTWORK"):SetPoint("TOPLEFT", x, -y)
            return
        end
    end
end

local function drawModern(p)
    roundRect(p, 42):Color(0.34, 0.34, 0.37)
    local body = inset(p, 2, 40)
    body.rr:Color(0.03, 0.03, 0.04)
    for _, b in ipairs({ { "LEFT", 110, 26 }, { "LEFT", 150, 26 }, { "RIGHT", 130, 44 } }) do
        local t = p:CreateTexture(nil, "BACKGROUND")
        t:SetColorTexture(0.34, 0.34, 0.37)
        t:SetSize(3, b[3])
        t:SetPoint(b[1] == "LEFT" and "TOPRIGHT" or "TOPLEFT", p, "TOP" .. b[1], 0, -b[2])
    end
    return inset(body, 8, 32)
end

-- Clamshell: screen shell, silver hinge with the cyclone emblem, keypad shell. Always open.
local function drawGale(p)
    local up = CreateFrame("Frame", nil, p)
    up:SetSize(W, 364)
    up:SetPoint("TOPLEFT")
    frosted(up, 42)
    local lo = CreateFrame("Frame", nil, p)
    lo:SetSize(W, 270)
    lo:SetPoint("BOTTOMLEFT")
    swirl(frosted(lo, 42), 190, 0.10)
    -- Nav row: soft keys either side of a round d-pad, then 4 x 3 keys.
    callKeys(glowKey(lo, 22, 31, 58, 20, 10, nil, nil, { 0.45, 0.95, 0.55 }),
        glowKey(lo, W - 80, 31, 58, 20, 10, nil, nil, { 1, 0.50, 0.50 }))
    local dpad = CreateFrame("Button", nil, lo) -- Home
    dpad:SetSize(54, 54)
    dpad:SetPoint("TOP", 0, -14)
    dpad:SetFrameLevel(lo:GetFrameLevel() + 3)
    local ring = circle(dpad, 54, 0.45, 0.85, 1, "BACKGROUND")
    ring:SetPoint("CENTER")
    ring:SetAlpha(0.30)
    local pad = circle(dpad, 32, 0.45, 0.85, 1, "BORDER")
    pad:SetPoint("CENTER")
    pad:SetAlpha(0.70)
    circle(dpad, 12, 1, 1, 1, "ARTWORK"):SetPoint("CENTER")
    PM.keypad(lo, 28, 78, 62, 34, 10, 8, 9)
    -- Hinge band (silver) over the gap between the shells, emblem on top.
    local hinge = CreateFrame("Frame", nil, p)
    hinge:SetSize(214, 22)
    hinge:SetPoint("TOP", 0, -360)
    hinge:SetFrameLevel(p:GetFrameLevel() + 6)
    roundRect(hinge, 11):Gradient({ 0.92, 0.95, 0.99 }, { 0.58, 0.65, 0.74 })
    local emb = CreateFrame("Frame", nil, p)
    emb:SetSize(36, 36)
    emb:SetPoint("CENTER", hinge, "CENTER")
    emb:SetFrameLevel(p:GetFrameLevel() + 8)
    circle(emb, 36, 0.86, 0.91, 0.97, "BACKGROUND"):SetPoint("CENTER")
    circle(emb, 30, 0.10, 0.28, 0.46, "BORDER"):SetPoint("CENTER")
    local file = iconFile("Spell_Nature_Cyclone")
    if file then maskedIcon(emb, 24, file, "ARTWORK"):SetPoint("CENTER") end
    return screenAt(up, 10, 10), dpad
end

-- Keyboard phone: earpiece, squarer screen, call keys around a cyclone trackball (Home), full keyboard.
local function drawZephyr(p)
    swirl(frosted(p, 36), 230, 0.12)
    local ear = CreateFrame("Frame", nil, p)
    ear:SetSize(60, 6)
    ear:SetPoint("TOP", 0, -11)
    ear:SetFrameLevel(p:GetFrameLevel() + 3)
    roundRect(ear, 3):Color(0.10, 0.20, 0.32, 0.8)
    local top = 26 + SH -- below the screen
    callKeys(glowKey(p, 18, top + 18, 62, 24, 10, nil, nil, { 0.45, 0.95, 0.55 }),
        glowKey(p, W - 80, top + 18, 62, 24, 10, nil, nil, { 1, 0.50, 0.50 }))
    local ball = CreateFrame("Button", nil, p) -- Home
    ball:SetSize(42, 42)
    ball:SetPoint("TOP", 0, -(top + 9))
    ball:SetFrameLevel(p:GetFrameLevel() + 5)
    local ring = circle(ball, 42, 0.45, 0.85, 1, "BACKGROUND")
    ring:SetPoint("CENTER")
    ring:SetAlpha(0.45)
    local file = iconFile("Spell_Nature_Cyclone")
    if file then maskedIcon(ball, 32, file, "ARTWORK"):SetPoint("CENTER") end
    PM.qwerty(p, 0, top + 62)
    return screenAt(p, 10, 26), ball
end

-- Forsaken: candybar brick, pill nav key, bone T9 keys, sickly green glow.
function PM.drawBlight(p)
    local d = PM.deck(p)
    PM.slab(p, 0, 0, W, H, 38, 1, { 0.55, 0.90, 0.25, 0.55 })
    PM.slab(p, 3, 3, W - 6, H - 6, 35, 2, { 0.34, 0.40, 0.35 }, { 0.17, 0.21, 0.18 })
    PM.slab(p, 4, 46, W - 8, SH + 12, 12, 3, { 0.03, 0.05, 0.03 }) -- recessed bezel
    PM.emblem(d, (W - 28) / 2, 12, 28, { 0.55, 0.90, 0.25 }, "Achievement_Character_Undead_Male", "Spell_Shadow_RaiseDead")
    local ny = 52 + SH + 14
    local nav = PM.flatKey(d, (W - 96) / 2, ny, 96, 30, 15, nil, nil, { 0.20, 0.25, 0.21 })
    callKeys(glowKey(d, 22, ny + 3, 50, 24, 10, nil, nil, PM.green), glowKey(d, W - 72, ny + 3, 50, 24, 10, nil, nil, PM.red))
    PM.keypad(d, 27, ny + 44, 64, 32, 8, 6, 10, { 0.93, 0.90, 0.78 }, { 0.20, 0.20, 0.14 }, { flat = true })
    return screenAt(p, 10, 52), nav
end

-- Night Elf: slim flip shown open; silver-lilac hinge with a moon; flat etched keypad.
function PM.drawMoonwell(p)
    local d = PM.deck(p)
    local lav = { 0.72, 0.64, 0.95, 0.55 }
    PM.slab(p, 0, 0, W, 352, 24, 1, lav)
    PM.slab(p, 2, 2, W - 4, 348, 22, 2, { 0.34, 0.16, 0.56 }, { 0.17, 0.11, 0.42 })
    PM.slab(p, 0, 352, W, H - 352, 24, 1, lav)
    PM.slab(p, 2, 352, W - 4, H - 354, 22, 2, { 0.30, 0.14, 0.52 }, { 0.14, 0.09, 0.36 })
    PM.slab(p, 6, 22, W - 12, SH + 8, 8, 3, { 0.04, 0.02, 0.10 })
    PM.slab(p, (W - 48) / 2, 9, 48, 5, 2, 3, { 0.12, 0.06, 0.25 }) -- earpiece
    PM.slab(p, 20, 340, W - 40, 26, 13, 3, { 0.93, 0.92, 1.0 }, { 0.62, 0.58, 0.78 }) -- hinge
    PM.emblem(d, (W - 26) / 2, 340, 26, { 0.80, 0.76, 0.95 }, "Spell_Nature_StarFall", "Ability_Druid_Eclipse", "Spell_Nature_MoonGlow")
    local ring = PM.round(d, (W - 44) / 2, 378, 44, { 0.88, 0.88, 0.97 }, { 0.42, 0.36, 0.62 })
    callKeys(glowKey(d, 20, 388, 58, 24, 10, nil, nil, PM.green), glowKey(d, W - 78, 388, 58, 24, 10, nil, nil, PM.red))
    PM.slab(p, 22, 436, 218, 138, 8, 3, { 0.62, 0.38, 1.0 }) -- violet shows through the 2px gaps as etched lines
    PM.keypad(d, 24, 438, 70, 32, 2, 2, 4, { 0.07, 0.04, 0.16 }, { 0.80, 0.60, 1.0 }, { flat = true })
    return screenAt(p, 10, 26), ring
end

-- Human: swivel messenger; gold-trimmed screen panel, gold swivel pin (Home), shoulder call keys, QWERTY.
function PM.drawLionheart(p)
    local d = PM.deck(p)
    local gold = { 0.95, 0.78, 0.30 }
    PM.slab(p, 0, 0, W, H, 34, 1, { 0.20, 0.34, 0.80 }, { 0.06, 0.10, 0.38 })
    PM.slab(p, 7, 40, W - 14, SH + 37, 14, 2, gold, { 0.70, 0.52, 0.16 })
    PM.slab(p, 10, 43, W - 20, SH + 31, 12, 3, { 0.03, 0.05, 0.14 })
    PM.emblem(d, (W - 24) / 2, 8, 24, gold, "INV_BannerPVP_02", "Achievement_Character_Human_Male")
    callKeys(glowKey(d, 20, 10, 60, 20, 8, nil, nil, PM.green), glowKey(d, W - 80, 10, 60, 20, 8, nil, nil, PM.red))
    local pin = PM.round(d, W - 37, 48 + SH + 2, 22, gold, { 0.80, 0.14, 0.24 })
    PM.qwerty(d, 5, 48 + SH + 42, { 1.0, 0.93, 0.70 }, { 0.10, 0.14, 0.40 })
    return screenAt(p, 15, 48), pin
end

-- Gnome: PDA with a big screen, brass trim, stylus, four round buttons.
function PM.drawCogwork(p)
    local d = PM.deck(p)
    local brass = { 0.82, 0.62, 0.26 }
    PM.slab(p, 206, 0, 12, 44, 5, 1, brass, { 0.55, 0.38, 0.12 }) -- stylus
    PM.slab(p, 0, 16, W, H - 16, 28, 2, { 0.10, 0.46, 0.50 }, { 0.04, 0.24, 0.28 })
    PM.slab(p, 5, 51, W - 10, SH + 10, 8, 3, brass, { 0.60, 0.42, 0.16 }) -- brass screen surround
    PM.emblem(d, (W - 26) / 2, 22, 26, brass, "INV_Gizmo_02", "Trade_Engineering")
    local by = 56 + SH + 18
    local face = { 0.06, 0.22, 0.25 }
    local x = 38
    for _, name in ipairs({ "Messages", "Party" }) do
        local b = PM.round(d, x, by + 5, 38, brass, face, name == "Messages" and "Msg" or name)
        b:SetScript("OnClick", function() if apps[name] then openApp(apps[name]) end end)
        x = x + 46
    end
    local home = PM.round(d, x, by, 48, brass, { 0.55, 0.38, 0.14 }, nil)
    local gear = iconFile("INV_Misc_Gear_01") or iconFile("Trade_Engineering")
    if gear then maskedIcon(home, 30, gear, "ARTWORK"):SetPoint("CENTER") else
        home.label = text(home, smallFont)
        home.label:SetPoint("CENTER")
        home.label:SetText("Home")
    end
    local g = PM.round(d, x + 56, by + 5, 38, brass, face, "Guild")
    g:SetScript("OnClick", function() if apps.Guild then openApp(apps.Guild) end end)
    return screenAt(p, 10, 56), home
end

-- Dwarf: rugged brick with rubber bumpers, rivets, antenna, side push-to-talk bar, chunky keys.
function PM.drawAnvil(p)
    local d = PM.deck(p)
    local bw, steel = W - 14, { 0.60, 0.61, 0.65 } -- body width; the PTT bar sticks out beyond it
    PM.slab(p, bw - 52, 0, 16, 30, 7, 1, steel) -- antenna
    PM.slab(p, 0, 14, bw, H - 14, 28, 2, { 0.66, 0.46, 0.24 }, { 0.34, 0.24, 0.14 })
    PM.slab(p, 4, 60, bw - 8, SH + 8, 8, 3, { 0.07, 0.06, 0.06 })
    for _, c in ipairs({ { 0, 14 }, { bw - 46, 14 }, { 0, H - 46 }, { bw - 46, H - 46 } }) do
        PM.slab(p, c[1], c[2], 46, 46, 20, 3, { 0.09, 0.09, 0.10 }) -- rubber bumper
        circle(d, 6, 0.62, 0.63, 0.66, "ARTWORK"):SetPoint("TOPLEFT", c[1] + 20, -(c[2] + 20)) -- rivet
    end
    PM.emblem(d, (bw - 28) / 2, 22, 28, { 0.80, 0.52, 0.24 }, "Achievement_Character_Dwarf_Male", "Trade_Mining")
    PM.flatKey(d, bw, 140, W - bw, 100, 6, nil, nil, steel):SetScript("OnClick", function() startTyping() end)
    local ny = 64 + SH + 10
    local home = PM.round(d, (bw - 54) / 2, ny, 54, { 0.78, 0.80, 0.85 }, { 0.42, 0.44, 0.48 })
    callKeys(glowKey(d, 24, ny + 11, 60, 32, 12, nil, nil, PM.green), glowKey(d, bw - 84, ny + 11, 60, 32, 12, nil, nil, PM.red))
    PM.keypad(d, 28, ny + 68, 62, 34, 8, 6, 4, { 0.74, 0.76, 0.80 }, { 0.12, 0.12, 0.15 }, { flat = true })
    return screenAt(p, 8, 64), home
end

-- Orc: field radio. Channel knob cycles apps, big red push-to-talk on the side, iron stamped Home.
function PM.drawWarcry(p)
    local d = PM.deck(p)
    local bw, iron = W - 18, { 0.40, 0.41, 0.44 }
    PM.slab(p, 30, 0, 8, 62, 4, 1, iron) -- antenna
    PM.slab(p, 8, 40, 10, 22, 4, 1, iron) -- spikes
    PM.slab(p, bw - 18, 40, 10, 22, 4, 1, iron)
    PM.slab(p, 0, 56, bw, H - 56, 26, 1, iron)
    PM.slab(p, 4, 60, bw - 8, H - 64, 22, 2, { 0.40, 0.24, 0.13 }, { 0.22, 0.12, 0.07 })
    PM.slab(p, 4, 92, bw - 8, SH + 8, 6, 3, { 0.08, 0.07, 0.07 })
    PM.emblem(d, (bw - 26) / 2, 62, 26, iron, "INV_BannerPVP_01", "Achievement_Character_Orc_Male")
    for i = 0, 4 do PM.slab(p, 20, 448 + i * 10, 120, 5, 2, 3, { 0.10, 0.06, 0.04 }) end -- speaker slots
    local knob = PM.round(d, 190, 18, 40, iron, { 0.58, 0.58, 0.62 }, "CH")
    knob.label:SetTextColor(0.12, 0.12, 0.14)
    knob:SetScript("OnClick", function()
        local list = {}
        for _, a in ipairs(order) do if not (a.settings or a.readonly or cfg(a).hidden) then list[#list + 1] = a end end
        if #list == 0 then return end
        local at = 0
        if page == "chat" then for i, a in ipairs(list) do if a == current then at = i end end end
        openApp(list[at % #list + 1])
    end)
    PM.flatKey(d, bw, 150, W - bw, 100, 8, nil, nil, { 0.82, 0.10, 0.08 }):SetScript("OnClick", function() startTyping() end)
    local home = PM.round(d, 166, 446, 60, iron, { 0.52, 0.53, 0.57 }, "HOME")
    home.label:SetTextColor(0.12, 0.12, 0.14)
    for _, x in ipairs({ 14, bw - 22 }) do circle(d, 8, 0.50, 0.51, 0.54, "ARTWORK"):SetPoint("TOPLEFT", x, -(H - 22)) end
    return screenAt(p, 6, 96), home
end

-- Tauren: big-button phone; turquoise and green totem bands, huge keys.
function PM.drawTotem(p)
    local d = PM.deck(p)
    local tq, gr = { 0.15, 0.78, 0.72 }, { 0.30, 0.62, 0.22 }
    PM.slab(p, 0, 0, W, H, 34, 1, { 0.46, 0.29, 0.16 }, { 0.26, 0.15, 0.08 })
    PM.slab(p, 11, 46, W - 22, SH + 8, 10, 3, { 0.08, 0.05, 0.04 })
    PM.slab(p, 14, 5, W - 28, 5, 2, 3, tq)
    PM.slab(p, 14, 12, W - 28, 3, 1, 3, gr)
    for i = 0, 10 do PM.slab(p, 21 + i * 22, H - 30, 10, 10, 2, 3, i % 2 == 0 and tq or gr) end
    PM.slab(p, 14, H - 16, W - 28, 5, 2, 3, tq)
    PM.emblem(d, (W - 22) / 2, 19, 22, tq, "Achievement_Character_Tauren_Male", "Spell_Nature_EarthBindTotem")
    local home = PM.round(d, (W - 52) / 2, 342, 52, tq, { 0.20, 0.45, 0.40 })
    callKeys(glowKey(d, 20, 351, 74, 34, 14, nil, nil, PM.green), glowKey(d, W - 94, 351, 74, 34, 14, nil, nil, PM.red))
    PM.keypad(d, 14, 406, 76, 48, 8, 6, 12, { 0.95, 0.88, 0.70 }, { 0.25, 0.12, 0.05 }, { flat = true, font = iconFont })
    return screenAt(p, 15, 50), home
end

-- Troll: slider shown open. Screen part over the keypad part, steel rails between, bone teeth on top.
function PM.drawVoodoo(p)
    local d = PM.deck(p)
    PM.slab(p, 4, 330, W - 8, H - 330, 26, 1, { 0.42, 0.18, 0.58 }, { 0.17, 0.07, 0.30 })
    PM.slab(p, 0, 0, W, 368, 28, 2, { 0.10, 0.50, 0.46 }, { 0.04, 0.24, 0.28 })
    PM.slab(p, 8, 48, W - 16, SH + 8, 8, 3, { 0.03, 0.07, 0.08 })
    for i = 0, 9 do PM.slab(p, 20 + i * 24, 6, 10, 12, 4, 3, { 0.92, 0.90, 0.80 }) end -- teeth
    for _, x in ipairs({ 34, W - 46 }) do PM.slab(p, x, 368, 12, 22, 3, 3, { 0.78, 0.80, 0.85 }, { 0.40, 0.42, 0.48 }) end -- rails
    PM.emblem(d, (W - 22) / 2, 22, 22, { 0.62, 0.30, 0.85 }, "Achievement_Character_Troll_Male", "INV_Misc_Bone_ElfSkull_01")
    local home = PM.round(d, (W - 44) / 2, 392, 44, { 0.92, 0.90, 0.80 }, { 0.40, 0.16, 0.56 })
    callKeys(glowKey(d, 26, 402, 64, 26, 10, nil, nil, PM.green), glowKey(d, W - 90, 402, 64, 26, 10, nil, nil, PM.red))
    PM.keypad(d, 32, 446, 62, 32, 8, 6, 8, { 0.92, 0.90, 0.80 }, { 0.30, 0.12, 0.45 }, { flat = true })
    return screenAt(p, 12, 52), home
end

-- sw, sh = screen size; wall, acc = suggested WALLPAPERS / ACCENTS index (nil: leave the player's).
MODELS = {
    { key = "modern", name = "Modern", w = 262, h = 540, sw = 242, sh = 520, draw = drawModern },
    { key = "gale", name = "Gale (Skyborne)", w = 262, h = 650, sw = 242, sh = 340, sr = 16, draw = drawGale, wall = 7, acc = 7 },
    { key = "zephyr", name = "Zephyr (Skyborne)", w = 262, h = 520, sw = 242, sh = 300, sr = 10, draw = drawZephyr, wall = 7, acc = 7 },
    { key = "blight", name = "Blight (Forsaken)", w = 262, h = 584, sw = 242, sh = 300, sr = 6, draw = PM.drawBlight, wall = 8, acc = 8 },
    { key = "moonwell", name = "Moonwell (Night Elf)", w = 262, h = 600, sw = 242, sh = 300, sr = 12, draw = PM.drawMoonwell, wall = 9, acc = 9 },
    { key = "lionheart", name = "Lionheart (Human)", w = 272, h = 546, sw = 242, sh = 320, sr = 14, draw = PM.drawLionheart, wall = 10, acc = 10 },
    { key = "cogwork", name = "Cogwork (Gnome)", w = 262, h = 524, sw = 242, sh = 380, sr = 6, draw = PM.drawCogwork, wall = 11, acc = 11 },
    { key = "anvil", name = "Anvil (Dwarf)", w = 272, h = 644, sw = 242, sh = 300, sr = 8, draw = PM.drawAnvil, wall = 12, acc = 12 },
    { key = "warcry", name = "Warcry (Orc)", w = 272, h = 534, sw = 242, sh = 340, sr = 8, draw = PM.drawWarcry, wall = 13, acc = 13 },
    { key = "totem", name = "Totem (Tauren)", w = 272, h = 650, sw = 242, sh = 280, sr = 10, draw = PM.drawTotem, wall = 14, acc = 14 },
    { key = "voodoo", name = "Voodoo (Troll)", w = 266, h = 614, sw = 242, sh = 300, sr = 10, draw = PM.drawVoodoo, wall = 15, acc = 15 },
}

---------------------------------------------------------------- build

local function updateStatus()
    pages.clock:SetText(date("%H:%M"))
    local _, _, home = GetNetStats()
    local bars = home < 100 and 4 or home < 200 and 3 or home < 400 and 2 or 1
    for i, t in ipairs(pages.bars) do t:SetAlpha(i <= bars and 1 or 0.3) end
end

local function buildBuzz()
    buzzBtn = CreateFrame("Button", "PhoneChatBuzz", UIParent)
    buzzBtn:SetSize(30, 54)
    buzzBtn:SetFrameStrata("MEDIUM")
    buzzBtn:SetClampedToScreen(true)
    buzzBtn:SetMovable(true)
    buzzBtn:RegisterForDrag("LeftButton")
    local p = DB.pos
    if p then buzzBtn:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else buzzBtn:SetPoint("BOTTOMRIGHT", -24, 230) end
    roundRect(buzzBtn, 9):Color(0.32, 0.32, 0.35)
    local bezel = inset(buzzBtn, 1.5, 8)
    bezel.rr:Color(0.05, 0.05, 0.06)
    buzzBtn.screen = inset(bezel, 2.5, 6)
    buzzBtn.badge = badge(buzzBtn)
    buzzBtn.badge:SetPoint("CENTER", buzzBtn, "TOPRIGHT", -2, -2)
    buzzBtn:SetScript("OnClick", PhoneChat_Toggle)
    buzzBtn:SetScript("OnDragStart", function(self) if not DB.locked then self:StartMoving() end end)
    buzzBtn:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        DB.pos = { point, rel, x, y }
    end)
    buzzBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Phone")
        GameTooltip:AddLine(DB.locked and "Click to open." or "Click to open, drag to move.", 1, 1, 1)
        GameTooltip:Show()
    end)
    buzzBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    shake = buzzBtn:CreateAnimationGroup()
    for i, x in ipairs({ 3, -6, 6, -6, 6, -6, 6, -3 }) do
        local t = shake:CreateAnimation("Translation")
        t:SetOffset(x, 0)
        t:SetDuration(0.035)
        t:SetOrder(i)
    end
end

local function buildToast()
    toast = CreateFrame("Button", "PhoneChatToast", UIParent)
    toast:SetSize(250, 62)
    toast:SetFrameStrata("DIALOG")
    toast:SetClampedToScreen(true)
    toast:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    toast:Hide()
    roundRect(toast, 16):Color(0.13, 0.13, 0.15, 0.96)
    toast.icon = appIcon(toast, 34)
    toast.icon:SetPoint("LEFT", 12, 0)
    toast.title = text(toast, smallFont)
    toast.title:SetTextColor(0.6, 0.6, 0.63)
    toast.title:SetPoint("TOPLEFT", toast.icon, "TOPRIGHT", 10, 2)
    local when = text(toast, smallFont)
    when:SetTextColor(0.6, 0.6, 0.63)
    when:SetPoint("TOPRIGHT", -12, -10)
    when:SetText("now")
    toast.body = text(toast, labelFont)
    toast.body:SetPoint("TOPLEFT", toast.title, "BOTTOMLEFT", 0, -3)
    toast.body:SetWidth(182)
    toast.body:SetJustifyH("LEFT")
    toast.body:SetMaxLines(2)
    toast.fade = toast:CreateAnimationGroup()
    local a = toast.fade:CreateAnimation("Alpha")
    a:SetFromAlpha(0)
    a:SetToAlpha(1)
    a:SetDuration(0.2)
    -- Left click opens the chat, right click dismisses.
    toast:SetScript("OnClick", function(self, button)
        self:Hide()
        if button == "LeftButton" and self.app then
            openApp(self.app)
            phone:Show()
        end
    end)
end

-- Wallpaper icon picker: every macro icon, one reused page of buttons (the phone already has ~5700 regions).
local function buildIconPicker()
    local ip = pages.icons
    header(ip, "Icon", "Settings", function() showPage("settings") end)
    local COLS, ROWS, CELL, GAP = 6, 7, 34, 4
    local PER = COLS * ROWS
    local list, first = nil, 1
    local function load()
        list = {}
        local function add(v)
            if type(v) == "string" and not v:find("\\", 1, true) then v = "Interface\\Icons\\" .. v end
            list[#list + 1] = v
        end
        if GetMacroIcons then
            for _, fn in ipairs({ GetMacroIcons, GetMacroItemIcons }) do
                local t = {}
                pcall(fn, t)
                for _, v in ipairs(t) do add(v) end
            end
        elseif GetNumMacroIcons and GetMacroIconInfo then
            for i = 1, GetNumMacroIcons() do
                local v = GetMacroIconInfo(i)
                if v then add(v) end
            end
        end
    end
    local info = text(ip, smallFont)
    info:SetPoint("TOP", 0, -(78 + ROWS * (CELL + GAP) + 16))
    local btns = {}
    local function fill()
        if not list then load() end
        for i = 1, PER do
            local v = list[first + i - 1]
            local b = btns[i]
            b.file = v
            if v then b.tex:SetTexture(v) end
            b:SetShown(v ~= nil)
        end
        info:SetText(#list == 0 and "No icons" or (math.ceil(first / PER) .. " / " .. math.ceil(#list / PER)))
    end
    local function turn(d)
        local n = first + d * PER
        if n < 1 or n > #list then return end
        first = n
        fill()
    end
    for i = 1, PER do
        local b = CreateFrame("Button", nil, ip)
        b:SetSize(CELL, CELL)
        b:SetPoint("TOPLEFT", (SW - (COLS * (CELL + GAP) - GAP)) / 2 + ((i - 1) % COLS) * (CELL + GAP),
            -(78 + math.floor((i - 1) / COLS) * (CELL + GAP)))
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
        b:SetScript("OnClick", function(self)
            if not self.file then return end
            DB.wallIcon, DB.wallPic = self.file, "icon"
            refreshWallPic()
            showPage("settings")
        end)
        btns[i] = b
    end
    for _, s in ipairs({ { "<", -1, -60 }, { ">", 1, 60 } }) do
        local nb = CreateFrame("Button", nil, ip)
        nb:SetSize(40, 24)
        nb:SetPoint("TOP", s[3], -(78 + ROWS * (CELL + GAP) + 10))
        local t = text(nb, labelFont)
        t:SetPoint("CENTER")
        t:SetText(s[1])
        themed[#themed + 1] = function() t:SetTextColor(unpack(accent())) end
        nb:SetScript("OnClick", function() turn(s[2]) end)
    end
    ip:EnableMouseWheel(true)
    ip:SetScript("OnMouseWheel", function(_, d) turn(-d) end)
    ip:SetScript("OnShow", fill)
end

local function buildSettings()
    local p = pages.settings
    header(p, "Settings", "Home", goHome)
    local sf = CreateFrame("ScrollFrame", nil, p)
    sf:SetPoint("TOPLEFT", 0, -70)
    sf:SetSize(SW, SH - 92)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(SW, 1)
    sf:SetScrollChild(content)
    local maxScroll = 0
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d)
        self:SetVerticalScroll(math.max(0, math.min(maxScroll, self:GetVerticalScroll() - d * 40)))
    end)

    -- One "Theme" row here; the phone models get their own page.
    local phoneSec = section(content, nil, "Phone", ROW)
    local themeRow = row(phoneSec, 0, "Theme")
    valueText(themeRow):SetText(MODEL.name .. "  >")
    themeRow:SetScript("OnClick", function() showPage("themes") end)

    local tp = pages.themes
    header(tp, "Themes", "Settings", function() showPage("settings") end)
    local tsf = CreateFrame("ScrollFrame", nil, tp)
    tsf:SetPoint("TOPLEFT", 0, -70)
    tsf:SetSize(SW, SH - 92)
    local tc = CreateFrame("Frame", nil, tsf)
    tc:SetSize(SW, 10 + 36 + ROW * #MODELS + 20)
    tsf:SetScrollChild(tc)
    local tMax = math.max(0, tc:GetHeight() - tsf:GetHeight())
    tsf:EnableMouseWheel(true)
    tsf:SetScript("OnMouseWheel", function(self, d)
        self:SetVerticalScroll(math.max(0, math.min(tMax, self:GetVerticalScroll() - d * 40)))
    end)
    local modelSec = section(tc, nil, "Phone", ROW * #MODELS)
    for i, m in ipairs(MODELS) do
        local r = row(modelSec, (i - 1) * ROW, m.name, i > 1)
        local v = valueText(r)
        v:SetText(m.key == MODEL.key and "Selected" or "")
        themed[#themed + 1] = function() v:SetTextColor(unpack(accent())) end
        r:SetScript("OnClick", function()
            if m.key == MODEL.key then return end
            DB.model = m.key
            DB.wallpaper = m.wall or DB.wallpaper
            DB.accent = m.acc or DB.accent
            ReloadUI()
        end)
    end
    local appsSec = section(content, phoneSec, "Apps", ROW)
    local displayH = 112 + ROW * 2 + 30
    local display = section(content, appsSec, "Display", displayH)
    slider(display, 0, "Phone size", 0.7, 1.4, 0.05, "scale",
        function(v) return math.floor(v * 100 + 0.5) .. "%" end, applyScale, true)
    local lsr = row(display, 56, "Lock phone size", true)
    switch(lsr, function() return DB.lockSize end, function(v)
        DB.lockSize = v
        if pages.applySizeLock then pages.applySizeLock() end -- the resize handles, made at login
    end):SetPoint("RIGHT", -12, 0)
    slider(display, 56 + ROW, "Text size", 10, 18, 1, "font", function(v) return v end, applyFont)
    local slr = row(display, 112 + ROW, "Slide in when opened", true)
    switch(slr, function() return DB.slide end, function(v) DB.slide = v end):SetPoint("RIGHT", -12, 0)
    local slideNote = text(display, smallFont)
    slideNote:SetTextColor(0.56, 0.56, 0.58)
    slideNote:SetPoint("TOPLEFT", 14, -(112 + ROW * 2))
    slideNote:SetWidth(SW - 52)
    slideNote:SetJustifyH("LEFT")
    slideNote:SetText("Warning: the slide freezes the game for about 80-100 ms each time the phone opens.")
    local _, swatchH = swatchSize(#WALLPAPERS)
    local wallH = swatchH + ROW * 3
    local wall = section(content, display, "Wallpaper", wallH)
    swatches(wall, WALLPAPERS, "wallpaper")
    local WALL_PICS = { { "none", "None" }, { "class", "Class icon" }, { "face2d", "Face" }, { "face3d", "Face (3D)" },
        { "body3d", "Body (3D)" }, { "icon", "Chosen icon" } }
    local pr = row(wall, swatchH, "Picture", true)
    local pv = valueText(pr)
    local function showPic()
        local name = "None"
        for _, w in ipairs(WALL_PICS) do if w[1] == DB.wallPic then name = w[2] end end
        pv:SetText(name .. "  >")
    end
    pr:SetScript("OnClick", function()
        local n = 1
        for i, w in ipairs(WALL_PICS) do if w[1] == DB.wallPic then n = i end end
        DB.wallPic = WALL_PICS[n % #WALL_PICS + 1][1]
        showPic()
        refreshWallPic()
    end)
    local ir = row(wall, swatchH + ROW, "Choose icon", true)
    valueText(ir):SetText(">")
    ir:SetScript("OnClick", function() showPage("icons") end)
    local cr = row(wall, swatchH + ROW * 2, "Class colour", true)
    switch(cr, function() return DB.wallClassColor end, function(v)
        DB.wallClassColor = v
        applyTheme()
    end):SetPoint("RIGHT", -12, 0)
    buildIconPicker()
    local acc = section(content, wall, "Accent color", select(2, swatchSize(#ACCENTS)))
    swatches(acc, ACCENTS, "accent")
    local alerts = section(content, acc, "Alerts", ROW * 7 + 56)
    local sr = row(alerts, 0, "Buzz sound")
    local sv = valueText(sr)
    local function showSound()
        local s = sounds[DB.sound]
        sv:SetText((s and s[1] or "None") .. "  >")
    end
    sr:SetScript("OnClick", function()
        if #sounds > 0 then DB.sound = DB.sound % #sounds + 1 end
        showSound()
        playSound()
    end)
    showSound()
    slider(alerts, ROW, "Preview time", 0, 10, 1, "preview", function(v) return v == 0 and "Off" or (v .. " s") end)
    local lr = row(alerts, ROW + 56, "Lock phone icon", true)
    switch(lr, function() return DB.locked end, function(v) DB.locked = v end):SetPoint("RIGHT", -12, 0)
    local nr = row(alerts, ROW * 2 + 56, "Alert on my name", true)
    switch(nr, function() return DB.alertName end, function(v)
        DB.alertName = v
        rebuildWords()
    end):SetPoint("RIGHT", -12, 0)
    local kr = row(alerts, ROW * 3 + 56, "Keywords", true)
    local kb = CreateFrame("EditBox", nil, kr)
    kb:SetSize(118, 24)
    kb:SetPoint("RIGHT", -10, 0)
    roundRect(kb, 8):Color(0.2, 0.2, 0.22)
    kb:SetFontObject(smallFont)
    kb:SetTextInsets(8, 8, 0, 0)
    kb:SetAutoFocus(false)
    kb:SetMaxLetters(120)
    kb:SetText(DB.keywords)
    kb:SetScript("OnTextChanged", function(self, user)
        if user then
            DB.keywords = self:GetText()
            rebuildWords()
        end
    end)
    kb:SetScript("OnEnterPressed", kb.ClearFocus)
    kb:SetScript("OnEscapePressed", kb.ClearFocus)
    -- Same box again for the words that hide a message.
    local hr = row(alerts, ROW * 4 + 56, "Hide words", true)
    local hb = CreateFrame("EditBox", nil, hr)
    hb:SetSize(118, 24)
    hb:SetPoint("RIGHT", -10, 0)
    roundRect(hb, 8):Color(0.2, 0.2, 0.22)
    hb:SetFontObject(smallFont)
    hb:SetTextInsets(8, 8, 0, 0)
    hb:SetAutoFocus(false)
    hb:SetMaxLetters(120)
    hb:SetText(DB.hideWords)
    hb:SetScript("OnTextChanged", function(self, user)
        if user then
            DB.hideWords = self:GetText()
            rebuildWords()
        end
    end)
    hb:SetScript("OnEnterPressed", hb.ClearFocus)
    hb:SetScript("OnEscapePressed", hb.ClearFocus)
    local sr2 = row(alerts, ROW * 5 + 56, "Block gold sellers", true)
    switch(sr2, function() return DB.spamFilter end, function(v) DB.spamFilter = v end):SetPoint("RIGHT", -12, 0)
    local br = row(alerts, ROW * 6 + 56, "Blocked messages", true)
    local bv = valueText(br)
    br:HookScript("OnShow", function() bv:SetText(#(DB.spamLog or {}) .. "  >") end)
    br:SetScript("OnClick", function()
        local log = DB.spamLog or {}
        showPopup(#log > 0 and table.concat(log, "\n") or "Nothing blocked yet.", true, true)
    end)

    local others = section(content, alerts, "Other chat addons", ROW)
    local orow = row(others, 0, "Turn off")
    local found = rivals()
    valueText(orow):SetText(#found > 0 and (#found .. " running  >") or "None running")
    orow:SetScript("OnClick", function() if #found > 0 then askRivals(found) end end)

    -- The app list is rebuilt each time, since channel apps appear as you join channels.
    local appRows = {}
    p:SetScript("OnShow", function()
        showPic()
        local n = 0
        for _, app in ipairs(order) do
            if not app.settings then
                n = n + 1
                local r = appRows[n]
                if not r then
                    r = row(appsSec, (n - 1) * ROW, "", n > 1)
                    r.icon = appIcon(r, 26)
                    r.icon:SetPoint("LEFT", 12, 0)
                    r.label:SetPoint("LEFT", 48, 0)
                    valueText(r):SetText(">")
                    appRows[n] = r
                end
                r.icon:Set(app)
                r.label:SetText(app.key)
                r:SetScript("OnClick", function() openDetail(app) end)
                r:Show()
            end
        end
        for i = n + 1, #appRows do appRows[i]:Hide() end
        appsSec:SetHeight(math.max(n, 1) * ROW)
        local total = 10 + 7 * 36 + ROW + n * ROW + displayH + wallH + select(2, swatchSize(#ACCENTS)) + (ROW * 7 + 56) + ROW + 20 -- Alerts: keep in step with its section
        content:SetHeight(total)
        maxScroll = math.max(0, total - sf:GetHeight())
    end)
end

local function buildDetail()
    local p = pages.detail
    pages.detailTitle = header(p, "", "Settings", function() showPage("settings") end)
    -- Scrolls, since the message-type list can be taller than the page (same wheel code as Settings).
    local sf = CreateFrame("ScrollFrame", nil, p)
    sf:SetPoint("TOPLEFT", 0, -70)
    sf:SetSize(SW, SH - 92)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(SW, 1)
    sf:SetScrollChild(content)
    local maxScroll = 0
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d)
        self:SetVerticalScroll(math.max(0, math.min(maxScroll, self:GetVerticalScroll() - d * 40)))
    end)
    local sec = CreateFrame("Frame", nil, content)
    sec:SetSize(SW - 24, ROW * 3)
    sec:SetPoint("TOPLEFT", 12, -14)
    roundRect(sec, 12):Color(0.11, 0.11, 0.12)
    local defs = { { "Buzz and preview", "buzz" }, { "Sound", "sound" }, { "Show on Home Screen", "hidden", true } }
    for i, def in ipairs(defs) do
        local r = row(sec, (i - 1) * ROW, def[1], i > 1)
        local key, invert = def[2], def[3]
        local sw = switch(r, function()
            if not detailApp then return false end
            local v = cfg(detailApp)[key] and true or false
            if invert then return not v end
            return v
        end, function(v)
            if invert then v = not v end
            cfg(detailApp)[key] = v
            if key == "hidden" then
                layoutHome()
                if detailApp.retrack then detailApp.retrack() end
            end
            refreshBadges()
        end)
        sw:SetPoint("RIGHT", -12, 0)
        detailSwitches[i] = sw
    end
    -- Message types: the same switch list in every app but Messages; a type shows in every app it is on in.
    local tsec = section(content, sec, "Message types", ROW)
    local tnote = text(tsec, labelFont)
    tnote:SetTextColor(0.56, 0.56, 0.58)
    tnote:SetPoint("LEFT", 14, 0)
    local note = text(content, smallFont)
    note:SetTextColor(0.56, 0.56, 0.58)
    note:SetPoint("TOPLEFT", tsec, "BOTTOMLEFT", 8, -8)
    note:SetWidth(SW - 40)
    note:SetJustifyH("LEFT")
    note:SetText("Buzz shakes the phone icon, counts on its badge and shows a preview. Sound plays the buzz sound chosen in Settings.")
    local typeRows = {}
    pages.detailTypes = function(app)
        local list = {}
        if not app.threads and not app.quests then list = MSGTYPES end
        for i, m in ipairs(list) do
            local r = typeRows[i]
            if not r then
                r = row(tsec, (i - 1) * ROW, "", i > 1)
                r.sw = switch(r, function()
                    return detailApp and r.type and isOn(r.type, detailApp.key) or false
                end, function(v)
                    if not (detailApp and r.type) then return end
                    DB.on[r.type] = DB.on[r.type] or {}
                    DB.on[r.type][detailApp.key] = v
                end)
                r.sw:SetPoint("RIGHT", -12, 0)
                typeRows[i] = r
            end
            r.type = m[1]
            r.label:SetText(m[2])
            r.sw:Refresh()
            r:Show()
        end
        for i = #list + 1, #typeRows do typeRows[i]:Hide() end
        -- No switches: say where the app's messages come from instead.
        tnote:SetText(app.integrations and "Shows other addons: Polestar's guide, Questie's turn-in NPCs."
            or app.quests and "Fills itself from your quest log."
            or #list == 0 and "Whispers always go here." or "")
        local h = math.max(#list, 1) * ROW
        tsec:SetHeight(h)
        content:SetHeight(14 + ROW * 3 + 36 + h + 70)
        maxScroll = math.max(0, content:GetHeight() - sf:GetHeight())
        sf:SetVerticalScroll(0)
    end
end

local function buildPhone()
    phone = CreateFrame("Frame", "PhoneChatPhone", UIParent)
    phone:SetSize(W, H)
    phone:SetFrameStrata("HIGH")
    phone:SetClampedToScreen(true)
    phone:EnableMouse(true)
    phone:SetPoint("BOTTOMRIGHT", buzzBtn, "TOPRIGHT", 0, 8)
    phone:Hide()
    tinsert(UISpecialFrames, "PhoneChatPhone") -- Escape closes it

    -- The housing and the screen frame inside it; older phone types return a key that works as Home.
    local homeKey
    screen, homeKey = MODEL.draw(phone)

    -- Optional slide-up (Settings > Display), off by default: playing an animation on the phone walks all
    -- ~5700 regions, measured ~90 ms per open (a fade on top made it ~350 ms, so there is none).
    local open = phone:CreateAnimationGroup()
    local down = open:CreateAnimation("Translation")
    down:SetOffset(0, -40)
    down:SetDuration(0.001)
    down:SetOrder(1)
    local up = open:CreateAnimation("Translation")
    up:SetOffset(0, 40)
    up:SetDuration(0.2)
    up:SetSmoothing("OUT")
    up:SetOrder(2)
    phone:SetScript("OnShow", function()
        if DB.slide then open:Play() end
        updateStatus()
    end)
    phone:SetScript("OnHide", function()
        keyOpened = false
        pages.input:ClearFocus()
        pages.pop:Hide()
    end)

    pages = { all = {} }
    for _, name in ipairs({ "home", "chat", "settings", "detail", "themes", "icons" }) do
        local p = CreateFrame("Frame", nil, screen)
        p:SetAllPoints()
        p:Hide()
        pages[name] = p
        pages.all[name] = p
    end

    -- Status bar, island and home bar sit above every page.
    local chrome = CreateFrame("Frame", nil, screen)
    chrome:SetAllPoints()
    chrome:SetFrameLevel(screen:GetFrameLevel() + 20)
    local island = CreateFrame("Frame", nil, chrome)
    island:SetSize(76, 22)
    island:SetPoint("TOP", 0, -8)
    roundRect(island, 11):Color(0, 0, 0)
    island:SetShown(not homeKey)
    pages.clock = text(chrome, labelFont)
    pages.clock:SetPoint("TOPLEFT", 26, -12)
    pages.bars = {}
    for i = 1, 4 do
        local t = chrome:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(1, 1, 1)
        t:SetSize(3, 2 + 2 * i)
        t:SetPoint("BOTTOMRIGHT", chrome, "TOPRIGHT", -26 - (4 - i) * 5, -24)
        pages.bars[i] = t
    end
    local homeBar = CreateFrame("Button", nil, chrome)
    homeBar:SetSize(110, 14)
    homeBar:SetPoint("BOTTOM", 0, 3)
    local pill = CreateFrame("Frame", nil, homeBar)
    pill:SetSize(96, 5)
    pill:SetPoint("CENTER")
    roundRect(pill, 2.5):Color(1, 1, 1, 0.85)
    homeBar:SetScript("OnClick", goHome)
    homeBar:SetShown(not homeKey)
    if homeKey then homeKey:SetScript("OnClick", goHome) end

    -- Home: app grid plus a frosted dock.
    pages.dock = CreateFrame("Frame", nil, pages.home)
    pages.dock:SetSize(SW - 16, 84)
    pages.dock:SetPoint("BOTTOM", 0, 20)
    pages.dock:SetFrameLevel(pages.home:GetFrameLevel())
    roundRect(pages.dock, 24):Color(1, 1, 1, 0.16)

    -- Chat page: header, the app's message list, and a reply bar.
    pages.chatTitle = header(pages.chat, "", "Back", function()
        if current and current.parent then openApp(current.parent) else goHome() end
    end)
    local cp = CreateFrame("Button", nil, pages.chat)
    cp:SetSize(34, 24)
    cp:SetPoint("TOPRIGHT", -14, -38)
    local cpt = text(cp, labelFont)
    cpt:SetPoint("RIGHT")
    cpt:SetText("Copy")
    themed[#themed + 1] = function() cpt:SetTextColor(unpack(accent())) end
    cp:SetScript("OnClick", function() if current then showPopup(chatText(current), true) end end)
    pages.copy = cp
    -- "...": Report Spam and Ignore for a whisper conversation's person.
    local more = CreateFrame("Button", nil, pages.chat)
    more:SetSize(28, 24)
    more:SetPoint("TOPRIGHT", -52, -38)
    local mt = text(more, labelFont)
    mt:SetPoint("RIGHT")
    mt:SetText("...")
    themed[#themed + 1] = function() mt:SetTextColor(unpack(accent())) end
    more:SetScript("OnClick", function()
        local t = current
        local name = t and t.conv and t.saved.name
        if not name then return end
        -- The newest received message's player link carries its lineID, which a chat report needs.
        local lineID
        local items = t.list.items
        for i = #items, 1, -1 do
            local d = items[i].d
            if d and not d.mine and d.who then
                lineID = tonumber(d.who:match("|Hplayer:[^:|]+:(%d+)"))
                if lineID then break end
            end
        end
        playerMenu(name, lineID, t.saved.guid)
    end)
    pages.more = more
    -- Our own menu: the game's player dropdown does not reliably show on this client.
    local menu = CreateFrame("Frame", nil, UIParent)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetSize(150, 84)
    menu:EnableMouse(true)
    menu:Hide()
    roundRect(menu, 10):Color(0.13, 0.13, 0.15, 0.98)
    local mtitle = text(menu, labelFont)
    mtitle:SetPoint("TOPLEFT", 12, -10)
    mtitle:SetPoint("RIGHT", -12, 0)
    mtitle:SetJustifyH("LEFT")
    mtitle:SetTextColor(0.6, 0.6, 0.63)
    local function menuRow(y)
        local b = CreateFrame("Button", nil, menu)
        b:SetPoint("TOPLEFT", 6, y)
        b:SetPoint("RIGHT", -6, 0)
        b:SetHeight(24)
        b.t = text(b, labelFont)
        b.t:SetPoint("LEFT", 6, 0)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        return b
    end
    local rep, ign = menuRow(-30), menuRow(-54)
    pcall(menu.RegisterEvent, menu, "GLOBAL_MOUSE_DOWN")
    menu:SetScript("OnEvent", function(self) if self:IsShown() and not self:IsMouseOver() then self:Hide() end end)
    phone:HookScript("OnHide", function() menu:Hide() end)
    -- What the game's menu reports for a name in chat: the chat line while the client still has it
    -- ("Report Chat"), else the character ("Report Player"). nil when nothing can be reported.
    local function reportable(lineID, guid)
        local PL, R, CI = PlayerLocation, C_ReportSystem, C_ChatInfo
        if not (PL and R and R.CanReportPlayer and ReportInfo and ReportFrame and Enum and Enum.ReportType) then return end
        local ok, loc, kind
        if lineID and lineID > 0 and CI and CI.IsValidChatLine and CI.IsValidChatLine(lineID) then
            ok, loc = pcall(PL.CreateFromChatLineID, PL, lineID)
            kind = "Chat"
        end
        if not (ok and loc) and guid then
            ok, loc = pcall(PL.CreateFromGUID, PL, guid)
            kind = "Friend"
        end
        if not (ok and loc and Enum.ReportType[kind]) then return end
        local okC, can = pcall(R.CanReportPlayer, loc)
        if okC and can then return kind, loc end
    end
    function playerMenu(name, lineID, guid)
        local kind, loc = reportable(lineID, guid)
        local FL = C_FriendList
        local ignored = FL and FL.IsIgnored and FL.IsIgnored(name)
        mtitle:SetText(Ambiguate(name, "short"))
        rep.t:SetText(kind and "Report Spam" or "Report Spam (no longer possible)")
        rep.t:SetTextColor(unpack(kind and { 1, 1, 1 } or { 0.45, 0.45, 0.48 }))
        rep:SetEnabled(kind ~= nil)
        rep:SetScript("OnClick", function()
            menu:Hide()
            local info = ReportInfo:CreateReportInfoFromType(Enum.ReportType[kind])
            if info then ReportFrame:InitiateReport(info, name, loc, false) end
        end)
        ign.t:SetText(ignored and "Unignore" or "Ignore")
        ign.t:SetTextColor(1, 1, 1)
        ign:SetScript("OnClick", function()
            menu:Hide()
            if not FL then return end
            if ignored then FL.DelIgnore(name) else FL.AddIgnore(name) end
        end)
        menu:SetWidth(math.max(150, rep.t:GetStringWidth() + 36))
        menu:ClearAllPoints()
        local x, y = GetCursorPosition()
        local sc = UIParent:GetEffectiveScale()
        menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / sc - 4, y / sc + 4) -- cursor just inside, so the opening click can't close it
        menu:SetClampedToScreen(true)
        menu:Show()
    end
    local bar = CreateFrame("Frame", nil, pages.chat)
    bar:SetPoint("BOTTOMLEFT", 10, 22)
    bar:SetPoint("BOTTOMRIGHT", -10, 22)
    bar:SetHeight(30)
    roundRect(bar, 15):Color(0.15, 0.15, 0.17)
    local input = CreateFrame("EditBox", nil, bar)
    input:SetPoint("TOPLEFT", 12, 0)
    input:SetPoint("BOTTOMRIGHT", -12, 0)
    input:SetFontObject(chatFont)
    input:SetAutoFocus(false)
    input:SetMaxLetters(255)
    local placeholder = text(input, chatFont)
    placeholder:SetTextColor(0.5, 0.5, 0.53)
    placeholder:SetPoint("LEFT")
    placeholder:SetText("Message")
    input:SetScript("OnTextChanged", function(self, user)
        local text = self:GetText()
        placeholder:SetShown(text == "")
        if not user or text:sub(1, 1) ~= "/" then return end
        local ok, app, rest = pcall(retarget, text)
        if ok and not app and rest and current then hint(current, rest) end
        if not (ok and app) then return end
        openApp(app)
        self:SetText(rest)
    end)
    -- Up/Down walk through what you sent from here (this session).
    local sent, sentAt = {}, 0
    input:SetScript("OnArrowPressed", function(self, key)
        if key == "UP" then sentAt = math.min(#sent, sentAt + 1)
        elseif key == "DOWN" then sentAt = math.max(0, sentAt - 1)
        else return end
        local m = sentAt > 0 and sent[#sent - sentAt + 1] or ""
        self:SetText(m)
        self:SetCursorPosition(#m)
    end)
    -- Enter (Shift+Enter too) sends; a phone that Enter opened closes again, unless it has a hint to show.
    input:SetScript("OnEnterPressed", function(self)
        local msg = self:GetText()
        self:ClearFocus()
        if msg ~= "" and locked() then
            if current then hint(current, "The game blocks addon chat here. Press Enter to type in its own chat box.") end
            return
        end
        self:SetText("")
        sentAt = 0
        local stay = false
        if msg ~= "" then
            sent[#sent + 1] = msg
            if #sent > SENT_MAX then table.remove(sent, 1) end
            stay = current and sendFrom(current, msg)
        end
        if keyOpened and not stay then phone:Hide() end
    end)
    -- Escape drops the line, like the game's box; a second Escape (or the first, if Enter opened the phone) closes it.
    input:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        if keyOpened then phone:Hide() end
    end)
    input:SetScript("OnChar", function(_, ch) kbEcho(ch) end)
    bar:EnableMouse(true)
    bar:SetScript("OnMouseDown", function() input:SetFocus() end)
    pages.inputBar, pages.input = bar, input

    -- "[par" in the box: a strip above it offers the quest-log quest that fits best; Tab or a click makes it a real link.
    local sug = CreateFrame("Button", nil, pages.chat)
    sug:SetHeight(24)
    sug:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 4, 4)
    sug:SetFrameLevel(pages.chat:GetFrameLevel() + 10)
    roundRect(sug, 12):Color(0.11, 0.11, 0.12)
    sug.text = text(sug, smallFont)
    sug.text:SetPoint("CENTER")
    sug:Hide()
    -- Where the open "[" starts and what follows it, before the cursor; nil when there isn't one of 2+ characters.
    local function partial()
        local before = input:GetText():sub(1, input:GetCursorPosition())
        local s = before:match("()%[[^%[%]]*$")
        if s and #before - s >= 2 then return s, before:sub(s + 1) end
    end
    local function bestQuest(part)
        local QL = C_QuestLog
        if not (QL and QL.GetNumQuestLogEntries and QL.GetInfo) then return end
        part = part:lower()
        local best, rank
        for i = 1, QL.GetNumQuestLogEntries() or 0 do
            local info = QL.GetInfo(i)
            local at = info and not info.isHeader and not info.isHidden and info.questID and info.title and info.title:lower():find(part, 1, true)
            if at and (not rank or (at == 1 and rank > 1)) then best, rank = info, at == 1 and 1 or 2 end
        end
        return best
    end
    local function suggest()
        local s, part = partial()
        local q = s and bestQuest(part)
        sug.quest = q
        if not q then return sug:Hide() end
        sug.text:SetText("Tab  [" .. q.title .. "]")
        sug:SetWidth(math.min(SW - 16, sug.text:GetStringWidth() + 20))
        sug:Show()
    end
    local function accept()
        local q = sug.quest
        local s = q and sug:IsShown() and partial()
        if not s then return false end
        local id = q.questID
        local ok, link = pcall(function() return GetQuestLink and GetQuestLink(id) end)
        if not (ok and link) then link = ("|cffffff00|Hquest:%d:%d|h[%s]|h|r"):format(id, q.level or 0, q.title) end
        local txt, pos = input:GetText(), input:GetCursorPosition()
        input:SetText(txt:sub(1, s - 1) .. link .. txt:sub(pos + 1))
        input:SetCursorPosition(s - 1 + #link)
        input:SetFocus()
        sug:Hide()
        return true
    end
    input:HookScript("OnTextChanged", suggest)
    input:HookScript("OnCursorChanged", suggest)
    input:HookScript("OnEditFocusLost", function() sug:Hide() end)
    input:SetScript("OnTabPressed", accept) -- no suggestion showing: does nothing, as before
    sug:SetScript("OnClick", accept)

    -- "N new" pill over the bottom of a scrolled-up list.
    local jump = CreateFrame("Button", nil, pages.chat)
    jump:SetSize(70, 22)
    jump:SetPoint("BOTTOM", pages.chat, "BOTTOM", 0, 64)
    jump:SetFrameLevel(pages.chat:GetFrameLevel() + 10)
    jump.rr = roundRect(jump, 11)
    jump.text = text(jump, smallFont)
    jump.text:SetPoint("CENTER")
    jump:SetScript("OnClick", function() if current and current.list then scrollBottom(current.list) end end)
    jump:Hide()
    pages.jump = jump

    -- Copy popup: a focused, highlighted box (one line for a link, many for the chat text).
    local pop = CreateFrame("Button", nil, screen)
    pop:SetAllPoints()
    pop:SetFrameLevel(screen:GetFrameLevel() + 40)
    pop:Hide()
    local dim = pop:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0, 0, 0, 0.55)
    local panel = CreateFrame("Frame", nil, pop)
    panel:SetPoint("CENTER")
    panel:EnableMouse(true)
    roundRect(panel, 16):Color(0.13, 0.13, 0.15)
    local psf = CreateFrame("ScrollFrame", nil, panel)
    psf:SetPoint("TOPLEFT", 12, -12)
    psf:SetPoint("BOTTOMRIGHT", -12, 28)
    local eb = CreateFrame("EditBox", nil, psf)
    eb:SetMultiLine(true)
    eb:SetFontObject(smallFont)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(0)
    eb:SetWidth(SW - 24 - 24)
    psf:SetScrollChild(eb)
    psf:EnableMouseWheel(true)
    psf:SetScript("OnMouseWheel", function(self, d)
        self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - d * 30)))
    end)
    local tip = text(panel, smallFont)
    tip:SetTextColor(0.56, 0.56, 0.58)
    tip:SetPoint("BOTTOM", 0, 9)
    tip:SetText("Ctrl+C to copy, Esc to close")
    eb:SetScript("OnEscapePressed", function() pop:Hide() end)
    pop:SetScript("OnClick", function() pop:Hide() end)
    pop:SetScript("OnHide", function() eb:ClearFocus() end)
    pages.pop = pop
    -- Clear chat, on the chat's Copy panel only; a second tap confirms.
    local clr = CreateFrame("Button", nil, panel)
    clr:SetSize(90, 20)
    clr:SetPoint("BOTTOMRIGHT", -12, 5)
    local clrt = text(clr, smallFont)
    clrt:SetPoint("RIGHT")
    clrt:SetTextColor(1, 0.27, 0.23)
    clr:SetScript("OnClick", function(self)
        if not self.armed then
            self.armed = true
            tip:Hide()
            return clrt:SetText("Tap again to clear")
        end
        if current then clearChat(current) end
        pop:Hide()
    end)
    function showPopup(txt, big, noClear)
        clr.armed = nil
        clrt:SetText("Clear chat")
        clr:SetShown(big and current ~= nil and not noClear)
        tip:ClearAllPoints()
        if big then tip:SetPoint("BOTTOMLEFT", 12, 9) else tip:SetPoint("BOTTOM", 0, 9) end
        tip:SetText(big and "Ctrl+C to copy" or "Ctrl+C to copy, Esc to close")
        tip:Show()
        panel:SetSize(SW - 24, big and SH - 140 or 96)
        eb:SetText(txt)
        pop:Show()
        psf:SetVerticalScroll(0)
        eb:SetFocus()
        eb:HighlightText()
    end

    buildSettings()
    buildDetail()

    C_Timer.NewTicker(10, function() if phone:IsShown() then updateStatus() end end)
end

---------------------------------------------------------------- quests

-- The Quests app: the quest log on the phone, in place of the game's objective tracker on the side of the screen.
-- Built inside a function: the main chunk is at Lua's 200-local limit, and a do-block's locals still count
-- against it while the block runs; a function's locals count only against that function.
local startQuests = (function()
    local QL = C_QuestLog
    local GREY, GREEN, GOLD = "|cff8e8e93", "|cff34c759", "|cffffd200"
    local TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t "
    local STAR = "|TInterface\\AddOns\\Polestar\\Media\\UI\\logo:13:13|t "
    local last -- questID -> { done = bool, n = { numFulfilled by objective } }; nil until the first scan
    local shown, pending, hid
    local peek -- the page's "Show tracker" button: the trackers stay visible this session
    local hooked = {} -- tracker frames given the OnShow hook
    local watcher = CreateFrame("Frame")

    local function kit(name, fallback) return SOUNDKIT and (SOUNDKIT[name] or SOUNDKIT[fallback]) end

    -- Hides the quest trackers on the side of the screen (the game's, and DaylightUI_Quests' which replaces it)
    -- while the Quests app is on the Home Screen; gives them back when it isn't. Never in combat: DaylightUI's
    -- holds secure item buttons, and it only shows itself out of combat anyway.
    local function track()
        local app = apps.Quests
        if not app or InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED tries again
        local want = not cfg(app).hidden and not peek
        for _, f in ipairs({ ObjectiveTrackerFrame, DaylightUIQuestTracker }) do
            if f and f.Hide and not hooked[f] then
                hooked[f] = true
                f:HookScript("OnShow", function(self) if hid and not InCombatLockdown() then self:Hide() end end)
            end
            if f and f.Hide then
                if want then f:Hide()
                elseif hid then
                    if f.Update then f:Update() else f:Show() end
                end
            end
        end
        hid = want
    end

    -- A page that reads top-down: the app's own log frame fills from the bottom, like a chat.
    local function buildView(app)
        local log = app.log
        local sf = CreateFrame("ScrollFrame", nil, log:GetParent())
        sf:SetAllPoints(log)
        local body = CreateFrame("Frame", nil, sf)
        body:SetSize(log:GetWidth(), 1)
        sf:SetScrollChild(body)
        local fs = body:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(log:GetFontObject())
        fs:SetPoint("TOPLEFT", 0, -40)
        fs:SetWidth(log:GetWidth())
        fs:SetJustifyH("LEFT")
        fs:SetJustifyV("TOP")
        fs:SetSpacing(2)
        local b = CreateFrame("Button", nil, body)
        b:SetSize(LIST_W, 30)
        b:SetPoint("TOPLEFT", 0, 0)
        roundRect(b, 10):Color(0.11, 0.11, 0.12)
        local bt = text(b, labelFont)
        bt:SetPoint("CENTER")
        bt:SetText("Show tracker")
        b:SetScript("OnMouseDown", function() b:SetAlpha(0.6) end)
        b:SetScript("OnMouseUp", function() b:SetAlpha(1) end)
        b:SetScript("OnClick", function()
            if InCombatLockdown() then return end -- the trackers can't be shown or hidden in combat
            peek = not peek
            bt:SetText(peek and "Hide tracker" or "Show tracker")
            track()
        end)
        sf:EnableMouseWheel(true)
        sf:SetScript("OnMouseWheel", function(self, d)
            local max = math.max(0, fs:GetStringHeight() + 40 - self:GetHeight())
            self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - d * 40)))
        end)
        sf:Hide()
        log:Hide()
        app.frame, app.log, app.view, app.body = sf, nil, fs, body
    end

    -- The quests of the step Polestar's guide is on (Polestar/Quests/Tracker.lua); false without Polestar.
    local function guideQuest(id)
        local ok, yes = pcall(function() return Polestar.QuestDB.IsGuideQuest(id) end)
        return ok and yes == true
    end

    -- Who takes the quest in, from Questie's database: "Name (Zone)", or nil when Questie isn't ready or doesn't know.
    local function turnIn(id)
        local ok, res = pcall(function()
            if not (Questie and Questie.started and QuestieLoader) then return end
            local DB = QuestieLoader:ImportModule("QuestieDB")
            local by = DB.QueryQuestSingle(id, "finishedBy")
            local npc = by and by[1] and by[1][1]
            local name = npc and DB.QueryNPCSingle(npc, "name")
            if not name then return end
            local zone = DB.QueryNPCSingle(npc, "zoneID")
            if not zone or zone <= 0 then zone = next(DB.QueryNPCSingle(npc, "spawns") or {}) end
            local z = zone and QuestieLoader:ImportModule("ZoneDB").GetZoneName(zone)
            return name .. (z and (" (" .. z .. ")") or "")
        end)
        return ok and res or nil
    end

    local function titleColor(level)
        local c = level and GetQuestDifficultyColor and GetQuestDifficultyColor(level)
        return c and ("|cff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255) or GOLD
    end

    local function alert(app, msg, snd)
        if phone:IsShown() and page == "chat" and current == app then
            if cfg(app).sound and snd then PlaySound(snd) end
            return
        end
        app.unread = app.unread + 1
        if cfg(app).buzz then buzz(app, { msg = msg, preview = msg, snd = snd })
        elseif cfg(app).sound and snd then PlaySound(snd) end
        refreshBadges()
    end

    local function scan()
        pending = false
        local app = apps.Quests
        if not (app and app.view and QL and QL.GetNumQuestLogEntries and QL.GetInfo) then return end
        local otf, dui = ObjectiveTrackerFrame, DaylightUIQuestTracker
        if (otf and not hooked[otf]) or (dui and not hooked[dui]) then track() end -- trackers built after login
        local now, quests, header = {}, {}, nil
        local done, progress -- this scan's alerts: a quest now ready, an objective that moved
        for i = 1, QL.GetNumQuestLogEntries() or 0 do
            local info = QL.GetInfo(i)
            if info and info.isHeader then header = info.title
            elseif info and info.questID and info.questID > 0 and not info.isHidden then
                local id = info.questID
                local objs = QL.GetQuestObjectives and QL.GetQuestObjectives(id) or {}
                -- Ready as Polestar reads it (Core/Compat.lua): the client says complete and no count is short.
                local ready = (QL.IsComplete and QL.IsComplete(id)) or (QL.ReadyForTurnIn and QL.ReadyForTurnIn(id)) or false
                local q = { n = {} }
                for k, o in ipairs(objs) do
                    q.n[k] = o.numFulfilled or 0
                    if not o.finished and (o.numRequired or 0) > 0 and (o.numFulfilled or 0) < o.numRequired then ready = false end
                end
                q.done = ready and true or false
                now[id] = q
                local was = last and last[id]
                if was then
                    if q.done and not was.done then done = (info.title or "?") .. ": ready to turn in"
                    elseif not q.done then
                        for k, o in ipairs(objs) do
                            if (o.numFulfilled or 0) > (was.n[k] or 0) then progress = (info.title or "?") .. ": " .. (o.text or "") end
                        end
                    end
                end
                quests[#quests + 1] = { id = id, title = info.title, level = info.level, header = header, objs = objs, done = q.done, guide = guideQuest(id) }
            end
        end
        last = now

        -- The log: the guide step's quests first, then the rest under their zone headers.
        local lines, lastHeader = {}, nil
        local function add(q)
            lines[#lines + 1] = (q.guide and STAR or "") .. titleColor(q.level) .. (q.level and q.level > 0 and ("[" .. q.level .. "] ") or "") .. (q.title or "?") .. "|r"
            if q.done then
                lines[#lines + 1] = "   " .. GREEN .. "Ready to turn in|r"
                local npc = turnIn(q.id)
                if npc then lines[#lines + 1] = "   " .. GREY .. "Turn in to " .. npc .. "|r" end
            else
                for _, o in ipairs(q.objs) do
                    local finished = o.finished or ((o.numRequired or 0) > 0 and (o.numFulfilled or 0) >= o.numRequired)
                    lines[#lines + 1] = "   " .. (finished and (TICK .. GREY .. (o.text or "") .. "|r") or (o.text or ""))
                end
            end
        end
        local guided = false
        for _, q in ipairs(quests) do if q.guide then guided = true add(q) end end
        if guided then lines[#lines + 1] = " " end
        for _, q in ipairs(quests) do
            if not q.guide then
                if q.header and q.header ~= lastHeader then
                    lastHeader = q.header
                    lines[#lines + 1] = GREY .. q.header:upper() .. "|r"
                end
                add(q)
            end
        end
        if #quests == 0 then lines[1] = GREY .. "No quests. A quest you pick up shows here.|r" end
        local text = table.concat(lines, "\n")
        if text ~= shown then
            shown = text
            app.view:SetText(text)
            app.body:SetHeight(app.view:GetStringHeight() + 44)
        end

        if done then alert(app, done, kit("IG_QUEST_LIST_COMPLETE", "READY_CHECK"))
        elseif progress then alert(app, progress, kit("IG_QUEST_LIST_SELECT", "MAP_PING")) end
    end

    local function soon()
        if pending then return end
        pending = true
        C_Timer.After(0.2, scan) -- quest events come in bursts; one scan per burst
    end

    return function()
        if not (apps.Quests and apps.Quests.log) then return end
        buildView(apps.Quests)
        apps.Quests.retrack = track
        for _, ev in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE", "UNIT_QUEST_LOG_CHANGED", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "PLAYER_REGEN_ENABLED" }) do
            pcall(watcher.RegisterEvent, watcher, ev)
        end
        watcher:SetScript("OnEvent", function(_, ev) if ev == "PLAYER_REGEN_ENABLED" then track() else soon() end end)
        for _, m in ipairs({ "STEP_CHANGED", "GUIDE_CHANGED" }) do pcall(function() Polestar.On(m, soon) end) end
        track()
        soon()
    end
end)()

---------------------------------------------------------------- integrations

-- The Integrations app: other addons on the phone. Polestar's guide step with Prev / Next / Skip, in place of its
-- own window (Questie's turn-in NPCs show in Quests). Built inside a function, like startQuests, for the local limit.
local startIntegrations = (function()
    local GREY, GOLD = "|cff8e8e93", "|cffffd200"
    local integ, ps, pending, hid, hooked
    local peek -- the page's "Show Polestar window" button: the window stays visible this session
    local rows = {}
    local watcher = CreateFrame("Frame")

    -- A page that reads top-down; the text starts `top` down, under any buttons.
    local function buildView(app, top)
        local log = app.log
        local sf = CreateFrame("ScrollFrame", nil, log:GetParent())
        sf:SetAllPoints(log)
        local body = CreateFrame("Frame", nil, sf)
        body:SetSize(log:GetWidth(), 1)
        sf:SetScrollChild(body)
        local fs = body:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(log:GetFontObject())
        fs:SetPoint("TOPLEFT", 0, -top)
        fs:SetWidth(log:GetWidth())
        fs:SetJustifyH("LEFT")
        fs:SetJustifyV("TOP")
        fs:SetSpacing(2)
        sf:EnableMouseWheel(true)
        sf:SetScript("OnMouseWheel", function(self, d)
            local max = math.max(0, body:GetHeight() - self:GetHeight())
            self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - d * 40)))
        end)
        sf:Hide()
        log:Hide()
        app.frame, app.log, app.view, app.body = sf, nil, fs, body
    end

    -- Polestar's guide window: hidden (not closed: its own saved setting stays) while the app is on the Home Screen,
    -- and given back through the window's own visibility rules when it isn't. Never in combat.
    local function track()
        local F = rawget(_G, "PolestarGuideFrame")
        if not (integ and F and F.Hide) or InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED tries again
        if not hooked then
            hooked = true
            F:HookScript("OnShow", function(self) if hid and not InCombatLockdown() then self:Hide() end end)
        end
        local want, was = not cfg(integ).hidden and not peek, hid
        hid = want
        if want then pcall(F.Hide, F)
        elseif was then
            pcall(function()
                local GF = Polestar.UI.GuideFrame
                if peek then F:Show() -- asked for with the button, whatever its own setting says
                elseif GF and GF.ApplyVisibility then GF.ApplyVisibility() elseif Polestar.Get("ui.shown") then F:Show() end
            end)
        end
    end

    local function guideName()
        local ok, name = pcall(function() local g = Polestar.Engine.GetGuide() return g and (g.title or g.id) end)
        return ok and name or nil
    end

    local function refreshRows()
        if not rows[1] then return end
        rows[1].sub:SetText(not (Polestar and Polestar.Engine) and "not loaded" or guideName() or "no guide open")
        rows[2].sub:SetText(not Questie and "not loaded" or Questie.started and "Turn-in NPCs in Quests" or "loading")
    end

    -- The step the guide is on, as its window shows it.
    local function refreshPolestar()
        if not (ps and ps.view) then return end
        local lines = {}
        local ok = pcall(function()
            local E, UI = Polestar.Engine, Polestar.UI
            local g, i = E.GetGuide(), E.GetStepIndex()
            if not g then lines[1] = GREY .. "No guide open.|r" return end
            lines[1] = GOLD .. (g.title or g.id) .. "|r"
            if not i then lines[2] = GREY .. "No open step.|r" return end
            lines[2] = GREY .. "Step " .. (E.StepNumber(i) or i) .. " / " .. (E.StepTotal() or 0) .. "|r"
            local view = E.GetStepView(i)
            if view then
                lines[#lines + 1] = (view.title or "")
                for _, goal in ipairs(view.goals or {}) do
                    if not goal.folded then lines[#lines + 1] = "   " .. UI.GoalLine(goal) end
                end
            end
            local here = E.GetWhileHereList()
            if here and here[1] then
                lines[#lines + 1] = " "
                lines[#lines + 1] = GREY .. "WHILE YOU'RE HERE|r"
                for _, v in ipairs(here) do
                    lines[#lines + 1] = "   " .. (v.here ~= "work" and UI.HereText(v) or UI.GoalLine(v, nil, true)) .. "  " .. GREY .. UI.HereStep(v) .. "|r"
                end
            end
        end)
        if not ok then -- keep what was read; Polestar's internals may have changed under us
            lines[#lines + 1] = GREY .. (#lines == 0 and "Polestar is not loaded." or "(Polestar sent less than usual.)") .. "|r"
        end
        ps.view:SetText(table.concat(lines, "\n"))
        ps.body:SetHeight(ps.view:GetStringHeight() + 84)
    end

    local function soon()
        if pending then return end
        pending = true
        C_Timer.After(0.2, function() -- guide and quest events come in bursts
            pending = false
            if not hooked then track() end -- the guide window is built after login
            if ps and ps.frame:IsShown() then refreshPolestar() end
        end)
    end

    local function press(b)
        b:SetScript("OnMouseDown", function() b:SetAlpha(0.6) end)
        b:SetScript("OnMouseUp", function() b:SetAlpha(1) end)
    end

    local function guideCall(fn)
        return function()
            pcall(fn)
            soon()
        end
    end

    -- Open Polestar's page, or close the phone when it is already there (the key binding).
    function PhoneChat_OpenPolestar()
        if not ps then return end
        if phone:IsShown() and page == "chat" and current == ps then return phone:Hide() end
        openApp(ps)
        phone:Show()
    end

    return function()
        integ = apps.Integrations
        if not (integ and integ.log) then return end
        buildView(integ, 0)
        integ.retrack = track
        ps = { key = "Polestar", letter = "P", icon = integ.icon, color = integ.color, parent = integ, readonly = true, quests = true, unread = 0 }
        newList(ps)
        buildView(ps, 76)

        for i, def in ipairs({ { "Polestar", function() openApp(ps) end }, { "Questie" } }) do
            local b = CreateFrame("Button", nil, integ.body)
            b:SetSize(LIST_W, 50)
            b:SetPoint("TOPLEFT", 0, -(i - 1) * 58)
            roundRect(b, 12):Color(0.11, 0.11, 0.12)
            local t = text(b, labelFont)
            t:SetPoint("TOPLEFT", 12, -9)
            t:SetTextColor(1, 1, 1)
            t:SetText(def[1])
            b.sub = text(b, smallFont)
            b.sub:SetPoint("TOPLEFT", 12, -29)
            b.sub:SetTextColor(0.56, 0.56, 0.58)
            if def[2] then
                local go = text(b, labelFont)
                go:SetPoint("RIGHT", -12, 0)
                go:SetText(">")
                b:SetScript("OnClick", def[2])
                press(b)
            end
            rows[i] = b
        end
        integ.body:SetHeight(116)
        integ.frame:SetScript("OnShow", refreshRows)

        local w = math.floor((LIST_W - 12) / 3)
        local acts = {
            { "Prev", function() Polestar.Engine.Prev() end },
            { "Next", function() Polestar.Engine.Next() end },
            -- The window's own Skip, which asks first before a grind that leaves the player behind.
            { "Skip", function()
                local GF = Polestar.UI.GuideFrame
                if GF and GF.SkipStep then GF.SkipStep() else Polestar.Engine.Skip() end
            end },
        }
        for k, a in ipairs(acts) do
            local b = CreateFrame("Button", nil, ps.body)
            b:SetSize(w, 30)
            b:SetPoint("TOPLEFT", (k - 1) * (w + 6), 0)
            roundRect(b, 10):Color(0.11, 0.11, 0.12)
            local t = text(b, labelFont)
            t:SetPoint("CENTER")
            t:SetText(a[1])
            b:SetScript("OnClick", guideCall(a[2]))
            press(b)
        end
        local wb = CreateFrame("Button", nil, ps.body)
        wb:SetSize(LIST_W, 30)
        wb:SetPoint("TOPLEFT", 0, -36)
        roundRect(wb, 10):Color(0.11, 0.11, 0.12)
        local wt = text(wb, labelFont)
        wt:SetPoint("CENTER")
        wt:SetText("Show Polestar window")
        wb:SetScript("OnClick", function()
            if InCombatLockdown() then return end -- the window can't be shown or hidden in combat
            peek = not peek
            wt:SetText(peek and "Hide Polestar window" or "Show Polestar window")
            track()
        end)
        press(wb)
        ps.frame:SetScript("OnShow", refreshPolestar)

        for _, ev in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE", "UNIT_QUEST_LOG_CHANGED", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "PLAYER_REGEN_ENABLED" }) do
            pcall(watcher.RegisterEvent, watcher, ev)
        end
        watcher:SetScript("OnEvent", function(_, ev) if ev == "PLAYER_REGEN_ENABLED" then track() else soon() end end)
        for _, m in ipairs({ "STEP_CHANGED", "STEP_UPDATED", "GUIDE_CHANGED" }) do pcall(function() Polestar.On(m, soon) end) end
        track()
        soon()
    end
end)()

---------------------------------------------------------------- start

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then return refreshWallPic() end
    if event == "UNIT_PORTRAIT_UPDATE" or event == "UNIT_MODEL_CHANGED" then
        if (...) == "player" then refreshWallPic() end
        return
    end
    if event ~= "PLAYER_LOGIN" then return onChat(event, ...) end

    PhoneChatDB = PhoneChatDB or {}
    DB = PhoneChatDB
    for k, v in pairs(DEFAULTS) do if DB[k] == nil then DB[k] = v end end
    DB.apps = DB.apps or {}
    DB.on = DB.on or {}
    -- 0.1.6 kept one app per type (DB.routes: type -> app key, false = nowhere); now each type has a set of apps.
    for chatType, to in pairs(DB.routes or {}) do
        local was = ROUTE[chatType] or "Notifications"
        DB.on[chatType] = DB.on[chatType] or {}
        DB.on[chatType][was] = (to == was)
        if to then DB.on[chatType][to] = true end
    end
    DB.routes = nil
    MODEL = MODELS[1]
    for _, m in ipairs(MODELS) do if m.key == DB.model then MODEL = m end end
    W, H, SW, SH, SR = MODEL.w, MODEL.h, MODEL.sw, MODEL.sh, MODEL.sr or 32
    LIST_W = SW - 20
    -- Hide the game's chat first, so it stays hidden even if anything below fails.
    hideChat()
    if FCF_OpenTemporaryWindow then hooksecurefunc("FCF_OpenTemporaryWindow", hideChat) end
    PhoneChatHistory = PhoneChatHistory or {}
    HIST = PhoneChatHistory
    HIST.apps, HIST.convs = HIST.apps or {}, HIST.convs or {}
    rebuildWords()
    for _, s in ipairs(SOUNDS) do if SOUNDKIT and SOUNDKIT[s[2]] then sounds[#sounds + 1] = s end end
    if DB.sound > #sounds then DB.sound = 1 end
    local file, _, flags = ChatFontNormal:GetFont()
    chatFont:SetFont(file, DB.font, flags or "")

    buildBuzz()
    buildPhone()
    buildToast()
    buildRivalCard()
    -- Shift-clicked links go into the phone's box while it has the focus; the game only fills its own.
    -- shortcut: hooks one of the two names; if this client keeps both as separate entry points, a caller of the other is missed.
    local function takeLink(link)
        if pages.input:HasFocus() then pcall(pages.input.Insert, pages.input, link) end
    end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", takeLink)
    elseif ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", takeLink) end
    for _, def in ipairs(BUILTIN) do newApp(def) end
    -- Channel apps from earlier sessions, so they stay on the home screen.
    local saved = {}
    for key, c in pairs(DB.apps) do if c.channel then saved[#saved + 1] = key end end
    table.sort(saved)
    for _, key in ipairs(saved) do
        -- Older versions kept one app per zone ("General - Duskwood"); those fold into one app per channel.
        -- shortcut: the per-zone app's saved lines are dropped, not merged into the channel's.
        if channelApp(key).key ~= key then
            DB.apps[key], HIST.apps[key] = nil, nil
        end
    end
    -- Saved conversations: keep the newest KEEP_CONVS, rebuild their threads.
    -- Battle.net threads are dropped: their account ID and name token are only valid for one session,
    -- so a restored one could whisper the wrong person.
    local ids = {}
    for id in pairs(HIST.convs) do
        if id:find("^bn:") then HIST.convs[id] = nil else ids[#ids + 1] = id end
    end
    table.sort(ids, function(a, b) return (HIST.convs[a].t or 0) > (HIST.convs[b].t or 0) end)
    for i, id in ipairs(ids) do
        if i > KEEP_CONVS then HIST.convs[id] = nil else threadFor(apps.Messages, id, HIST.convs[id]) end
    end
    applyTheme()
    phone:SetScale(DB.scale) -- nothing drawn yet, so no redraw
    -- Resize handles on the phone's free sides (it hangs from its bottom-right corner, at the phone button).
    -- Dragging shows an outline; the size is applied once, on release: rescaling the phone walks all its regions.
    -- An inline function: neither the main chunk nor this handler has locals to spare.
    ;(function()
        local MINS, MAXS = 0.7, 1.4 -- the Phone size slider's range
        local ghost = CreateFrame("Frame", nil, UIParent)
        ghost:SetFrameStrata("TOOLTIP")
        ghost:Hide()
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 2 }, { "TOPLEFT", "BOTTOMLEFT", 2, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 2, 0 } }) do
            local t = ghost:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(1, 1, 1, 0.9)
            t:SetPoint(e[1])
            t:SetPoint(e[2])
            if e[3] > 0 then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
        end
        local target
        local grips = {}
        local function sizeFor(edge)
            local x, y = GetCursorPosition()
            local pe = phone:GetEffectiveScale()
            local right, bottom = phone:GetRight() * pe, phone:GetBottom() * pe
            local byW, byH = (right - x) / W, (y - bottom) / H
            local eff = edge == "left" and byW or edge == "top" and byH or math.max(byW, byH)
            return math.max(MINS, math.min(MAXS, eff / UIParent:GetEffectiveScale()))
        end
        local function grip(edge)
            local g = CreateFrame("Frame", nil, phone)
            g:SetFrameLevel(phone:GetFrameLevel() + 200)
            if edge == "left" then
                g:SetPoint("TOPLEFT", -4, -24)
                g:SetPoint("BOTTOMLEFT", -4, 24)
                g:SetWidth(12)
            elseif edge == "top" then
                g:SetPoint("TOPLEFT", 24, 4)
                g:SetPoint("TOPRIGHT", -24, 4)
                g:SetHeight(12)
            else
                g:SetPoint("TOPLEFT", -4, 4)
                g:SetSize(24, 24)
            end
            local bar = g:CreateTexture(nil, "OVERLAY")
            bar:SetColorTexture(1, 1, 1, 0.8)
            if edge == "left" then
                bar:SetSize(4, 48)
                bar:SetPoint("CENTER")
            elseif edge == "top" then
                bar:SetSize(48, 4)
                bar:SetPoint("CENTER")
            else -- an L along the corner, as thin as the edge bars
                bar:SetSize(14, 4)
                bar:SetPoint("TOPLEFT", 4, -4)
                local leg = g:CreateTexture(nil, "OVERLAY")
                leg:SetColorTexture(1, 1, 1, 0.8)
                leg:SetSize(4, 10)
                leg:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
                local top = bar
                bar = { SetAlpha = function(_, a) top:SetAlpha(a) leg:SetAlpha(a) end }
            end
            bar:SetAlpha(0.35) -- always faintly there, so the handles can be found
            g:EnableMouse(true)
            g:SetScript("OnEnter", function()
                bar:SetAlpha(1)
                GameTooltip:SetOwner(g, "ANCHOR_CURSOR")
                GameTooltip:SetText("Drag to resize the phone")
                GameTooltip:Show()
            end)
            g:SetScript("OnLeave", function() if not g.drag then bar:SetAlpha(0.35) end GameTooltip:Hide() end)
            g:SetScript("OnMouseDown", function(_, button)
                if button ~= "LeftButton" then return end
                g.drag = true
                ghost:ClearAllPoints()
                ghost:SetPoint("BOTTOMRIGHT", phone, "BOTTOMRIGHT")
                ghost:Show()
                g:SetScript("OnUpdate", function()
                    target = sizeFor(edge)
                    local k = target * UIParent:GetEffectiveScale() / ghost:GetEffectiveScale()
                    ghost:SetSize(W * k, H * k)
                end)
            end)
            g:SetScript("OnMouseUp", function()
                if not g.drag then return end
                g.drag = false
                g:SetScript("OnUpdate", nil)
                ghost:Hide()
                bar:SetAlpha(0.35)
                if target then
                    DB.scale = math.floor(target * 100 + 0.5) / 100
                    applyScale()
                end
            end)
            grips[#grips + 1] = g
        end
        grip("left")
        grip("top")
        grip("corner")
        -- Settings > Display > Lock phone size: the handles go away entirely.
        pages.applySizeLock = function() for _, g in ipairs(grips) do g:SetShown(not DB.lockSize) end end
        pages.applySizeLock()
    end)()
    showPage("home")

    for chatType in pairs(ROUTE) do pcall(self.RegisterEvent, self, "CHAT_MSG_" .. chatType) end
    for _, m in ipairs(MSGTYPES) do pcall(self.RegisterEvent, self, "CHAT_MSG_" .. m[1]) end
    pcall(self.RegisterEvent, self, "PLAYER_ENTERING_WORLD")
    for _, ev in ipairs({ "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED" }) do
        if not pcall(self.RegisterUnitEvent, self, ev, "player") then pcall(self.RegisterEvent, self, ev) end
    end

    -- Everything the main chat window prints that has no app (system, loot, addon output)
    -- goes to Notifications. This client's AddMessage is (text, r, g, b, id, accessID,
    -- typeID, event, eventArgs); the chat type id doesn't match ChatTypeInfo here, the event does.
    hooksecurefunc(DEFAULT_CHAT_FRAME, "AddMessage", function(_, msg, r, g, b, _, _, _, ev)
        -- Chat types with an app or a switch reach the phone through onChat, only where they are on.
        if type(ev) == "string" and (ROUTE[ev:sub(10)] or MSGTYPES[ev:sub(10)]) then return end
        deliver(apps.Notifications, { msg = msg, r = r, g = g, b = b, preview = msg, note = true, time = date("%H:%M") })
    end)

    startQuests()
    startIntegrations()

    local found = rivals()
    if #found > 0 and not DB.ignoreRivals then C_Timer.After(3, function() askRivals(found) end) end
end)

SLASH_PHONECHAT1 = "/phone"
SlashCmdList.PHONECHAT = function() PhoneChat_Toggle() end
