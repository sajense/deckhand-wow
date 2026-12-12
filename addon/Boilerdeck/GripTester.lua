-- Boilerdeck: grip tester.
--
-- The Steam Deck's back grips reach WoW only as keyboard keys that Steam
-- Input sends (Boilerdeck's Steam Input template uses F6-F9). This small
-- on-screen panel lights up L4 / R4 / L5 / R5 while their key is held and
-- shows the last key WoW received, so you can check the Steam Input side
-- works before setting the grips up in an add-on such as Easy Controller.

local _, DH = ...
local T = DH:RegisterModule("GripTester", {})
DH.GripTester = T

T.GRIPS = {
    { label = "L4", key = "F6" },
    { label = "R4", key = "F7" },
    { label = "L5", key = "F8" },
    { label = "R5", key = "F9" },
}

local ON_COLOR  = { 0.31, 0.76, 0.97, 1 }
local OFF_COLOR = { 0.45, 0.45, 0.45, 0.6 }

T.held = {}
T.lastKey = nil

local function savePosition(f)
    local point, _, relPoint, x, y = f:GetPoint(1)
    DH.db.tester.point = { point, "UIParent", relPoint, x, y }
end

function T:Build()
    if self.frame then return end

    local f = CreateFrame("Frame", "BoilerdeckGripTester", UIParent, "BackdropTemplate")
    f:SetSize(240, 64)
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
        if not DH.db.tester.locked then frame:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(frame)
        frame:StopMovingOrSizing()
        savePosition(frame)
    end)

    f.slots = {}
    for i, grip in ipairs(T.GRIPS) do
        local text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        text:SetPoint("TOPLEFT", f, "TOPLEFT", 6 + (i - 1) * 52, -6)
        text:SetWidth(52)
        text:SetJustifyH("CENTER")
        text:SetText(grip.label)
        f.slots[i] = text
    end

    f.last = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.last:SetPoint("BOTTOM", f, "BOTTOM", 0, 20)

    f.press = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.press:SetPoint("BOTTOM", f, "BOTTOM", 0, 5)
    f.press:SetWidth(230)

    -- Listen to the keyboard without taking keys away from WoW or other
    -- add-ons. Propagation can only be set out of combat, so it's set once.
    local catcher = CreateFrame("Frame", nil, f)
    catcher:EnableKeyboard(true)
    catcher:SetPropagateKeyboardInput(true)
    catcher:SetScript("OnKeyDown", function(_, key) T:OnKey(key, true) end)
    catcher:SetScript("OnKeyUp", function(_, key) T:OnKey(key, false) end)
    f.catcher = catcher

    self.frame = f
end

function T:OnKey(key, down)
    if down then
        self.lastKey = key
    end
    self.held[key] = down or nil
    self:Refresh()
end

function T:Refresh()
    local f = self.frame
    if not f then return end
    for i, grip in ipairs(T.GRIPS) do
        local c = self.held[grip.key] and ON_COLOR or OFF_COLOR
        f.slots[i]:SetTextColor(c[1], c[2], c[3], c[4])
    end
    f.last:SetText("Last key: " .. (self.lastKey or "-"))
    f.press:SetText(self.lastPress or "Press a grip")
end

-- Called by the grip buttons after each press.
function T:ShowPress(label, layer, action)
    local name = DH.GripSetup and DH.GripSetup.ActionName(action) or "?"
    self.lastPress = string.format("%s%s: %s", label, layer ~= "" and (" (" .. layer .. ")") or "", name)
    if self.frame then self.frame.press:SetText(self.lastPress) end
end

function T:ApplySettings()
    if InCombatLockdown() then return end
    self:Build()
    local f, s = self.frame, DH.db.tester
    f:ClearAllPoints()
    local p = s.point
    f:SetPoint(p[1], UIParent, p[3], p[4], p[5])
    f:EnableMouse(not s.locked)
    f:SetShown(s.shown and not self.suppressed)
    self:Refresh()
end

-- Temporarily hide the tester (e.g. while the grip setup panel is open).
function T:SetSuppressed(suppressed)
    self.suppressed = suppressed or nil
    self:ApplySettings()
end

function T:ResetPosition()
    DH.db.tester.point = { "TOP", "UIParent", "TOP", 0, -140 }
    self:ApplySettings()
end

function T:OnLogin()
    self:ApplySettings()
end
