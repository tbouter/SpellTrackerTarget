-- Spell Tracker Target - Options (/stt window and Esc > Options > AddOns)

local ADDON_NAME, ns = ...

local floor = math.floor
local BACKDROP_TEMPLATE = BackdropTemplateMixin and "BackdropTemplate" or nil

local optionsFrame
local widgets = {}

local SERIF = "Fonts\\FRIZQT__.TTF"
local WHITE = "Interface\\Buttons\\WHITE8X8"

-- WoW Forever look: flat dark charcoal panel, thin silver-gray border.
local WINDOW_BACKDROP = {
    bgFile = WHITE,
    edgeFile = WHITE,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}
local THIN_BACKDROP = {
    bgFile = WHITE,
    edgeFile = WHITE,
    edgeSize = 1,
}
local WINDOW_ALPHA = 0.92

local function SetFontSafe(fs, size, flags)
    if not fs or not fs.SetFont then return end
    fs:SetFont(SERIF, size, flags or "")
    if not fs:GetFont() and STANDARD_TEXT_FONT then
        fs:SetFont(STANDARD_TEXT_FONT, size, flags or "")
    end
end

local function PlayClick()
    if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end
end

local function CombatLocked()
    return ns.CombatLocked ~= nil and ns:CombatLocked()
end

-- Panels that carry a "disabled in combat" banner: { host, scroll, bottom }.
local combatHosts = {}
local BANNER_H = 22

-- Grey out (or restore) one control.
local function SetControlEnabled(obj, enabled)
    if not obj then return end
    if enabled then
        if obj.Enable then pcall(obj.Enable, obj) end
        if obj.EnableMouse then pcall(obj.EnableMouse, obj, true) end
    else
        if obj.Disable then pcall(obj.Disable, obj) end
        if obj.EnableMouse then pcall(obj.EnableMouse, obj, false) end
    end
    if obj.SetAlpha then obj:SetAlpha(enabled and 1 or 0.45) end
end

local function MakeCombatBanner(host)
    local b = CreateFrame("Frame", nil, host, BACKDROP_TEMPLATE)
    b:SetHeight(BANNER_H)
    b:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 8, 6)
    b:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -8, 6)
    b:SetFrameLevel(host:GetFrameLevel() + 20)
    if b.SetBackdrop then
        b:SetBackdrop(THIN_BACKDROP)
        b:SetBackdropColor(0.06, 0.05, 0.03, 0.96)
        b:SetBackdropBorderColor(0.85, 0.66, 0.18, 1)
    end
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    SetFontSafe(b.text, 12, "")
    b.text:SetTextColor(1, 0.82, 0)
    b.text:SetText("Disabled in combat - settings unlock when combat ends.")
    b:Hide()
    return b
end

-- Lock or unlock every setting control and show the banner while in combat.
function ns:UpdateOptionsCombatState()
    local locked = CombatLocked()
    for i = 1, #widgets do
        local w = widgets[i]
        if w.SetCombatLocked then w:SetCombatLocked(locked) end
    end
    for i = 1, #combatHosts do
        local h = combatHosts[i]
        if h.banner then h.banner:SetShown(locked) end
        if h.scroll then
            -- Make room for the banner so it never covers the buttons.
            h.scroll:SetPoint("BOTTOMRIGHT", h.host, "BOTTOMRIGHT",
                h.right, h.bottom + (locked and (BANNER_H + 4) or 0))
        end
    end
end

function ns:RefreshOptions()
    for i = 1, #widgets do
        local w = widgets[i]
        if w.Refresh then w:Refresh() end
    end
    ns:UpdateOptionsCombatState()
end

---------------------------------------------------------------------------
-- Widgets
---------------------------------------------------------------------------

-- Section title with a gold line that runs to the end of its column.
local function Header(parent, text, x, y, width)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetText(text)
    SetFontSafe(fs, 14, "")
    fs:SetTextColor(1, 0.82, 0)

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.55, 0.42, 0.08, 0.7)
    line:SetHeight(1)
    line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", parent, "TOPLEFT", x + width, y - 7)
    return fs
