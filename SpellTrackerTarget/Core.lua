-- Spell Tracker Target - Core
--
-- WoW Forever hides aura data from addons in combat and blocks the combat
-- log. So this addon does not read debuffs itself. It builds the bars and
-- hands them to Blizzard's AuraContainer. The game puts your debuffs on the
-- bars and drains them by itself, in and out of combat.
--
-- Hunters: each Summon Hawk sits in a totem slot (2 and 3). The hawk bars
-- are driven by the game's totem timers and take the spots nearest the
-- anchor. The debuff bars move along when hawks come and go.

local ADDON_NAME, ns = ...

local min, max = math.min, math.max
local format = string.format

local BACKDROP_TEMPLATE = BackdropTemplateMixin and "BackdropTemplate" or nil
local HAWK_NAME = "Summon Hawk"
local HAWK_MAX = 2
local HAWK_DURATION = 18
local HAWK_CAST_WINDOW = 3 -- the hawk lands about 1 second after the cast
-- Summon Hawk ranks 1-4. The spell name is checked too.
local HAWK_SPELL_IDS = { [1293241] = true, [1293525] = true, [1293526] = true, [1293527] = true }
local HAWK_SLOTS = { 2, 3 }
-- Shift that centers the bars over a Forever nameplate (health bar plus
-- level box). Found by testing in game.
local NAMEPLATE_CENTER_X = 10

ns.FONTS = {
    { name = "Friz Quadrata", path = "Fonts\\FRIZQT__.TTF" },
    { name = "Arial Narrow",  path = "Fonts\\ARIALN.TTF" },
    { name = "Morpheus",      path = "Fonts\\MORPHEUS.TTF" },
    { name = "Skurri",        path = "Fonts\\SKURRI.TTF" },
}

-- Bar texture used by the 4.8.0 builds that shipped custom art. That art is
-- gone, so saved settings that still point at it fall back to Classic.
local REMOVED_TEXTURE = "Interface\\AddOns\\SpellTrackerTarget\\" .. "Med" .. "ia\\BarGradient"

