-- DeckHand: on-screen indicator showing which modifiers are held.
-- Handy for learning grip combos, since the gamepad bars don't always show
-- which modifier layer you're on.

local _, DH = ...
local I = DH:RegisterModule("Indicator", {})
DH.Indicator = I

local ON_COLOR  = { 0.31, 0.76, 0.97, 1 }
local OFF_COLOR = { 0.45, 0.45, 0.45, 0.6 }

local SLOTS = {
    { key = "Shift", label = "SHIFT", test = IsShiftKeyDown },
    { key = "Ctrl",  label = "CTRL",  test = IsControlKeyDown },
    { key = "Alt",   label = "ALT",   test = IsAltKeyDown },
}

local function savePosition(f)
    local point, _, relPoint, x, y = f:GetPoint(1)
    DH.db.indicator.point = { point, "UIParent", relPoint, x, y }
end

function I:Build()
    if self.frame then return end

    local f = CreateFrame("Frame", "DeckHandIndicator", UIParent, "BackdropTemplate")
    f:SetSize(186, 30)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    f:SetBackdropColor(0, 0, 0, 0.55)
    f:SetBackdropBorderColor(0, 0, 0, 0.9)

    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(frame)
        if not DH.db.indicator.locked then frame:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(frame)
        frame:StopMovingOrSizing()
        savePosition(frame)
    end)

    f.slots = {}
    local width = 60
    for i, slot in ipairs(SLOTS) do
        local text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        text:SetPoint("LEFT", f, "LEFT", 3 + (i - 1) * width, 0)
        text:SetWidth(width)
        text:SetJustifyH("CENTER")
        text:SetText(slot.label)
        f.slots[i] = text
    end

    -- Poll lightly as well as listening for the event, so emulated
    -- (gamepad) modifiers are caught even if no event fires for them.
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= 0.05 then
            elapsed = 0
            I:Refresh()
        end
    end)

    self.frame = f
end

function I:Refresh()
    local f = self.frame
    if not f or not f:IsShown() then return end
    for i, slot in ipairs(SLOTS) do
        local c = slot.test() and ON_COLOR or OFF_COLOR
        f.slots[i]:SetTextColor(c[1], c[2], c[3], c[4])
    end
end

function I:ApplySettings()
    self:Build()
    local f, s = self.frame, DH.db.indicator
    f:ClearAllPoints()
    local p = s.point
    f:SetPoint(p[1], UIParent, p[3], p[4], p[5])
    f:SetScale(s.scale or 1)
    f:EnableMouse(not s.locked)
    f:SetShown(s.shown)
    self:Refresh()
end

function I:ResetPosition()
    DH.db.indicator.point = { "CENTER", "UIParent", "CENTER", 0, -180 }
    self:ApplySettings()
end

function I:OnLogin()
    self:ApplySettings()
end

DH:On("MODIFIER_STATE_CHANGED", function()
    I:Refresh()
end)