end

local WIDGET_W = 150

local function Slider(parent, label, x, y, minV, maxV, step, key)
    local s = CreateFrame("Slider", nil, parent, BACKDROP_TEMPLATE)
    s:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    s:SetSize(WIDGET_W, 8)
    s:SetOrientation("HORIZONTAL")
    s:SetHitRectInsets(0, 0, -8, -8)
    if s.SetBackdrop then
        s:SetBackdrop(THIN_BACKDROP)
        s:SetBackdropColor(0.10, 0.10, 0.12, 1)
        s:SetBackdropBorderColor(0.25, 0.26, 0.29, 1)
    end
    -- Silver pill thumb, drawn from the plain white texture.
    s:SetThumbTexture(WHITE)
    local thumb = s.GetThumbTexture and s:GetThumbTexture()
    if thumb then
        thumb:SetSize(10, 18)
        if thumb.SetVertexColor then thumb:SetVertexColor(0.78, 0.79, 0.82, 1) end
    end
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouseWheel(true)

    s.label = s:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    s.label:SetPoint("BOTTOMLEFT", s, "TOPLEFT", 0, 3)
    s.label:SetText(label)

    s.value = s:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    s.value:SetPoint("BOTTOMRIGHT", s, "TOPRIGHT", 0, 5)
    s.value:SetTextColor(1, 1, 1)

    s.low = s:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    s.low:SetPoint("TOPLEFT", s, "BOTTOMLEFT", 2, 2)
    s.low:SetText(minV)

    s.high = s:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    s.high:SetPoint("TOPRIGHT", s, "BOTTOMRIGHT", -2, 2)
    s.high:SetText(maxV)

    s:SetScript("OnValueChanged", function(self, v)
        v = floor(v / step + 0.5) * step
        if not self.updating and CombatLocked() then
            -- No changes in combat: put the slider back.
            self:Refresh()
            return
        end
        self.value:SetText(v)
        if not self.updating and ns.db[key] ~= v then
            ns.db[key] = v
            ns:ApplySettings()
        end
    end)
    s:SetScript("OnMouseWheel", function(self, delta)
        if CombatLocked() then return end
        self:SetValue(self:GetValue() + delta * step)
    end)

    function s:SetCombatLocked(locked)
        SetControlEnabled(self, not locked)
        if self.EnableMouseWheel then self:EnableMouseWheel(not locked) end
        if self.label.SetTextColor then
            if locked then self.label:SetTextColor(0.5, 0.5, 0.5) else self.label:SetTextColor(1, 0.82, 0) end
        end
    end

    function s:Refresh()
        self.updating = true
        self:SetValue(ns.db[key])
        self.updating = false
        self.value:SetText(ns.db[key])
    end

    widgets[#widgets + 1] = s
    return s
end

-- getter: optional function that returns the checked state.
local function Check(parent, label, x, y, key, onChange, getter)
    -- Dark square checkbox with a gold check mark.
    local cb = CreateFrame("CheckButton", nil, parent, BACKDROP_TEMPLATE)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 2, y - 3)
    cb:SetSize(18, 18)
    if cb.SetBackdrop then
        cb:SetBackdrop(THIN_BACKDROP)
        cb:SetBackdropColor(0.05, 0.05, 0.06, 0.95)
        cb:SetBackdropBorderColor(0.55, 0.57, 0.60, 1)
    end
    cb:SetHighlightTexture(WHITE, "ADD")
    local hl = cb.GetHighlightTexture and cb:GetHighlightTexture()
    if hl and hl.SetVertexColor then hl:SetVertexColor(1, 1, 1, 0.12) end
    local mark = cb:CreateTexture(nil, "OVERLAY")
    mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    mark:SetVertexColor(1, 0.82, 0)
    mark:SetPoint("CENTER", cb, "CENTER", 1, 0)
    mark:SetSize(24, 24)
    cb.mark = mark
    -- Let the game show/hide the gold check itself whenever the checked
    -- state changes, also when a click toggles it inside the game.
    if cb.SetCheckedTexture then pcall(cb.SetCheckedTexture, cb, mark) end
    local function UpdateMark(self)
        self.mark:SetShown(self:GetChecked() and true or false)
    end
    local setChecked = cb.SetChecked
    cb.SetChecked = function(self, v)
        setChecked(self, v)
        UpdateMark(self)
    end

    cb.label = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 6, 0)
    cb.label:SetText(label)
    cb:SetHitRectInsets(0, -(cb.label:GetStringWidth() + 4), 0, 0)

    cb:SetScript("OnClick", function(self)
        if CombatLocked() then
            -- No changes in combat: undo the click.
            self:Refresh()
            return
        end
        local v = self:GetChecked() and true or false
        UpdateMark(self)
        PlayClick()
        if onChange then
            onChange(v)
        else
            ns.db[key] = v
            ns:ApplySettings()
        end
    end)

    function cb:Refresh()
        local v
        if getter then v = getter() else v = ns.db[key] end
        self:SetChecked(v and true or false)
    end

    function cb:SetCombatLocked(locked)
        SetControlEnabled(self, not locked)
        if cb.label.SetTextColor then
            if locked then cb.label:SetTextColor(0.5, 0.5, 0.5) else cb.label:SetTextColor(1, 1, 1) end
        end
    end

    widgets[#widgets + 1] = cb
    return cb
end

local function PageButton(parent, dir)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(26, 26)
    b:SetSize(20, 22)
    local fs = b:CreateFontString(nil, "OVERLAY")
    SetFontSafe(fs, 16, "OUTLINE")
    fs:SetPoint("CENTER", b, "CENTER", 0, 0)
    fs:SetText(dir == "Prev" and "<" or ">")
    fs:SetTextColor(0.85, 0.86, 0.88)
    b.text = fs
    b:SetHighlightTexture(WHITE, "ADD")
    local hl = b.GetHighlightTexture and b:GetHighlightTexture()
    if hl and hl.SetVertexColor then hl:SetVertexColor(1, 0.82, 0, 0.15) end
    b:SetScript("OnMouseDown", function(self) self.text:SetTextColor(1, 0.82, 0) end)
    b:SetScript("OnMouseUp", function(self) self.text:SetTextColor(0.85, 0.86, 0.88) end)
    return b
end

-- Arrow picker: < value >. list entries have .name and the value in valueField.
local function Picker(parent, label, x, y, list, key, valueField, showFont)
    local holder = CreateFrame("Frame", nil, parent, BACKDROP_TEMPLATE)
    holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    holder:SetSize(WIDGET_W, 22)
    if holder.SetBackdrop then
        holder:SetBackdrop(THIN_BACKDROP)
        holder:SetBackdropColor(0.06, 0.06, 0.07, 0.95)
        holder:SetBackdropBorderColor(0.30, 0.31, 0.34, 1)
    end

    holder.label = holder:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    holder.label:SetPoint("BOTTOMLEFT", holder, "TOPLEFT", 0, 1)
    holder.label:SetText(label)

    holder.prev = PageButton(holder, "Prev")
    holder.prev:SetPoint("LEFT", holder, "LEFT", 0, 0)
    holder.next = PageButton(holder, "Next")
    holder.next:SetPoint("RIGHT", holder, "RIGHT", 0, 0)

    holder.text = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    holder.text:SetPoint("LEFT", holder.prev, "RIGHT", 2, 0)
    holder.text:SetPoint("RIGHT", holder.next, "LEFT", -2, 0)
    holder.text:SetTextColor(1, 0.82, 0)

    local function Index()
        for i, e in ipairs(list) do
            if e[valueField] == ns.db[key] then return i end
        end
        return 1
    end

    local function Step(delta)
        if CombatLocked() then return end
        local i = Index() + delta
        if i < 1 then i = #list elseif i > #list then i = 1 end
        ns.db[key] = list[i][valueField]
        PlayClick()
        ns:ApplySettings()
        holder:Refresh()
    end
    holder.prev:SetScript("OnClick", function() Step(-1) end)
    holder.next:SetScript("OnClick", function() Step(1) end)

    function holder:Refresh()
        local e = list[Index()]
        self.text:SetFontObject(GameFontHighlight)
        self.text:SetTextColor(1, 0.82, 0)
        if showFont then
            self.text:SetFont(e[valueField], 13, "")
            if not self.text:GetFont() then
                self.text:SetFontObject(GameFontHighlight)
            end
        end
        self.text:SetText(e.name)
    end

    function holder:SetCombatLocked(locked)
        SetControlEnabled(self.prev, not locked)
        SetControlEnabled(self.next, not locked)
        if self.SetAlpha then self:SetAlpha(locked and 0.6 or 1) end
    end

    widgets[#widgets + 1] = holder
    return holder
end

local function OpenColorPicker(r, g, b, callback)
    local function OnChange()
        local nr, ng, nb = ColorPickerFrame:GetColorRGB()
        callback(nr, ng, nb)
    end
    local function OnCancel()
        callback(r, g, b, true)
    end

    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({
            r = r, g = g, b = b,
            hasOpacity = false,
            swatchFunc = OnChange,
            cancelFunc = OnCancel,
        })
    else
        ColorPickerFrame:Hide()
        ColorPickerFrame.hasOpacity = false
        ColorPickerFrame.opacityFunc = nil
        ColorPickerFrame.previousValues = { r = r, g = g, b = b }
        ColorPickerFrame.func = OnChange
        ColorPickerFrame.cancelFunc = OnCancel
        ColorPickerFrame:SetColorRGB(r, g, b)
        ShowUIPanel(ColorPickerFrame)
    end
end

local function ColorSwatch(parent, label, x, y, key)
    local b = CreateFrame("Button", nil, parent)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetSize(22, 22)

    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetAllPoints(b)
    b.border:SetColorTexture(1, 1, 1, 1)

    b.swatch = b:CreateTexture(nil, "ARTWORK")
    b.swatch:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    b.swatch:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)

    b.label = b:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    b.label:SetPoint("LEFT", b, "RIGHT", 6, 0)
    b.label:SetText(label)

    b:SetScript("OnClick", function(self)
        if CombatLocked() then return end
        local c = ns.db[key]
        OpenColorPicker(c.r, c.g, c.b, function(nr, ng, nb, cancelled)
            -- Combat may have started while the color picker was open.
            if CombatLocked() then
                if cancelled then
                    -- Cancel puts back the color from before the picker opened.
                    -- Do that when combat ends instead of changing it now.
                    ns.pendingColorRevert = { key = key, r = nr, g = ng, b = nb }
                end
                return
            end
            local cc = ns.db[key]
            cc.r, cc.g, cc.b = nr, ng, nb
            ns:ApplySettings()
            ns:RefreshOptions()
        end)
    end)

    function b:Refresh()
        local c = ns.db[key]
        self.swatch:SetColorTexture(c.r, c.g, c.b, 1)
    end

    function b:SetCombatLocked(locked)
        SetControlEnabled(self, not locked)
    end

    widgets[#widgets + 1] = b
    return b
end

local function PanelButton(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 92, 22)
    b:SetText(text)
    -- Crimson button with a thin gold border.
    local edge = CreateFrame("Frame", nil, b, BACKDROP_TEMPLATE)
    edge:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
    edge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
    edge:SetFrameLevel(b:GetFrameLevel() + 2)
    if edge.SetBackdrop then
        edge:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
        edge:SetBackdropBorderColor(0.83, 0.66, 0.26, 0.9)
    end
    if edge.EnableMouse then edge:EnableMouse(false) end
    b.goldEdge = edge
    local fs = b.GetFontString and b:GetFontString()
    if fs and fs.SetTextColor then fs:SetTextColor(1, 0.82, 0) end
    return b
end

---------------------------------------------------------------------------
-- Content (shared by the /stt window and the AddOns tab)
-- Two columns. "wide": side by side (the /stt window). Otherwise the right
-- column goes under the left one (the narrower AddOns tab).
---------------------------------------------------------------------------

local SUB = 196          -- distance between the two sub-columns of a column
local COL_W = 392        -- one column, for header lines
local RIGHT_X = 404      -- where the right column starts when side by side
local LEFT_H = 376       -- height of the left column when stacked

-- A scroll frame with Blizzard's classic scroll bar. The bar only shows
-- when the content does not fit. Returns the scroll frame and content.
local function MakeScroll(parent, name, left, top, right, bottom)
    local ok, scroll = pcall(CreateFrame, "ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
    if not ok or not scroll then
        scroll = CreateFrame("ScrollFrame", name, parent)
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local maxScroll = math.max(0, self:GetScrollChild():GetHeight() - self:GetHeight())
            local value = self:GetVerticalScroll() - delta * 40
            if value < 0 then value = 0 elseif value > maxScroll then value = maxScroll end
            self:SetVerticalScroll(value)
        end)
    end
    scroll.scrollBarHideable = true
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", left, top)
    scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", right, bottom)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    return scroll, content
end

-- Builds every setting into f. Returns the width and height used.
local function BuildContent(f, top, closeTarget, wide)
    local rx, ry = 0, -LEFT_H
    if wide then rx, ry = RIGHT_X, 0 end
    local L1, L2 = 22, 22 + SUB
    local R1, R2 = rx + 22, rx + 22 + SUB
    local function LY(v) return top + v end
    local function RY(v) return top + ry + v end

    -- Left column: Bars, Text, Color
    Header(f, "Bars", L1 - 4, LY(0), COL_W)
    Slider(f, "Bar length", L1, LY(-38), 100, 400, 5, "barWidth")
    Slider(f, "Bar height", L2, LY(-38), 10, 40, 1, "barHeight")
    Slider(f, "Bar spacing", L1, LY(-86), 0, 10, 1, "barSpacing")
    Slider(f, "Max bars", L2, LY(-86), 1, 20, 1, "maxBars")
    Picker(f, "Bar texture", L1, LY(-130), ns.TEXTURES, "texture", "path")
    Picker(f, "Sort", L2, LY(-130), ns.SORTS, "sort", "key")
    Check(f, "Icon mode", L1 - 4, LY(-170), "iconMode")
    Slider(f, "Icon size", L2, LY(-178), 16, 48, 1, "iconSize")

    Header(f, "Text", L1 - 4, LY(-214), COL_W)
    Picker(f, "Font", L1, LY(-248), ns.FONTS, "font", "path", true)
    Slider(f, "Font size", L2, LY(-252), 8, 24, 1, "fontSize")
    Check(f, "Outline text", L1 - 4, LY(-280), "outline")

    Header(f, "Color", L1 - 4, LY(-316), COL_W)
    ColorSwatch(f, "Debuff color", L1, LY(-340), "color")
    ColorSwatch(f, "Hawk color", L2, LY(-340), "hawkColor")

    -- Right column: Display, Nameplate, Profile
    Header(f, "Display", R1 - 4, RY(0), COL_W)
    Check(f, "Only my spells", R1 - 4, RY(-22), "onlyMine")
    Check(f, "Show spell icons", R1 - 4, RY(-50), "showIcons")
    Check(f, "Grow upward", R1 - 4, RY(-78), "growUp")
    Check(f, "Hide tooltip in combat", R1 - 4, RY(-106), "hideTooltipInCombat")
    Check(f, "Summon Hawk timers", R2 - 4, RY(-22), "trackHawk")
    Check(f, "Show bar background", R2 - 4, RY(-50), "showBackground")
    Check(f, "Show only in combat", R2 - 4, RY(-78), "onlyInCombat")
    Check(f, "Per-character settings", R2 - 4, RY(-106), nil,
        function(v) ns:SetPerCharacter(v) end,
        function() return ns:IsPerCharacter() end)

    Header(f, "Nameplate", R1 - 4, RY(-142), COL_W)
    Check(f, "Show above nameplate", R1 - 4, RY(-164), "attachNameplate")
    Check(f, "Center on enemy", R2 - 4, RY(-164), "nameplateCenter")
    Check(f, "Hawks on nameplate", R1 - 4, RY(-192), "hawksOnPlate")
    Check(f, "Hide Blizzard debuffs", R2 - 4, RY(-192), "hideBlizzardDebuffs")
    Slider(f, "Size (%)", R1, RY(-242), 40, 150, 5, "nameplateScale")
    Slider(f, "Height above", R2, RY(-242), 0, 60, 1, "nameplateOffset")
    Slider(f, "Left / right", R1, RY(-290), -200, 200, 5, "nameplateX")
    Slider(f, "Max bars here", R2, RY(-290), 1, 20, 1, "nameplateMaxBars")

    Header(f, "Profile", R1 - 4, RY(-328), COL_W)
    local toAccount = PanelButton(f, "Copy to shared", WIDGET_W)
    toAccount:SetPoint("TOPLEFT", f, "TOPLEFT", R1, RY(-350))
    toAccount:SetScript("OnClick", function() ns:CopyToAccount() end)
    function toAccount:Refresh() end
    function toAccount:SetCombatLocked(locked) SetControlEnabled(self, not locked) end
    widgets[#widgets + 1] = toAccount
    local fromAccount = PanelButton(f, "Copy from shared", WIDGET_W)
    fromAccount:SetPoint("TOPLEFT", f, "TOPLEFT", R2, RY(-350))
    fromAccount:SetScript("OnClick", function() ns:CopyFromAccount() end)
    function fromAccount:Refresh() end
    function fromAccount:SetCombatLocked(locked) SetControlEnabled(self, not locked) end
    widgets[#widgets + 1] = fromAccount

    -- Hint and buttons under both columns.
    local width = wide and (RIGHT_X + COL_W + 10) or (COL_W + 30)
    local bottom = RY(-388)
    local hintText = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hintText:SetPoint("TOPLEFT", f, "TOPLEFT", L1, bottom)
    hintText:SetWidth(width - 2 * L1)
    hintText:SetJustifyH("LEFT")
    local hint = {}
    function hint:Refresh()
        local move
        if ns:HasEditMode() then
            move = "Move the bars: open Edit Mode (Esc > Edit Mode) and drag them, or press Unlock."
                .. " In Edit Mode, click the bars to open this window."
        else
            move = "Move the bars: press Unlock and drag them. Right-click to lock."
        end
        hintText:SetText(move .. " Nameplates on (V) needed; no nameplate: normal spot."
            .. " \"Left / right\" works when \"Center on enemy\" is off. Profile buttons need"
            .. " Per-character settings. Look changes wait until you leave combat.")
    end
    widgets[#widgets + 1] = hint

    local buttonsY = bottom - (wide and 46 or 72)
    local lockBtn = PanelButton(f, "Unlock")
    lockBtn:SetPoint("TOPLEFT", f, "TOPLEFT", L1 - 4, buttonsY)
    lockBtn:SetScript("OnClick", function()
        ns:SetLocked(not ns.db.locked)
    end)
    function lockBtn:Refresh()
        self:SetText(ns.db.locked and "Unlock" or "Lock")
    end
    function lockBtn:SetCombatLocked(locked) SetControlEnabled(self, not locked) end
    widgets[#widgets + 1] = lockBtn

    local testBtn = PanelButton(f, "Test bars")
    testBtn:SetPoint("LEFT", lockBtn, "RIGHT", 8, 0)
    testBtn:SetScript("OnClick", function()
        ns:ToggleTest()
    end)
    function testBtn:Refresh()
        self:SetText(ns.testMode and "Stop test" or "Test bars")
    end
    function testBtn:SetCombatLocked(locked) SetControlEnabled(self, not locked) end
    widgets[#widgets + 1] = testBtn

    local resetBtn = PanelButton(f, "Reset")
    resetBtn:SetPoint("LEFT", testBtn, "RIGHT", 8, 0)
    resetBtn:SetScript("OnClick", function()
        if CombatLocked() then
            ns:CombatBlocked("Resetting the settings")
            return
        end
        StaticPopup_Show("SPELLTRACKERTARGET_RESET")
    end)
    function resetBtn:Refresh() end
    function resetBtn:SetCombatLocked(locked) SetControlEnabled(self, not locked) end
    widgets[#widgets + 1] = resetBtn

    if closeTarget then
        local closeBtn = PanelButton(f, "Close")
        closeBtn:SetPoint("LEFT", resetBtn, "RIGHT", 8, 0)
        closeBtn:SetScript("OnClick", function() closeTarget:Hide() end)
    end

    return width, -(buttonsY - 22) + 12
end

---------------------------------------------------------------------------
-- /stt window: two columns. Never taller than the screen; if it has to be
-- shorter than its content, the scroll bar shows up.
---------------------------------------------------------------------------

local WINDOW_TOP, WINDOW_BOTTOM, SCROLL_RIGHT = 30, 14, 30

local function FitToScreen(f)
    local screen = UIParent:GetHeight()
    if type(screen) ~= "number" or screen <= 0 then screen = 768 end
    local want = f.contentHeight + WINDOW_TOP + WINDOW_BOTTOM
    f:SetHeight(math.max(200, math.min(want, screen - 40)))
end

local function Build()
    local f = CreateFrame("Frame", "SpellTrackerTargetOptions", UIParent, BACKDROP_TEMPLATE)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    if f.SetBackdrop then
        f:SetBackdrop(WINDOW_BACKDROP)
        f:SetBackdropColor(0.039, 0.043, 0.055, WINDOW_ALPHA)
        f:SetBackdropBorderColor(0.54, 0.56, 0.60, 1)
    end
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()

    -- Centered title tab overlapping the top edge, gold serif with a thin gold border.
    local tab = CreateFrame("Frame", nil, f, BACKDROP_TEMPLATE)
    tab:SetSize(230, 30)
    tab:SetPoint("CENTER", f, "TOP", 0, 0)
    tab:SetFrameLevel(f:GetFrameLevel() + 10)
    if tab.SetBackdrop then
        tab:SetBackdrop(WINDOW_BACKDROP)
        tab:SetBackdropColor(0.05, 0.05, 0.06, 1)
        tab:SetBackdropBorderColor(0.72, 0.57, 0.22, 1)
    end
    f.header = tab

    f.title = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("CENTER", tab, "CENTER", 0, 0)
    SetFontSafe(f.title, 15, "")
    f.title:SetTextColor(1, 0.82, 0)
    f.title:SetText("Spell Tracker Target")

    -- Crimson close button with a thin gold rim and a gold "X".
    local close = CreateFrame("Button", nil, f, BACKDROP_TEMPLATE)
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    close:SetFrameLevel(f:GetFrameLevel() + 10)
    if close.SetBackdrop then
        close:SetBackdrop(THIN_BACKDROP)
        close:SetBackdropColor(0.50, 0.06, 0.08, 1)
        close:SetBackdropBorderColor(0.72, 0.57, 0.22, 1)
    else
        local bg = close:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(close)
        bg:SetColorTexture(0.50, 0.06, 0.08, 1)
    end
    local cx = close:CreateFontString(nil, "OVERLAY")
    SetFontSafe(cx, 13, "OUTLINE")
    cx:SetPoint("CENTER", close, "CENTER", 0, 0)
    cx:SetText("X")
    cx:SetTextColor(1, 0.82, 0)
    close:SetHighlightTexture(WHITE, "ADD")
    local ch = close.GetHighlightTexture and close:GetHighlightTexture()
    if ch and ch.SetVertexColor then ch:SetVertexColor(1, 1, 1, 0.15) end
    close:SetScript("OnClick", function() f:Hide() end)
    f.close = close

    local scroll, content = MakeScroll(f, "SpellTrackerTargetOptionsScroll",
        12, -WINDOW_TOP, -SCROLL_RIGHT, WINDOW_BOTTOM)
    combatHosts[#combatHosts + 1] = {
        host = f, scroll = scroll, right = -SCROLL_RIGHT, bottom = WINDOW_BOTTOM,
        banner = MakeCombatBanner(f),
    }
    local w, h = BuildContent(content, -10, f, true)
    content:SetSize(w, h)
    f.contentHeight = h
    f:SetWidth(12 + w + SCROLL_RIGHT)
    FitToScreen(f)

    f:SetScript("OnShow", function(self)
        FitToScreen(self)
        ns:RefreshOptions()
    end)

    tinsert(UISpecialFrames, "SpellTrackerTargetOptions")
    optionsFrame = f
end

---------------------------------------------------------------------------
-- Esc > Options > AddOns tab: one column (the panel is narrower).
---------------------------------------------------------------------------

function ns:RegisterSettingsPanel()
    if self.settingsCategory then return end
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end

    local panel = CreateFrame("Frame")
    panel:Hide()
    panel.name = "Spell Tracker Target"

    local scroll, content = MakeScroll(panel, "SpellTrackerTargetPanelScroll", 0, -4, -28, 4)
    combatHosts[#combatHosts + 1] = {
        host = panel, scroll = scroll, right = -28, bottom = 4,
        banner = MakeCombatBanner(panel),
    }

    local title = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", content, "TOPLEFT", 18, -16)
    title:SetText("Spell Tracker Target")

    local sub = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText("Your debuffs on enemy targets, as draining bars. Also: /stt")

    local w, h = BuildContent(content, -62, nil, false)
    content:SetSize(w, h)
    panel:SetScript("OnShow", function() ns:RefreshOptions() end)
    ns:UpdateOptionsCombatState()

    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, "Spell Tracker Target")
    if ok and category then
        pcall(Settings.RegisterAddOnCategory, category)
        self.settingsCategory = category
    end
end

-- A color picker Cancel that happened during combat is applied now.
function ns:ApplyPendingColorRevert()
    local p = self.pendingColorRevert
    if not p then return end
    self.pendingColorRevert = nil
    if self:CombatLocked() or not self.db then return end
    local cc = self.db[p.key]
    if type(cc) ~= "table" then return end
    cc.r, cc.g, cc.b = p.r, p.g, p.b
    self:ApplySettings()
    if self.RefreshOptions then self:RefreshOptions() end
end

StaticPopupDialogs["SPELLTRACKERTARGET_RESET"] = {
    text = "Reset all Spell Tracker Target settings?",
    button1 = YES or "Yes",
    button2 = NO or "No",
    OnAccept = function() ns:ResetSettings() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

-- Show the window (used by a click on the bars in Edit Mode).
function ns:OpenOptions()
    if not optionsFrame then Build() end
    optionsFrame:Show()
    optionsFrame:Raise()
end

function ns:ToggleOptions()
    if not optionsFrame then Build() end
    if optionsFrame:IsShown() then
        optionsFrame:Hide()
    else
        optionsFrame:Show()
    end
end