ns.TEXTURES = {
    { name = "Classic", path = "Interface\\TargetingFrame\\UI-StatusBar" },
    { name = "Smooth",  path = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" },
    { name = "Glossy",  path = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar" },
    { name = "Flat",    path = "Interface\\Buttons\\WHITE8X8" },
}

ns.SORTS = {
    { name = "Soonest first", key = "soonest" },
    { name = "Longest first", key = "longest" },
}

ns.defaults = {
    barWidth = 200,
    barHeight = 18,
    barSpacing = 2,
    maxBars = 10,
    texture = "Interface\\TargetingFrame\\UI-StatusBar",
    sort = "longest",
    font = "Fonts\\FRIZQT__.TTF",
    fontSize = 11,
    outline = true,
    -- WoW Forever look: bright sky-cyan debuffs, golden-yellow hawks.
    color = { r = 0.26, g = 0.71, b = 0.96 },
    hawkColor = { r = 0.96, g = 0.84, b = 0.23 },
    onlyMine = true,
    trackHawk = true,
    showIcons = true,
    showBackground = true,
    growUp = true,
    attachNameplate = true,
    nameplateScale = 70,
    nameplateOffset = 10,
    nameplateCenter = true,
    nameplateX = 0,
    nameplateMaxBars = 5,
    hawksOnPlate = true,
    iconMode = false,
    iconSize = 28,
    hideBlizzardDebuffs = true,
    onlyInCombat = false,
    hideTooltipInCombat = true,
    locked = true,
}

-- Keys that are not settings and survive a reset.
local KEEP_ON_RESET = { layoutVersion = true, styleVersion = true, savedBlizzDebuffs = true, debugLog = true }
-- Old keys from earlier versions.
local OLD_KEYS = { "learned", "colorByType", "hideWhenEmpty", "showTitle", "showBuffs", "hawkIDs",
    "refreshGlow", "glowSeconds" }
-- Bump to apply new defaults once to old saved settings.
local LAYOUT_VERSION = 4
-- 4.8.0 color restyle, tracked separately so layoutVersion keeps its meaning.
local STYLE_VERSION = 1
local OLD_COLOR = { r = 0.20, g = 0.55, b = 1.00 }
local OLD_HAWK = { r = 0.85, g = 0.63, b = 0.17 }

local function IsColor(c, o)
    return type(c) == "table" and c.r == o.r and c.g == o.g and c.b == o.b
end

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil or type(dst[k]) ~= type(v) then
            dst[k] = v
        end
    end
    return dst
end
ns.CopyDefaults = CopyDefaults

local function DeepCopy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = DeepCopy(v) end
    return c
end

-- While /stt debug runs, lines go into a log instead of the chat.
local function Print(...)
    if ns.capture then
        local parts = {}
        for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
        ns.capture[#ns.capture + 1] = table.concat(parts, " ")
        return
    end
    print("|cffffd100Spell Tracker Target:|r", ...)
end
ns.Print = Print

-- PLAYER_REGEN_DISABLED fires just before InCombatLockdown() turns true, so the
-- combat events also keep ns.inCombat.
local function InCombat()
    return (ns.inCombat or (InCombatLockdown and InCombatLockdown())) and true or false
end

-- Moving the bars and changing settings are blocked in combat: the game can
-- refuse to move or re-anchor the bars then, which left them broken until /reload.
function ns:CombatLocked()
    return InCombat()
end

local COMBAT_MSG_GAP = 3
local lastCombatMsg

-- Say that something is disabled in combat, at most once every few seconds.
function ns:CombatBlocked(what)
    local now = GetTime and GetTime() or 0
    if lastCombatMsg and now >= lastCombatMsg and now - lastCombatMsg < COMBAT_MSG_GAP then return end
    lastCombatMsg = now
    Print((what or "changing settings") .. " is disabled in combat.")
end

local function FormatTime(t)
    if t >= 3600 then
        return format("%dh", math.ceil(t / 3600))
    elseif t >= 60 then
        return format("%dm", math.ceil(t / 60))
    elseif t >= 10 then
        return format("%d s", math.ceil(t))
    end
    return format("%.1f s", t)
end
ns.FormatTime = FormatTime

local function IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) and true or false
end

---------------------------------------------------------------------------
-- Look
---------------------------------------------------------------------------

local FALLBACK_FONT = "Fonts\\FRIZQT__.TTF"
local ICON_BORDER = {
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
}

function ns:SetFont(fs, size)
    local flags = self.db.outline and "OUTLINE" or ""
    fs:SetFont(self.db.font, size, flags)
    if not fs:GetFont() then
        fs:SetFont(STANDARD_TEXT_FONT or FALLBACK_FONT, size, flags)
    end
    if self.db.outline then
        fs:SetShadowOffset(0, 0)
    else
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(1, -1)
    end
end

function ns:RowSize()
    local db = self.db
    local iconW = db.showIcons and (db.barHeight + 2) or 0
    return db.barWidth + iconW, db.barHeight
end

-- One bar: icon, status bar, background, border, spark, name, time, count.
-- "holder" is one of Blizzard's aura buttons (real bars) or a plain frame
-- (sample bars). "isHawk" picks the hawk color.
function ns:CreateParts(holder, isReal, isHawk)
    local p = { holder = holder, isReal = isReal, isHawk = isHawk }

    p.icon = holder:CreateTexture(nil, "ARTWORK")
    p.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    -- Thin dark border around the square spell icon.
    p.iconBorder = CreateFrame("Frame", nil, holder, BACKDROP_TEMPLATE)
    if p.iconBorder.SetBackdrop then
        p.iconBorder:SetBackdrop(ICON_BORDER)
        p.iconBorder:SetBackdropBorderColor(0.02, 0.03, 0.04, 1)
    end
    p.iconBorder:SetPoint("TOPLEFT", p.icon, "TOPLEFT", -1, 1)
    p.iconBorder:SetPoint("BOTTOMRIGHT", p.icon, "BOTTOMRIGHT", 1, -1)

    -- Clock sweep over the icon (icon mode).
    p.cooldown = CreateFrame("Cooldown", nil, holder, "CooldownFrameTemplate")
    p.cooldown:SetAllPoints(p.icon)
    p.cooldown:SetHideCountdownNumbers(true)
    p.cooldown:SetDrawEdge(false)
    p.cooldown:SetReverse(true)

    p.status = CreateFrame("StatusBar", nil, holder)
    p.status:SetMinMaxValues(0, 1)
    p.status:SetValue(1)

    p.bg = p.status:CreateTexture(nil, "BACKGROUND")
    p.bg:SetAllPoints(p.status)

    p.border = CreateFrame("Frame", nil, p.status, BACKDROP_TEMPLATE)
    p.border:SetPoint("TOPLEFT", p.status, "TOPLEFT", -1, 1)
    p.border:SetPoint("BOTTOMRIGHT", p.status, "BOTTOMRIGHT", 1, -1)

    p.spark = p.border:CreateTexture(nil, "OVERLAY")
    p.spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    p.spark:SetBlendMode("ADD")

    -- Text sits on its own layer so it stays visible in icon mode.
    p.textFrame = CreateFrame("Frame", nil, holder)
    p.textFrame:SetAllPoints(holder)
    p.time = p.textFrame:CreateFontString(nil, "OVERLAY")
    p.name = p.textFrame:CreateFontString(nil, "OVERLAY")
    p.count = p.textFrame:CreateFontString(nil, "OVERLAY")
    if p.name.SetWordWrap then p.name:SetWordWrap(false) end

    self:WatchCountText(p)
    self:StyleParts(p) -- sets fonts before any text is set
    return p
end

-- Puts the spark on the moving edge of the fill. For bars the game drives.
local function AnchorSpark(p)
    local fill = p.status:GetStatusBarTexture()
    p.spark:ClearAllPoints()
    if fill then
        p.spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)
    else
        p.spark:Hide()
    end
end

-- Stack count right after the spell name (bar mode). The name fontstring is
-- anchored on both sides, so its right edge is not the end of the text: use
-- the text width when the game lets us read it.
function ns:PlaceInlineCount(p)
    if not p or not p.count or not p.name then return end
    if self.db and self.db.iconMode then return end
    local w
    local get = p.name.GetUnboundedStringWidth or p.name.GetStringWidth
    if get then
        local ok, width = pcall(get, p.name)
        if ok and not IsSecret(width) and type(width) == "number" then w = width end
    end
    p.count:ClearAllPoints()
    if w then
        p.count:SetPoint("LEFT", p.name, "LEFT", w + 4, 0)
    elseif p.time then
        -- Width hidden: keep the count just left of the timer.
        p.count:SetPoint("RIGHT", p.time, "LEFT", -4, 0)
    else
        p.count:SetPoint("LEFT", p.name, "LEFT", 0, 0)
    end
end

-- Show a plain stack count as "(2)". Secret or already formatted text is left alone.
local function ParenthesizeCount(fs, text)
    if fs.sttCount or type(text) ~= "string" or IsSecret(text) then return end
    if text:match("^%d+$") and text ~= "0" and text ~= "1" then
        fs.sttCount = true
        pcall(fs.SetText, fs, "(" .. text .. ")")
        fs.sttCount = false
    end
end

function ns:WatchCountText(p)
    if p.countWatch or not hooksecurefunc or not p.count then return end
    p.countWatch = true
    pcall(hooksecurefunc, p.count, "SetText", function(fs, text)
        ParenthesizeCount(fs, text)
        if not (ns.db and ns.db.iconMode) then pcall(ns.PlaceInlineCount, ns, p) end
    end)
    if p.name then
        pcall(hooksecurefunc, p.name, "SetText", function()
            if not (ns.db and ns.db.iconMode) then pcall(ns.PlaceInlineCount, ns, p) end
        end)
    end
end

function ns:StyleParts(p)
    local db = self.db
    local w, h = db.barWidth, db.barHeight
    local rowW = self:RowSize()
    local iconMode = db.iconMode

    -- Layers: bar, then sweep, then text.
    local base = p.holder:GetFrameLevel()
    p.status:SetFrameLevel(base + 1)
    p.border:SetFrameLevel(base + 2)
    p.iconBorder:SetFrameLevel(base + 2)
    p.cooldown:SetFrameLevel(base + 3)
    p.textFrame:SetFrameLevel(base + 4)

    p.icon:ClearAllPoints()
    p.status:ClearAllPoints()
    p.time:ClearAllPoints()
    p.name:ClearAllPoints()
    p.count:ClearAllPoints()

    if iconMode then
        local size = db.iconSize
        p.holder:SetSize(size, size)
        p.iconBorder:Hide()
        p.icon:SetAllPoints(p.holder)
        p.icon:SetAlpha(1)
        p.status:SetPoint("LEFT", p.holder, "LEFT", 0, 0)
        p.status:SetSize(size, size)
        p.status:SetAlpha(0)
        p.cooldown:SetAlpha(1)
        p.time:SetPoint("CENTER", p.icon, "CENTER", 0, 0)
        p.time:SetJustifyH("CENTER")
        p.name:SetPoint("LEFT", p.holder, "LEFT", 0, 0)
        p.name:SetAlpha(0)
        p.count:SetPoint("BOTTOMRIGHT", p.icon, "BOTTOMRIGHT", 1, 0)
        p.count:SetAlpha(1)
    else
        p.holder:SetSize(rowW, h)
        p.icon:SetPoint("LEFT", p.holder, "LEFT", 0, 0)
        if db.showIcons then
            p.icon:SetSize(h, h)
            p.icon:SetAlpha(1)
            p.iconBorder:Show()
            p.status:SetPoint("LEFT", p.icon, "RIGHT", 2, 0)
        else
            p.icon:SetSize(1, h)
            p.icon:SetAlpha(0)
            p.iconBorder:Hide()
            p.status:SetPoint("LEFT", p.holder, "LEFT", 0, 0)
        end
        p.status:SetSize(w, h)
        p.status:SetAlpha(1)
        p.cooldown:SetAlpha(0)
        p.time:SetPoint("RIGHT", p.status, "RIGHT", -4, 0)
        p.time:SetJustifyH("RIGHT")
        p.name:SetPoint("LEFT", p.status, "LEFT", 4, 0)
        p.name:SetPoint("RIGHT", p.status, "RIGHT", -36, 0)
        p.name:SetJustifyH("LEFT")
        p.name:SetAlpha(1)
        -- Stack count inline after the spell name, in yellow: "Serpent Sting (2)".
        self:PlaceInlineCount(p)
        p.count:SetAlpha(1)
    end
    if iconMode then
        p.count:SetJustifyH("RIGHT")
        p.count:SetTextColor(1, 1, 1)
    else
        p.count:SetJustifyH("LEFT")
        p.count:SetTextColor(1, 0.82, 0)
    end

    p.status:SetStatusBarTexture(db.texture)
    -- Flat near-black track (#0B0F14), whatever bar texture is chosen.
    p.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    p.bg:SetVertexColor(0.043, 0.059, 0.078, 0.95)
    local c = p.isHawk and db.hawkColor or db.color
    p.status:SetStatusBarColor(c.r, c.g, c.b)
    if p.isReal or p.isTimer then AnchorSpark(p) end

    -- No outline around the bar. The border frame stays only as the spark's
    -- parent and never gets a backdrop edge.
    p.bg:SetAlpha(db.showBackground and 1 or 0)
    if p.border.SetBackdrop then p.border:SetBackdrop(nil) end

    p.spark:SetSize(14, h * 2)
    p.spark:SetAlpha(0.9)

    self:SetFont(p.name, db.fontSize)
    self:SetFont(p.time, db.fontSize)
    self:SetFont(p.count, max(db.fontSize - 1, 7))

    if p.isReal and p.holder.SetHideTooltipInCombat then
        p.holder:SetHideTooltipInCombat(db.hideTooltipInCombat and true or false)
    end
end

---------------------------------------------------------------------------
-- Real bars (Blizzard AuraContainer)
---------------------------------------------------------------------------

ns.realParts = {}

-- Called by Blizzard for every bar it makes, before login finishes.
function ns:InitAuraButton(button)
    local p = self:CreateParts(button, true, false)
    self.realParts[#self.realParts + 1] = p

    button:SetIcon(p.icon)
    button:SetSpellName(p.name)
    button:SetDurationText(p.time, {})
    button:SetApplicationCount(p.count, {})
    ns:WatchCountText(p)

    local barOptions = {}
    if Enum and Enum.StatusBarTimerDirection then
        barOptions.direction = Enum.StatusBarTimerDirection.RemainingTime
    end
    button:SetDurationBar(p.status, barOptions)
    AnchorSpark(p)
    button:SetDurationCooldown(p.cooldown)

    if button.SetTooltipAnchorPoint then
        button:SetTooltipAnchorPoint("ANCHOR_RIGHT")
    end
    if button.SetHideTooltipInCombat then
        button:SetHideTooltipInCombat(self.db.hideTooltipInCombat and true or false)
    end
end

local function SortArgs(db)
    if not (AuraContainerSortMethod and AuraContainerSortDirection) then return nil, nil end
    local dir = (db.sort == "longest") and AuraContainerSortDirection.Reverse or AuraContainerSortDirection.Normal
    return AuraContainerSortMethod.ExpirationOnly, dir
end

local function DebuffFilter(db)
    return db.onlyMine and "HARMFUL|PLAYER" or "HARMFUL"
end

local function MakeContainer(name, parent, unit)
    local ok, c = pcall(CreateFrame, "AuraContainer", name, parent, "CustomAuraContainerTemplate")
    if not ok or type(c) ~= "table" or not c.AddAuraGroup then
        return nil, ok and "AuraContainer not found in this game version." or tostring(c)
    end
    local okSetup, err = pcall(function()
        c:SetUnit(unit)
        c:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Vertical)
    end)
    if not okSetup then
        return nil, tostring(err)
    end
    return c
end

function ns:CreateContainers()
    local db = self.db
    local sortMethod, sortDir = SortArgs(db)
    local layout = { elementSpacing = db.barSpacing, groupSpacing = db.barSpacing }

    -- Your debuffs on the target.
    local c, err = MakeContainer("SpellTrackerTargetAuras", self.frame, "target")
    if not c then
        self.containerError = err
        return
    end
    local ok, e = pcall(function()
        c:AddAuraGroup("debuffs", DebuffFilter(db), {
            maxFrameCount = db.maxBars,
            initializeFrame = function(button)
                local okInit, errInit = pcall(ns.InitAuraButton, ns, button)
                if not okInit then ns.initError = errInit end
            end,
            candidateFilters = { maxDuration = 86400 },
            sortMethod = sortMethod,
            sortDirection = sortDir,
            layout = layout,
        })
    end)
    if not ok then
        self.containerError = tostring(e)
        return
    end
    self.container = c
end

-- Settings the container handles itself. Safe at any time, also in combat.
function ns:ApplyContainerSettings()
    local c, db = self.container, self.db
    local dir = AnchorUtil and AnchorUtil.FlowDirection
    local axis = AnchorUtil and AnchorUtil.FlowLayoutAxis
    if not c or not dir or not axis then return end
    local sortMethod, sortDir = SortArgs(db)
    local layout = { elementSpacing = db.barSpacing, groupSpacing = db.barSpacing }

    local ok, err = pcall(function()
        local up = ns:GrowsUp()
        if db.iconMode then
            -- Icons in a row; new rows stack away from the anchor.
            c:SetFlowLayoutAxis(axis.Horizontal)
        else
            c:SetFlowLayoutAxis(axis.Vertical)
        end
        c:SetFlowLayoutAnchorPoint(up and "BOTTOMLEFT" or "TOPLEFT")
        c:SetFlowLayoutGrowthDirection(dir.Right, up and dir.Up or dir.Down)
        c:SetAuraGroupLayout("debuffs", layout)
        c:SetAuraGroupFilterString("debuffs", DebuffFilter(db))
        if sortMethod then c:SetAuraGroupSortMethod("debuffs", sortMethod, sortDir) end
    end)
    if not ok then self.containerError = tostring(err) end
    self:UpdateMaxBars()
    self:PlaceDebuffs()
end

-- Fewer bars over a nameplate, if set.
function ns:EffectiveMaxBars()
    local db = self.db
    if self.attachedPlate then
        return min(db.maxBars, db.nameplateMaxBars)
    end
    return db.maxBars
end

function ns:UpdateMaxBars()
    local c = self.container
    if not c then return end
    local n = self:EffectiveMaxBars()
    if self.appliedMaxBars == n then return end
    if pcall(c.SetAuraGroupMaxFrameCount, c, "debuffs", n) then
        self.appliedMaxBars = n
    end
end

-- Are the hawk bars in the same stack as the debuffs?
function ns:HawksWithDebuffs()
    return not (self.attachedPlate and not self.db.hawksOnPlate)
end

-- Debuff bars start right after the hawk bars (or at the anchor if there
-- are no hawks). Our own frames, so this also works in combat.
function ns:PlaceDebuffs()
    local c, db = self.container, self.db
    if not c then return end
    local _, h = self:RowSize()
    local hawks = self:HawksWithDebuffs() and (self.hawkCount or 0) or 0
    local offset
    if db.iconMode then
        offset = hawks > 0 and (db.iconSize + db.barSpacing) or 0
    else
        offset = hawks * (h + db.barSpacing)
    end
    c:ClearAllPoints()
    local up = ns:GrowsUp()
    if db.iconMode then
        -- The row stays centered over the anchor as it grows.
        if up then
            c:SetPoint("BOTTOM", self.frame, "BOTTOM", 0, offset)
        else
            c:SetPoint("TOP", self.frame, "TOP", 0, -offset)
        end
    elseif up then
        c:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", 0, offset)
    else
        c:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 0, -offset)
    end
end

-- Size, font, color and texture of the real bars. Blizzard locks the bars
-- in combat, so this waits until combat ends.
function ns:StyleRealBars()
    if InCombat() then
        self.pendingStyle = true
        return
    end
    self.pendingStyle = false
    local failed = false
    for i = 1, #self.realParts do
        if not pcall(self.StyleParts, self, self.realParts[i]) then
            failed = true
        end
    end
    self:UpdateHawkIcons()
    if failed and not self.warnedStyle then
        self.warnedStyle = true
        Print("some changes show after /reload.")
    end
end

---------------------------------------------------------------------------
-- Enemy check: debuff bars show only for an enemy target.
---------------------------------------------------------------------------

function ns:IsEnemyTarget()
    if not UnitExists("target") then return false end
    local ok, can = pcall(UnitCanAttack, "player", "target")
    if not ok or IsSecret(can) then return true end -- unsure: let the game decide
    return can and true or false
end

function ns:RefreshTarget()
    self:UpdateVisibility()
    if self.container and self.container:IsShown() then
        pcall(self.container.UpdateAllAuras, self.container)
    end
end

---------------------------------------------------------------------------
-- Summon Hawk (hunters)
-- Each hawk lives in a totem slot (2 and 3). In combat the game hides most
-- totem details, but it still hands out a timer object for each slot. The
-- hawk bars run on that timer, so the game drains them. When a hawk dies
-- its slot empties and its bar goes away.
-- To know how many hawks are out (to place the debuff bars), we read the
-- slot when we may, and otherwise follow your Summon Hawk casts.
---------------------------------------------------------------------------

local hawkSlots = {}     -- slot -> expiration time (our estimate) while a hawk is out
local pendingCasts = {}  -- times of Summon Hawk casts whose hawk has not landed yet
local hawkParts = {}     -- slot -> bar parts
ns.hawkSlots = hawkSlots

local function SpellNameOf(spellID)
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, spellID)
        if ok then return name end
    end
    if GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, spellID)
        if ok then return name end
    end
    return nil
