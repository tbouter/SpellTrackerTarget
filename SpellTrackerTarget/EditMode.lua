-- Spell Tracker Target - Edit Mode support
-- While Blizzard's Edit Mode is open, the window shows a gold-bordered box you can drag.
-- If the game has no Edit Mode, use "Unlock" in /stt instead.

local ADDON_NAME, ns = ...

ns.editModeActive = false

function ns:CreateMover()
    local f = self.frame
    local m = CreateFrame("Frame", nil, f)
    m:SetFrameLevel(f:GetFrameLevel() + 20)
    m:EnableMouse(true)
    m:RegisterForDrag("LeftButton")

    -- WoW Forever look: dark charcoal fill with a thin gold border.
    local box = CreateFrame("Frame", nil, m, BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetAllPoints(m)
    box:SetFrameLevel(m:GetFrameLevel())
    if box.SetBackdrop then
        box:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 2,
        })
        box:SetBackdropColor(0.039, 0.043, 0.055, 0.55)
        box:SetBackdropBorderColor(0.85, 0.66, 0.18, 1)
    else
        m.tex = m:CreateTexture(nil, "BACKGROUND")
        m.tex:SetAllPoints(m)
        m.tex:SetColorTexture(0.039, 0.043, 0.055, 0.55)
    end
    m.box = box

    m.label = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    m.label:SetPoint("CENTER", m, "CENTER", 0, 0)
    m.label:SetFont("Fonts\\FRIZQT__.TTF", 13, "OUTLINE")
    if not m.label:GetFont() and STANDARD_TEXT_FONT then
        m.label:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
    end
    m.label:SetTextColor(1, 0.82, 0)
    m.label:SetText("Spell Tracker Target")

    m:SetScript("OnMouseDown", function(self)
        self.dragged = false
    end)
    m:SetScript("OnDragStart", function(self)
        self.dragged = true
        if ns:CombatLocked() then
            -- Moving is blocked in combat.
            ns:CombatBlocked("Moving the bars")
            return
        end
        if pcall(f.StartMoving, f) then
            ns.moving = true
        end
    end)
    m:SetScript("OnDragStop", function()
        if not pcall(f.StopMovingOrSizing, f) and ns:CombatLocked() then
            ns.stopMoveAfterCombat = true
        end
        ns.moving = false
        ns:SavePosition()
    end)
    m:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" then
            -- A click (not a drag) in Edit Mode opens the settings.
            if ns.editModeActive and not self.dragged and ns.OpenOptions then
                ns:OpenOptions()
            end
        elseif button == "RightButton" and not ns.editModeActive then
            -- Right-click locks again when unlocked by hand.
            ns:SetLocked(true)
        end
        self.dragged = false
    end)
    m:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Spell Tracker Target")
        GameTooltip:AddLine("Drag to move.", 1, 1, 1)
        if ns.editModeActive then
            GameTooltip:AddLine("Click to open the settings.", 1, 1, 1)
        else
            GameTooltip:AddLine("Right-click to lock.", 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    m:Hide()
    self.mover = m
end

function ns:UpdateMover()
    if not self.mover then return end
    -- In combat the drag box is hidden, so the bars cannot be moved.
    local combat = self:CombatLocked()
    local show = (self.editModeActive or not self.db.locked) and not combat
    if not show and (self.mover:IsShown() or self.moving) then
        -- Stop a drag that is still running.
        if not pcall(self.frame.StopMovingOrSizing, self.frame) and self.moving then
            -- Hidden box: no OnDragStop later, so stop again after combat.
            self.stopMoveAfterCombat = true
        end
        if self.moving and combat then
            -- Save where it stopped once combat ends.
            self.pendingPositionSave = true
            self:RememberPosition()
        end
        self.moving = false
    end
    -- Cover the sample bars.
    local m, f, pf = self.mover, self.frame, self.preview
    -- Never throw if the game refuses one of these calls.
    pcall(m.ClearAllPoints, m)
    if self:GrowsUp() then
        pcall(m.SetPoint, m, "TOPLEFT", pf, "TOPLEFT", -2, 2)
        pcall(m.SetPoint, m, "BOTTOMRIGHT", f, "BOTTOMRIGHT", 2, -2)
    else
        pcall(m.SetPoint, m, "TOPLEFT", f, "TOPLEFT", -2, 2)
        pcall(m.SetPoint, m, "BOTTOMRIGHT", pf, "BOTTOMRIGHT", 2, -2)
    end
    pcall(m.SetShown, m, show)
end

local function OnEnterEditMode()
    if ns.editModeActive then return end
    ns.editModeActive = true
    ns:UpdateVisibility()
end

local function OnExitEditMode()
    if not ns.editModeActive then return end
    ns.editModeActive = false
    ns:UpdateVisibility()
end

local hooked = false
function ns:SetupEditMode()
    if hooked or not EditModeManagerFrame then return end
    hooked = true

    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("EditMode.Enter", OnEnterEditMode, ns)
        EventRegistry:RegisterCallback("EditMode.Exit", OnExitEditMode, ns)
    end
    if EditModeManagerFrame.EnterEditMode then
        hooksecurefunc(EditModeManagerFrame, "EnterEditMode", OnEnterEditMode)
    end
    if EditModeManagerFrame.ExitEditMode then
        hooksecurefunc(EditModeManagerFrame, "ExitEditMode", OnExitEditMode)
    end

    if EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive() then
        OnEnterEditMode()
    end
end

function ns:HasEditMode()
    return EditModeManagerFrame ~= nil
end