end

-- Official icon of a spell, straight from the game. nil if unknown.
function ns:SpellIcon(spell)
    if spell == nil then return nil end
    local get = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
    if not get then return nil end
    local ok, icon = pcall(get, spell)
    if ok and not IsSecret(icon) and icon then return icon end
    return nil
end

-- Icon of the "Summon Hawk" spell itself.
function ns:HawkIcon()
    return self:SpellIcon(HAWK_NAME) or self:SpellIcon(1293241)
end

function ns:UpdateHawkIcons()
    local icon = self:HawkIcon()
    if not icon then return end
    for _, p in pairs(hawkParts) do
        p.icon:SetTexture(icon)
    end
end

function ns:IsHawkCast(spellID)
    if type(spellID) ~= "number" or IsSecret(spellID) then return false end
    if HAWK_SPELL_IDS[spellID] then return true end
    local name = SpellNameOf(spellID)
    return not IsSecret(name) and name ~= nil and name == HAWK_NAME
end

local function HasTotemTimers()
    return GetTotemDuration ~= nil and GetTotemInfo ~= nil
end

local function SlotIsSecret(slot)
    if C_Secrets and C_Secrets.ShouldTotemSlotBeSecret then
        local ok, secret = pcall(C_Secrets.ShouldTotemSlotBeSecret, slot)
        if not ok then return false end
        -- Check "secret" first: testing a secret value is an error.
        if IsSecret(secret) then return true end
        return secret and true or false
    end
    return false
end

local function GetSlotDuration(slot)
    if not GetTotemDuration then return nil end
    local ok, d = pcall(GetTotemDuration, slot)
    if ok then return d end
    return nil
end

-- true / false, or nil when the game hides it.
local function DurationIsZero(d)
    -- No timer object: unknown, not zero (a hidden slot can give nil).
    if d == nil then return nil end
    local ok, zero = pcall(d.IsZero, d)
    if ok and not IsSecret(zero) then return zero and true or false end
    return nil
end

-- "active", expiration, name  |  "empty"  |  "unknown"
local function ReadSlot(slot)
    if not GetTotemInfo or SlotIsSecret(slot) then return "unknown" end
    local ok, have, name, start, duration = pcall(GetTotemInfo, slot)
    if not ok or IsSecret(have) or IsSecret(name) or IsSecret(start) or IsSecret(duration) then
        return "unknown"
    end
    if have and name and name ~= "" and type(start) == "number" and type(duration) == "number" and duration > 0 then
        return "active", start + duration, name
    end
    return "empty"
end

local function IsHawkSlotNumber(slot)
    return slot == HAWK_SLOTS[1] or slot == HAWK_SLOTS[2]
end

local function PrunePending(now)
    for i = #pendingCasts, 1, -1 do
        if now - pendingCasts[i] > HAWK_CAST_WINDOW then table.remove(pendingCasts, i) end
    end
end

local function TakePending()
    if #pendingCasts > 0 then
        table.remove(pendingCasts, 1)
        return true
    end
    return false
end

-- Update our record of one totem slot. "resync" re-reads without casts.
function ns:UpdateHawkSlot(slot, resync)
    if type(slot) ~= "number" or IsSecret(slot) then return end
    local now = GetTime()
    PrunePending(now)
    local state, expiration, name = ReadSlot(slot)

    if state == "active" then
        if name:find("Hawk") or IsHawkSlotNumber(slot) then
            hawkSlots[slot] = expiration
            if not resync then TakePending() end
        else
            hawkSlots[slot] = nil
        end
    elseif state == "empty" then
        hawkSlots[slot] = nil
    else
        -- The game hides this slot. Use the timer object and your casts.
        if not IsHawkSlotNumber(slot) then return end
        local zero = DurationIsZero(GetSlotDuration(slot))
        if zero == true then
            hawkSlots[slot] = nil
        elseif resync then
            -- Nothing new to go on: keep what we had.
        elseif TakePending() then
            hawkSlots[slot] = now + HAWK_DURATION          -- new hawk, or a refresh
        elseif zero == false then
            hawkSlots[slot] = hawkSlots[slot] or (now + HAWK_DURATION)
        -- else: duration unreadable and no cast, nothing new to go on: keep what we had.
        end
    end
end

function ns:DebugSlot(slot)
    local state, expiration, name = ReadSlot(slot)
    return state, expiration, name
end

function ns:ResyncHawks()
    if not (self.isHunter and HasTotemTimers()) then return end
    for i = 1, (MAX_TOTEMS or 4) do
        self:UpdateHawkSlot(i, true)
    end
    self:LayoutHawks()
end

function ns:OnTotemUpdate(slot)
    -- Keep our records current even while "Summon Hawk timers" is off,
    -- so turning it back on never re-shows a hawk that died meanwhile.
    if not self.isHunter then return end
    self:UpdateHawkSlot(slot, false)
    self:LayoutHawks()
end

function ns:OnPlayerCast(spellID)
    -- Record casts while tracking is off too (LayoutHawks still hides the bars).
    if not self.isHunter or not self:IsHawkCast(spellID) then return end
    local now = GetTime()
    if HasTotemTimers() then
        pendingCasts[#pendingCasts + 1] = now
    else
        -- No totem timers in this game version: plain 18 second timers.
        local slotA, slotB = HAWK_SLOTS[1], HAWK_SLOTS[2]
        local slot
        if not hawkSlots[slotA] then slot = slotA
        elseif not hawkSlots[slotB] then slot = slotB
        elseif hawkSlots[slotA] <= hawkSlots[slotB] then slot = slotA
        else slot = slotB end
        hawkSlots[slot] = now + HAWK_DURATION
        self:LayoutHawks()
    end
end

function ns:ClearHawks()
    for k in pairs(hawkSlots) do hawkSlots[k] = nil end
    for i = #pendingCasts, 1, -1 do pendingCasts[i] = nil end
    self:LayoutHawks()
end

local secondsFormatter

-- A fresh SecondsFormatter spells the unit out ("5 seconds"). Switch the
-- Summon Hawk timer to the one-letter "s", keep the space and lowercase it,
-- so it reads "5 s" like the debuff bars and FormatTime.
-- Native SecondsFormatter (C_StringUtil) uses Enum.SecondsFormatterAbbreviation
-- (None 0, Truncate 1, OneLetter 2) and Enum.SecondsFormatterIntervalWhitespace
-- (Preserve 0); the older Lua mixin table SecondsFormatter.Abbreviation is
-- 1-based (OneLetter 3), so only use it when the Enum is missing.
local function ConfigureSecondsFormatter(f)
    local abbrEnum = Enum and Enum.SecondsFormatterAbbreviation
    local oneLetter
    if abbrEnum and abbrEnum.OneLetter ~= nil then
        oneLetter = abbrEnum.OneLetter
    elseif not abbrEnum and type(SecondsFormatter) == "table" and type(SecondsFormatter.Abbreviation) == "table" then
        oneLetter = SecondsFormatter.Abbreviation.OneLetter
    end
    if oneLetter ~= nil and f.SetDefaultAbbreviation then
        pcall(f.SetDefaultAbbreviation, f, oneLetter)
    end
    if f.SetConvertToLower then
        pcall(f.SetConvertToLower, f, true)
    end
    if f.SetStripIntervalWhitespace then
        local wsEnum = Enum and Enum.SecondsFormatterIntervalWhitespace
        if wsEnum and wsEnum.Preserve ~= nil then
            pcall(f.SetStripIntervalWhitespace, f, wsEnum.Preserve)
        elseif not wsEnum then
            pcall(f.SetStripIntervalWhitespace, f, false)
        end
    end
end

local function HawkBar(slot)
    local p = hawkParts[slot]
    if p then return p end
    p = ns:CreateParts(CreateFrame("Frame", nil, ns.hawkFrame), false, true)
    p.isTimer = HasTotemTimers()
    p.name:SetText(HAWK_NAME)
    p.count:SetText("")
    p.icon:SetTexture(ns:HawkIcon() or "Interface\\Icons\\INV_Misc_QuestionMark")
    if p.isTimer and C_DurationUtil and C_DurationUtil.CreateDurationTextBinding then
        local ok, binding = pcall(C_DurationUtil.CreateDurationTextBinding)
        if ok and binding then
            binding:SetFontString(p.time)
            if not secondsFormatter and C_StringUtil and C_StringUtil.CreateSecondsFormatter then
                local okF, f = pcall(C_StringUtil.CreateSecondsFormatter)
                if okF and f then
                    ConfigureSecondsFormatter(f)
                    secondsFormatter = f
                end
            end
            if secondsFormatter then binding:SetFormatter(secondsFormatter) end
            p.binding = binding
        end
    end
    ns:StyleParts(p)
    hawkParts[slot] = p
    return p
end

function ns:StyleHawkBars()
    for _, p in pairs(hawkParts) do
        self:StyleParts(p)
    end
end

function ns:LayoutHawks()
    if not self.frame then return end
    local db, now = self.db, GetTime()
    local active = {}
    if self.isHunter and db.trackHawk then
        for slot, expiration in pairs(hawkSlots) do
            if expiration > now - 0.5 then
                active[#active + 1] = slot
            else
                hawkSlots[slot] = nil
            end
        end
    end
    table.sort(active, function(a, b)
        if hawkSlots[a] == hawkSlots[b] then return a < b end
        if db.sort == "soonest" then return hawkSlots[a] < hawkSlots[b] end
        return hawkSlots[a] > hawkSlots[b]
    end)

    local _, h = self:RowSize()
    local sp = db.barSpacing
    local up = ns:GrowsUp()
    -- With the debuffs (on the nameplate or not), or alone at the normal spot.
    local together = self:HawksWithDebuffs()
    local anchor = together and self.frame or self.hawkHome
    self.hawkFrame:SetScale(together and (self.frameScale or 1) or 1)

    local n = #active
    local size = db.iconSize
    local shown = {}
    for i, slot in ipairs(active) do
        local p = HawkBar(slot)
        shown[slot] = true
        p.holder:ClearAllPoints()
        if db.iconMode then
            -- A centered row of hawk icons.
            local x = (i - 1) * (size + sp) - (n - 1) * (size + sp) / 2
            if up then
                p.holder:SetPoint("BOTTOM", anchor, "BOTTOM", x, 0)
            else
                p.holder:SetPoint("TOP", anchor, "TOP", x, 0)
            end
        elseif up then
            p.holder:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", 0, (i - 1) * (h + sp))
        else
            p.holder:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, -(i - 1) * (h + sp))
        end
        if p.isTimer then
            local d = GetSlotDuration(slot)
            if d then
                pcall(function()
                    p.status:SetTimerDuration(d, Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.RemainingTime)
                    p.cooldown:SetCooldownFromDurationObject(d, true)
                    if p.binding then
                        p.binding:SetDuration(d)
                        p.binding:SetEnabled(true)
                    end
                    -- Safety net: hide the bar if the game says the slot is empty.
                    p.holder:SetAlphaFromBoolean(d:IsZero(), 0, 1)
                end)
            end
        else
            p.status:SetMinMaxValues(0, HAWK_DURATION)
            p.cooldown:SetCooldown(hawkSlots[slot] - HAWK_DURATION, HAWK_DURATION)
        end
        p.holder:Show()
    end
    for slot, p in pairs(hawkParts) do
        if not shown[slot] then p.holder:Hide() end
    end
    self.hawkCount = #active
    self.hawkActive = active
    self:PlaceDebuffs()
end

-- Every few frames: drop expired hawks; run the plain timers if needed.
function ns:TickHawks()
    local now = GetTime()
    local changed = false
    for slot, expiration in pairs(hawkSlots) do
        if expiration <= now - 0.5 then changed = true end
    end
    if changed then
        self:LayoutHawks()
        return
    end
    for _, slot in ipairs(self.hawkActive or {}) do
        local p = hawkParts[slot]
        if p and not p.isTimer then
            local rem = max(hawkSlots[slot] - now, 0)
            p.status:SetValue(rem)
            p.time:SetText(FormatTime(rem))
            local pct = min(rem / HAWK_DURATION, 1)
            p.spark:ClearAllPoints()
            p.spark:SetPoint("CENTER", p.status, "LEFT", p.status:GetWidth() * pct, 0)
            p.spark:SetShown(pct > 0 and pct < 1)
        end
    end
end

---------------------------------------------------------------------------
-- Sample bars (test mode, Edit Mode, unlocked)
---------------------------------------------------------------------------

-- Icons come from the game (official spell icons). The file path is only
-- used if the game does not know the spell.
local QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"
local TEST_AURAS = {
    { name = "Summon Hawk",       duration = 18, hawk = true },
    { name = "Summon Hawk",       duration = 18, hawk = true },
    { name = "Flame Shock",       spellID = 8050, duration = 12, file = "Interface\\Icons\\Spell_Fire_FlameShock" },
    { name = "Serpent Sting",     spellID = 1978, duration = 15, file = "Interface\\Icons\\Ability_Hunter_Quickshot" },
    { name = "Corruption",        spellID = 172,  duration = 18, file = "Interface\\Icons\\Spell_Shadow_AbominationExplosion" },
    { name = "Shadow Word: Pain", spellID = 589,  duration = 24, file = "Interface\\Icons\\Spell_Shadow_ShadowWordPain" },
    { name = "Moonfire",          spellID = 8921, duration = 12, file = "Interface\\Icons\\Spell_Nature_StarFall" },
}

function ns:TestIcon(t)
    if t.hawk then
        return self:HawkIcon() or QUESTION_MARK
    end
    return self:SpellIcon(t.spellID) or self:SpellIcon(t.name) or t.file or QUESTION_MARK
end

local previewParts = {}
local previewList = {}
ns.previewParts = previewParts

-- Never in combat: sample bars must not take the place of the real ones.
function ns:IsPreview()
    if InCombat() then return false end
    return (self.testMode or self.editModeActive or not self.db.locked) and true or false
end

function ns:LayoutPreview()
    local db, pf = self.db, self.preview
    for i = #previewList, 1, -1 do previewList[i] = nil end

    local now = GetTime()
    local hawks, debuffs = {}, {}
    for i, t in ipairs(TEST_AURAS) do
        if not t.expiration or t.expiration <= now then
            t.expiration = now + t.duration * (0.3 + 0.1 * i)
        end
        if t.hawk then
            if db.trackHawk and self.isHunter and self:HawksWithDebuffs() then hawks[#hawks + 1] = t end
        else
            debuffs[#debuffs + 1] = t
        end
    end
    local function bySort(a, b)
        if db.sort == "longest" then return a.expiration > b.expiration end
        return a.expiration < b.expiration
    end
    table.sort(hawks, bySort)
    table.sort(debuffs, bySort)
    for _, t in ipairs(hawks) do previewList[#previewList + 1] = t end
    for i = 1, min(#debuffs, self:EffectiveMaxBars()) do previewList[#previewList + 1] = debuffs[i] end

    local n = #previewList
    local nHawks = #hawks
    local rowW, h = self:RowSize()
    local sp = db.barSpacing
    local size = db.iconSize
    local up = ns:GrowsUp()

    for i = 1, n do
        local a = previewList[i]
        local p = previewParts[i]
        if not p then
            p = self:CreateParts(CreateFrame("Frame", nil, pf), false, a.hawk)
            previewParts[i] = p
        else
            p.isHawk = a.hawk
            self:StyleParts(p)
        end
        p.aura = a
        p.icon:SetTexture(self:TestIcon(a))
        p.name:SetText(a.name)
        p.count:SetText("")
        p.status:SetMinMaxValues(0, a.duration)
        p.cooldown:SetCooldown(a.expiration - a.duration, a.duration)
        p.cooldown:Show()
        p.holder:ClearAllPoints()
        if db.iconMode then
            -- Row 1: hawks. Row 2: debuffs. Each row centered.
            local row, index, count
            if i <= nHawks then
                row, index, count = 0, i, nHawks
            else
                row, index, count = (nHawks > 0) and 1 or 0, i - nHawks, n - nHawks
            end
            local x = (index - 1) * (size + sp) - (count - 1) * (size + sp) / 2
            local y = row * (size + sp)
            if up then
                p.holder:SetPoint("BOTTOM", pf, "BOTTOM", x, y)
            else
                p.holder:SetPoint("TOP", pf, "TOP", x, -y)
            end
        elseif up then
            p.holder:SetPoint("BOTTOMLEFT", pf, "BOTTOMLEFT", 0, (i - 1) * (h + sp))
        else
            p.holder:SetPoint("TOPLEFT", pf, "TOPLEFT", 0, -(i - 1) * (h + sp))
        end
        p.holder:Show()
    end
    for i = n + 1, #previewParts do
        previewParts[i].holder:Hide()
        previewParts[i].aura = nil
    end
    self.previewCount = n

    pf:ClearAllPoints()
    if db.iconMode then
        local rows = ((nHawks > 0) and 1 or 0) + ((n - nHawks > 0) and 1 or 0)
        local widest = max(nHawks, n - nHawks)
        pf:SetSize(max(widest * (size + sp) - sp, rowW, 1), max(rows * (size + sp) - sp, 1))
        if up then
            pf:SetPoint("BOTTOM", self.frame, "BOTTOM", 0, 0)
        else
            pf:SetPoint("TOP", self.frame, "TOP", 0, 0)
        end
    else
        pf:SetSize(rowW, max(n * h + max(n - 1, 0) * sp, 1))
        if up then
            pf:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", 0, 0)
        else
            pf:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 0, 0)
        end
    end
    self:UpdatePreviewBars()
end

function ns:UpdatePreviewBars()
    local now = GetTime()
    for i = 1, self.previewCount or 0 do
        local p = previewParts[i]
        local a = p.aura
        local rem = a.expiration - now
        if rem <= 0 then
            self:LayoutPreview()
            return
        end
        p.status:SetValue(rem)
        p.time:SetText(FormatTime(rem))
        local pct = min(rem / a.duration, 1)
        p.spark:ClearAllPoints()
        p.spark:SetPoint("CENTER", p.status, "LEFT", p.status:GetWidth() * pct, 0)
        p.spark:SetShown(pct > 0 and pct < 1)
    end
end

---------------------------------------------------------------------------
-- Main window
---------------------------------------------------------------------------

function ns:UpdateVisibility()
    if not self.frame then return end
    local db = self.db
    local preview = self:IsPreview()

    -- Follow the enemy's nameplate (or go back to the normal spot).
    self:ApplyPosition()

    -- Show only in combat (sample bars always show).
    pcall(self.frame.SetShown, self.frame, preview or not db.onlyInCombat or InCombat())

    if self.container then
        self.container:SetShown((not preview) and self:IsEnemyTarget())
    end
    if self.hawkFrame then
        self.hawkFrame:SetShown(self.frame:IsShown() and not preview)
    end
    if preview then
        self:LayoutPreview()
        pcall(self.preview.Show, self.preview)
    else
        pcall(self.preview.Hide, self.preview)
    end
    self:UpdateMover()
end

-- Bars sit above the nameplate, so the list must grow upward.
function ns:GrowsUp()
    return (self.db.growUp or self.db.attachNameplate) and true or false
end

-- The nameplate of an enemy target, if the game lets addons use it.
-- Moving or unlocked bars stay at their normal spot so you can drag them.
function ns:FindTargetPlate()
    local db = self.db
    -- Unlocked or Edit Mode: stay at the normal spot so you can drag.
    -- Test bars do follow the nameplate.
    if not db.attachNameplate or self.editModeActive or not db.locked then return nil end
    if not UnitExists("target") or not self:IsEnemyTarget() then return nil end
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "target", false)
    if not ok or type(plate) ~= "table" or IsSecret(plate) then return nil end
    if plate.IsForbidden then
        local okF, forbidden = pcall(plate.IsForbidden, plate)
        if not okF or IsSecret(forbidden) or forbidden then return nil end
    end
    return plate
end

-- The nameplate finishes its layout a moment later; center again then.
local RECENTER_RETRY_DELAY = 0.2
local RECENTER_MAX_TRIES = 5
local ScheduleRetry

-- The nameplate may finish its layout, or spawn, a moment later: check
-- again shortly, a few times at most, until the plate is attached.
local function RecenterRetry(tries)
    -- Retry even if the plate was not found (and not attached) yet.
    ns:ApplyPosition()
    local db = ns.db
    if tries < RECENTER_MAX_TRIES and not ns.attachedPlate and db and db.attachNameplate
        and db.locked and not ns.editModeActive and ns:IsEnemyTarget() then
        ScheduleRetry(RECENTER_RETRY_DELAY, function() RecenterRetry(tries + 1) end)
    else
        ns.recenterPending = false
    end
end

function ns:RecenterSoon()
    if not (C_Timer and C_Timer.After) or self.recenterPending then return end
    self.recenterPending = true
    ScheduleRetry = C_Timer.After
    ScheduleRetry(RECENTER_RETRY_DELAY, function() RecenterRetry(1) end)
end

-- Anchors and scale can be refused by the game in combat. Every call below is
-- wrapped so a refusal never throws, and the anchors a frame had are put back
-- if the new ones could not be set, so it is never left without an anchor.

local function SavePoints(frame)
    local pts = {}
    local ok, n = pcall(frame.GetNumPoints, frame)
    if not ok or type(n) ~= "number" then return pts end
    for i = 1, n do
        local okP, point, rel, relPoint, x, y = pcall(frame.GetPoint, frame, i)
        if okP and point then
            pts[#pts + 1] = { point, rel, relPoint, x, y }
        end
    end
    return pts
end

local function RestorePoints(frame, pts)
    if #pts == 0 then return false end
    pcall(frame.ClearAllPoints, frame)
    local all = true
    for i = 1, #pts do
        local p = pts[i]
        if not pcall(frame.SetPoint, frame, p[1], p[2], p[3], p[4], p[5]) then all = false end
    end
    return all
end

-- The normal spot (used when there is no nameplate). Returns true if set.
local function SetNormalPoint(frame, pos)
    local old = SavePoints(frame)
    -- If the old anchors cannot be cleared, do not add a second anchor.
    if not pcall(frame.ClearAllPoints, frame) then return false end
    local ok
    if type(pos) == "table" and pos.left and pos.top then
        ok = pcall(frame.SetPoint, frame, "TOPLEFT", UIParent, "BOTTOMLEFT", pos.left, pos.top)
    else
        ok = pcall(frame.SetPoint, frame, "TOP", UIParent, "CENTER", 0, -120)
    end
    if ok then return true end
    RestorePoints(frame, old)
    return false
end

function ns:ApplyPosition()
    local f, db = self.frame, self.db
    if self.holdPosition and InCombat() then
        -- A drag was interrupted by combat and the spot could not be read.
        -- Leave the bars where they are; the spot is saved when combat ends.
        return
    end
    local plate = self:FindTargetPlate()
    local attached = false
    local oldPoints, oldScale = SavePoints(f), self.frameScale or 1
    if not pcall(f.ClearAllPoints, f) then
        -- The game refused to move the frame: keep it exactly where it is.
        return
    end
    if plate then
        local scale = db.nameplateScale / 100
        pcall(f.SetScale, f, scale)
        -- The shift was set at 70% size; keep it the same on screen.
        local x = db.nameplateCenter and (NAMEPLATE_CENTER_X * 70 / db.nameplateScale) or db.nameplateX
        if pcall(f.SetPoint, f, "BOTTOM", plate, "TOP", x, db.nameplateOffset) then
            self.attachedPlate = plate
            self.frameScale = scale
            attached = true
        else
            pcall(f.ClearAllPoints, f)
        end
    end
    if not attached then
        if SetNormalPoint(f, db.pos) then
            self.attachedPlate = nil
            self.frameScale = 1
            pcall(f.SetScale, f, 1)
        elseif RestorePoints(f, oldPoints) then
            -- Keep the spot (and scale) it had before.
            pcall(f.SetScale, f, oldScale)
        else
            self.attachedPlate = nil
            self.frameScale = 1
            pcall(f.SetScale, f, 1)
            pcall(f.SetPoint, f, "TOP", UIParent, "CENTER", 0, -120)
        end
    end
    -- Hawks that stay at the normal spot use this anchor.
    if self.hawkHome then
        local rowW = self:RowSize()
        pcall(self.hawkHome.SetWidth, self.hawkHome, rowW)
        SetNormalPoint(self.hawkHome, db.pos)
    end
    self:UpdateMaxBars()
    if self.hawkFrame then self:LayoutHawks() end
end

-- Read where the frame is now. Returns left, top or nil if the game does
-- not give usable numbers (for example secret values in combat).
local function ReadPosition(f)
    if not f then return nil end
    local okL, left = pcall(f.GetLeft, f)
    local okT, top = pcall(f.GetTop, f)
    if not okL or not okT or IsSecret(left) or IsSecret(top) then return nil end
    if type(left) ~= "number" or type(top) ~= "number" then return nil end
    return left, top
end

-- Remember where the frame is now, so a later ApplyPosition does not snap
-- it back to the last saved spot. Returns true if stored.
function ns:RememberPosition()
    local f = self.frame
    if not f or self.attachedPlate then return false end
    local left, top = ReadPosition(f)
    if left == nil then
        -- Could not read the spot: keep the bars where they are until combat ends.
        if InCombat() then self.holdPosition = true end
        return false
    end
    self.holdPosition = nil
    self.db.pos = { left = left, top = top }
    return true
end

function ns:SavePosition()
    local f = self.frame
    if not f then return end
    if self:CombatLocked() then
        -- Save when combat ends. Remember the spot now so the bars do not
        -- snap back to the old position meanwhile.
        self.pendingPositionSave = true
        self:RememberPosition()
        return
    end
    if self.attachedPlate then return end
    local left, top = ReadPosition(f)
    if left and top then
        self.db.pos = { left = left, top = top }
    end
    self:ApplyPosition()
end

function ns:CreateMainFrame()
    -- Thin anchor frame. The bars hang below it (or above when growing up).
    local f = CreateFrame("Frame", "SpellTrackerTargetFrame", UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    if f.SetDontSavePosition then f:SetDontSavePosition(true) end
    f:SetSize(220, 1)
    self.frame = f

    local pf = CreateFrame("Frame", nil, f)
    pf:Hide()
    local acc = 0
    pf:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc < 0.03 then return end
        acc = 0
        ns:UpdatePreviewBars()
    end)
    self.preview = pf

    -- Hawk bars live here (our own frames). Not a child of the main frame,
    -- so hawks can stay at the normal spot while debuffs ride a nameplate.
    local hf = CreateFrame("Frame", nil, UIParent)
    hf:SetFrameStrata("MEDIUM")
    hf:SetAllPoints(UIParent)
    local hawkAcc = 0
    hf:SetScript("OnUpdate", function(_, elapsed)
        hawkAcc = hawkAcc + elapsed
        if hawkAcc < 0.05 then return end
        hawkAcc = 0
        ns:TickHawks()
    end)
    self.hawkFrame = hf

    -- Normal spot anchor for hawks when they stay off the nameplate.
    local home = CreateFrame("Frame", nil, UIParent)
    home:SetSize(220, 1)
    self.hawkHome = home

    self:CreateMover()
    self:CreateContainers()
end

---------------------------------------------------------------------------
-- Blizzard's own debuff icons on enemy nameplates
-- Blizzard's nameplate setting has a "Debuffs" check for enemy NPCs and
-- for enemy players (bit 2). We turn it off while our bars do the job,
-- and remember what it was so turning our option off puts it back.
---------------------------------------------------------------------------

local BLIZZ_DEBUFF_CVARS = { "nameplateEnemyNpcAuraDisplay", "nameplateEnemyPlayerAuraDisplay" }
local BLIZZ_DEBUFF_BIT = 2

local function GetBit(name)
    local get = (C_CVar and C_CVar.GetCVarBitfield) or GetCVarBitfield
    if not get then return nil end
    local ok, value = pcall(get, name, BLIZZ_DEBUFF_BIT)
    if not ok or IsSecret(value) or value == nil then return nil end
    return value and true or false
end

local function SetBit(name, on)
    local set = (C_CVar and C_CVar.SetCVarBitfield) or SetCVarBitfield
    if not set then return false end
    return pcall(set, name, BLIZZ_DEBUFF_BIT, on and true or false)
end

function ns:ApplyBlizzardDebuffs()
    if not self.loggedIn then return end
    if InCombat() then
        self.pendingCVar = true
        return
    end
    self.pendingCVar = false
    local account = SpellTrackerTargetDB
    if type(account.savedBlizzDebuffs) ~= "table" then account.savedBlizzDebuffs = {} end
    local saved = account.savedBlizzDebuffs
    local hide = self.db.hideBlizzardDebuffs

    for _, name in ipairs(BLIZZ_DEBUFF_CVARS) do
        local current = GetBit(name)
        if current ~= nil then
            if hide then
                if saved[name] == nil then saved[name] = current end
                if current then SetBit(name, false) end
            elseif saved[name] ~= nil then
                if saved[name] ~= current then SetBit(name, saved[name]) end
                saved[name] = nil
            end
        end
    end
end

function ns:ApplySettings()
    if not self.frame then return end
    local rowW = self:RowSize()
    pcall(self.frame.SetWidth, self.frame, rowW)
    self:ApplyPosition()
    self:StyleHawkBars()
    self:LayoutHawks()
    self:ApplyContainerSettings()
    self:StyleRealBars()
    self:UpdateVisibility()
    self:ApplyBlizzardDebuffs()
end

function ns:SetLocked(locked)
    if self:CombatLocked() then
        self:CombatBlocked(locked and "Locking the bars" or "Unlocking the bars")
        return false
    end
    self.db.locked = locked and true or false
    self:UpdateVisibility()
    if self.RefreshOptions then self:RefreshOptions() end
end

function ns:ToggleTest()
    if self:CombatLocked() then
        self:CombatBlocked("Test bars")
        return false
    end
    self.testMode = not self.testMode
    self:UpdateVisibility()
    if self.RefreshOptions then self:RefreshOptions() end
end

function ns:ResetSettings()
    if self:CombatLocked() then
        self:CombatBlocked("Resetting the settings")
        return false
    end
    local db = self.db
    for k in pairs(db) do
        if not KEEP_ON_RESET[k] then db[k] = nil end
    end
    CopyDefaults(self.defaults, db)
    self:ApplySettings()
    if self.RefreshOptions then self:RefreshOptions() end
end

---------------------------------------------------------------------------
-- Saved settings: account-wide or per character
---------------------------------------------------------------------------

function ns:LoadDB()
    if type(SpellTrackerTargetDB) ~= "table" then SpellTrackerTargetDB = {} end
    if type(SpellTrackerTargetCharDB) ~= "table" then SpellTrackerTargetCharDB = {} end
    local account, char = SpellTrackerTargetDB, SpellTrackerTargetCharDB
    if type(char.settings) ~= "table" then char.settings = {} end

    for _, k in ipairs(OLD_KEYS) do
        account[k] = nil
        char.settings[k] = nil
    end

    -- New defaults for this version: hawks at the bottom, longest first.
    for _, t in ipairs({ account, char.settings }) do
        if next(t) ~= nil then
            if (t.layoutVersion or 0) < LAYOUT_VERSION then
                t.growUp = true
                t.sort = "longest"
            end
            t.layoutVersion = LAYOUT_VERSION
        end
    end

    -- 4.8.0 look: move colors to the brighter Forever defaults once, and only
    -- when they are still exactly the old defaults. Custom colors stay.
    for _, t in ipairs({ account, char.settings }) do
        if next(t) ~= nil and (t.styleVersion or 0) < STYLE_VERSION then
            if IsColor(t.color, OLD_COLOR) then
                t.color = { r = ns.defaults.color.r, g = ns.defaults.color.g, b = ns.defaults.color.b }
            end
            if IsColor(t.hawkColor, OLD_HAWK) then
                t.hawkColor = { r = ns.defaults.hawkColor.r, g = ns.defaults.hawkColor.g, b = ns.defaults.hawkColor.b }
            end
            t.styleVersion = STYLE_VERSION
        end
    end
    account.styleVersion = STYLE_VERSION

    -- Bar texture from the removed custom art: use the built-in default.
    for _, t in ipairs({ account, char.settings }) do
        if t.texture == REMOVED_TEXTURE then
            t.texture = ns.defaults.texture
        end
    end

    -- A fresh install starts on the new defaults.
    account.layoutVersion = LAYOUT_VERSION

    if char.usePerChar then
        self.db = CopyDefaults(self.defaults, char.settings)
    else
        self.db = CopyDefaults(self.defaults, account)
    end
end

function ns:IsPerCharacter()
    return SpellTrackerTargetCharDB and SpellTrackerTargetCharDB.usePerChar and true or false
end

function ns:SetPerCharacter(on)
    if self:CombatLocked() then
        self:CombatBlocked("Changing settings")
        if self.RefreshOptions then self:RefreshOptions() end
        return false
    end
    local char = SpellTrackerTargetCharDB
    on = on and true or false
    if on == (char.usePerChar and true or false) then return end
    local empty = true
    for k in pairs(char.settings) do
        if k ~= "layoutVersion" then empty = false break end
    end
    if on and empty then
        -- Start from the current account settings.
        for k, v in pairs(SpellTrackerTargetDB) do
            -- Keep layoutVersion so LoadDB does not treat this as an old profile.
            if not KEEP_ON_RESET[k] or k == "layoutVersion" then char.settings[k] = DeepCopy(v) end
        end
    end
    char.usePerChar = on
    self:LoadDB()
    self:ApplySettings()
    if self.RefreshOptions then self:RefreshOptions() end
end

-- Copy between this character's settings and the shared (account) ones.
-- Other characters can then use the shared settings, or copy them in.
local function CopyInto(dst, src)
    for k in pairs(dst) do
        if not KEEP_ON_RESET[k] then dst[k] = nil end
    end
    for k, v in pairs(src) do
        if not KEEP_ON_RESET[k] then dst[k] = DeepCopy(v) end
    end
end

function ns:CopyToAccount()
    if self:CombatLocked() then
        self:CombatBlocked("Changing settings")
        return false
    end
    if not self:IsPerCharacter() then
        Print("this character already uses the shared settings.")
        return
    end
    CopyInto(SpellTrackerTargetDB, SpellTrackerTargetCharDB.settings)
    CopyDefaults(self.defaults, SpellTrackerTargetDB)
    Print("settings copied to the shared settings. Other characters use them unless they have their own.")
end

function ns:CopyFromAccount()
    if self:CombatLocked() then
        self:CombatBlocked("Changing settings")
        return false
    end
    if not self:IsPerCharacter() then
        Print("this character already uses the shared settings.")
        return
    end
    CopyInto(SpellTrackerTargetCharDB.settings, SpellTrackerTargetDB)
    self:LoadDB()
    self:ApplySettings()
    if self.RefreshOptions then self:RefreshOptions() end
    Print("shared settings copied to this character.")
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")

local function RegisterUnit(self, event, unit)
    if self.RegisterUnitEvent then
        self:RegisterUnitEvent(event, unit)
    else
        self:RegisterEvent(event)
    end
end

events:SetScript("OnEvent", function(self, event, arg1, ...)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            ns:LoadDB()
            local _, class = UnitClass("player")
            ns.isHunter = (class == "HUNTER")
            -- Bars must be built before login finishes.
            ns:CreateMainFrame()
            ns:ApplySettings()
            if ns.RegisterSettingsPanel then ns:RegisterSettingsPanel() end
        elseif arg1 == "Blizzard_EditMode" then
            ns:SetupEditMode()
        end
    elseif event == "PLAYER_LOGIN" then
        ns.loggedIn = true
        ns:ApplyBlizzardDebuffs()
        ns:SetupEditMode()
        self:RegisterEvent("PLAYER_TARGET_CHANGED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        RegisterUnit(self, "UNIT_FACTION", "target")
        RegisterUnit(self, "UNIT_FLAGS", "target")
        self:RegisterEvent("NAME_PLATE_UNIT_ADDED")
        self:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        if ns.isHunter then
            RegisterUnit(self, "UNIT_SPELLCAST_SUCCEEDED", "player")
            self:RegisterEvent("PLAYER_TOTEM_UPDATE")
            self:RegisterEvent("PLAYER_DEAD")
            self:RegisterEvent("SPELLS_CHANGED")
            pcall(self.RegisterEvent, self, "ADDON_RESTRICTION_STATE_CHANGED")
            ns:UpdateHawkIcons()
            ns:ResyncHawks()
        end
        ns:RefreshTarget()
        if ns.containerError then
            Print("could not start: " .. ns.containerError)
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        ns:RefreshTarget()
        ns:RecenterSoon()
    elseif event == "UNIT_FACTION" or event == "UNIT_FLAGS" then
        if arg1 == "target" then ns:UpdateVisibility() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        ns.inCombat = true
        ns:OnCombatStart()
    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.inCombat = false
        if ns.pendingStyle then ns:StyleRealBars() end
        if ns.pendingCVar then ns:ApplyBlizzardDebuffs() end
        if ns.isHunter then ns:ResyncHawks() end
        ns:OnCombatEnd()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, spellID = ... -- arg1 is the unit, then castGUID, spellID
        if arg1 == "player" then ns:OnPlayerCast(spellID) end
    elseif event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
        ns:ApplyPosition()
        ns:RecenterSoon()
    elseif event == "PLAYER_TOTEM_UPDATE" then
        ns:OnTotemUpdate(arg1)
    elseif event == "PLAYER_DEAD" then
        ns:ClearHawks()
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
        ns:ResyncHawks()
    elseif event == "PLAYER_ENTERING_WORLD" then
        if ns.isHunter then ns:ResyncHawks() end
        ns:RefreshTarget()
    elseif event == "SPELLS_CHANGED" then
        ns:UpdateHawkIcons()
    end
end)

-- Combat started: stop a drag that is still running and hide the drag box.
-- The bars keep their lock state, so they are not moved onto a nameplate now.
function ns:OnCombatStart()
    if self.moving and self.frame then
        if not pcall(self.frame.StopMovingOrSizing, self.frame) then
            -- Could not stop it now. The drag box is hidden below, and a hidden
            -- box gets no OnDragStop, so stop it again when combat ends.
            self.stopMoveAfterCombat = true
        end
        self.moving = false
        self.pendingPositionSave = true
        self:RememberPosition()
    end
    self:UpdateVisibility()
    self:UpdateMover()
    if self.UpdateOptionsCombatState then self:UpdateOptionsCombatState() end
end

-- Combat ended: save a position that was moved before, bring the drag box
-- back if the bars are unlocked or Edit Mode is open, unlock the options.
function ns:OnCombatEnd()
    if self.stopMoveAfterCombat and self.frame then
        self.stopMoveAfterCombat = nil
        pcall(self.frame.StopMovingOrSizing, self.frame)
    end
    self.holdPosition = nil
    if self.pendingPositionSave then
        self.pendingPositionSave = false
        self:SavePosition()
    end
    if self.ApplyPendingColorRevert then self:ApplyPendingColorRevert() end
    self:UpdateVisibility()
    self:UpdateMover()
    if self.UpdateOptionsCombatState then self:UpdateOptionsCombatState() end
end

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------

SLASH_SPELLTRACKERTARGET1 = "/stt"
SlashCmdList["SPELLTRACKERTARGET"] = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "test" then
        ns:ToggleTest()
    elseif msg == "unlock" then
        ns:SetLocked(false)
    elseif msg == "lock" then
        ns:SetLocked(true)
    elseif msg == "debug" then
        ns:DebugLog()
    elseif msg == "reset" then
        if ns:ResetSettings() ~= false then
            Print("settings reset.")
        end
    else
        ns:ToggleOptions()
    end
end

---------------------------------------------------------------------------
-- /stt debug: collect every line, save it, show it in a copy window.
-- Addons can only write files through SavedVariables, so the log lands in
-- WTF\Account\<account>\SavedVariables\SpellTrackerTarget.lua after a
-- /reload or logout (look for "debugLog").
---------------------------------------------------------------------------

local LOG_MAX = 300

function ns:ShowLogWindow(text)
    local w = self.logWindow
    if not w then
        w = CreateFrame("Frame", "SpellTrackerTargetLog", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        w:SetSize(620, 420)
        w:SetPoint("CENTER")
        w:SetFrameStrata("DIALOG")
        w:SetToplevel(true)
        w:SetClampedToScreen(true)
        w:EnableMouse(true)
        w:SetMovable(true)
        w:RegisterForDrag("LeftButton")
        w:SetScript("OnDragStart", w.StartMoving)
        w:SetScript("OnDragStop", w.StopMovingOrSizing)
        if w.SetBackdrop then
            w:SetBackdrop({
                bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                tile = true, tileSize = 32, edgeSize = 32,
                insets = { left = 11, right = 12, top = 12, bottom = 11 },
            })
        end
        w.title = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        w.title:SetPoint("TOP", 0, -16)
        w.title:SetText("Spell Tracker Target debug log - Ctrl+A, then Ctrl+C to copy")
        w.close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
        w.close:SetPoint("TOPRIGHT", -6, -6)

        local ok, scroll = pcall(CreateFrame, "ScrollFrame", "SpellTrackerTargetLogScroll", w, "UIPanelScrollFrameTemplate")
        if not ok or not scroll then scroll = CreateFrame("ScrollFrame", "SpellTrackerTargetLogScroll", w) end
        scroll:SetPoint("TOPLEFT", 18, -40)
        scroll:SetPoint("BOTTOMRIGHT", -36, 18)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject(ChatFontNormal)
        edit:SetWidth(560)
        edit:SetScript("OnEscapePressed", function() w:Hide() end)
        -- Keep the text as the log: typing does not change it.
        edit:SetScript("OnTextChanged", function(self, user)
            if user then self:SetText(w.logText or "") self:HighlightText() end
        end)
        scroll:SetScrollChild(edit)
        w.edit = edit
        tinsert(UISpecialFrames, "SpellTrackerTargetLog")
    end
    w.logText = text
    w.edit:SetText(text)
    w:Show()
    w.edit:SetFocus()
    w.edit:HighlightText()
end

function ns:DebugLog()
    self.capture = {}
    local ok, err = pcall(self.Debug, self)
    local lines = self.capture
    self.capture = nil
    if not ok then lines[#lines + 1] = "debug crashed: " .. tostring(err) end
    while #lines > LOG_MAX do table.remove(lines) end

    local stamp = date and date("%Y-%m-%d %H:%M:%S") or "?"
    table.insert(lines, 1, "Spell Tracker Target debug, " .. stamp)
    SpellTrackerTargetDB.debugLog = lines

    local text = table.concat(lines, "\n")
    local shown = pcall(self.ShowLogWindow, self, text)
    Print("debug log: " .. #lines .. " lines" .. (shown and ", copy window open." or ".")
        .. " Also saved to WTF\\Account\\<account>\\SavedVariables\\SpellTrackerTarget.lua"
        .. " after /reload (look for debugLog).")
end

function ns:Debug()
    local version = "?"
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        version = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "?"
    end
    Print("version " .. version)
    Print("debuff bars: " .. (self.container and "OK" or ("MISSING - " .. tostring(self.containerError))))
    Print("hunter: " .. tostring(self.isHunter) .. ", hawk timers: " .. tostring(self.db.trackHawk)
        .. ", totem timers: " .. tostring(GetTotemDuration ~= nil) .. ", hawks out: " .. tostring(self.hawkCount or 0))
    if self.isHunter then
        local now = GetTime()
        for i = 1, (MAX_TOTEMS or 4) do
            local state, expiration, name = self:DebugSlot(i)
            local mine = self.hawkSlots[i] and format("%.1fs left", self.hawkSlots[i] - now) or "-"
            Print("totem slot " .. i .. ": " .. state .. (name and (" (" .. name .. ")") or "")
                .. ", tracked: " .. mine)
        end
    end
    Print("bars built: " .. #self.realParts .. (self.initError and (" - error: " .. tostring(self.initError)) or ""))
    Print("enemy target: " .. tostring(self:IsEnemyTarget()) .. ", in combat: " .. tostring(InCombat()))
    Print("above nameplate: " .. tostring(self.db.attachNameplate) .. ", on a nameplate now: " .. tostring(self.attachedPlate ~= nil))
    Print("per-character: " .. tostring(self:IsPerCharacter()) .. ", test: " .. tostring(self.testMode and true or false)
        .. ", edit mode: " .. tostring(self.editModeActive) .. ", locked: " .. tostring(self.db.locked))
end
