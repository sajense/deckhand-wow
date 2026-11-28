-- DeckHand: grip setup panel.
-- A 4 x 4 grid (grips x trigger layers). Drag spells, items or macros onto
-- a slot with the touchscreen or trackpad, or pick one up and tap a slot.
-- Drag a slot's spell away to clear it. Changes apply out of combat.

local _, DH = ...
local S = DH:RegisterModule("GripSetup", {})
DH.GripSetup = S

local SLOT = 40
local GAP = 6
local LABEL_W = 36
local HEADER_H = 22

local function slotName(g, layer)
    return string.format("DeckHandGripSetupSlot%d_%d", g, layer)
end

local function onReceive(slot)
    local G = DH.Grips
    local action = G:CursorAction()
    if not action or InCombatLockdown() then return end
    local old = G:GetAction(slot.grip, slot.layer)
    if G:SetAction(slot.grip, slot.layer, action) then
        ClearCursor()
        G:PickUp(old)   -- swap, like normal action bars
    end
end

local function onDragStart(slot)
    local G = DH.Grips
    local action = G:GetAction(slot.grip, slot.layer)
    if action and G:SetAction(slot.grip, slot.layer, nil) then
        G:PickUp(action)
    end
end

function S:Build()
    if self.frame then return end
    local G = DH.Grips
    local cols, rows = G.NUM_LAYERS, #G.GRIPS
    local f = CreateFrame("Frame", "DeckHandGripSetup", UIParent, "BackdropTemplate")
    f:SetSize(LABEL_W + cols * (SLOT + GAP) + 12, HEADER_H + 26 + rows * (SLOT + GAP) + 10)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
    f:SetFrameStrata("DIALOG")
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    f:SetBackdropColor(0, 0, 0, 0.8)
    f:SetBackdropBorderColor(0.31, 0.76, 0.97, 0.9)
    f:EnableMouse(true)
    f:Hide()

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 8, -6)
    f.title:SetText("DeckHand grips: drag spells onto the slots")

    for layer, name in ipairs(G.LAYERS) do
        local h = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        h:SetPoint("TOPLEFT", LABEL_W + 6 + (layer - 1) * (SLOT + GAP), -HEADER_H - 4)
        h:SetWidth(SLOT)
        h:SetJustifyH("CENTER")
        h:SetText(name == "" and "Alone" or name)
    end

    f.slots = {}
    for g, grip in ipairs(G.GRIPS) do
        local y = -HEADER_H - 20 - (g - 1) * (SLOT + GAP)
        local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("TOPLEFT", 8, y - SLOT / 2 + 6)
        label:SetText(grip.label)
        for layer = 1, cols do
            local slot = CreateFrame("Button", slotName(g, layer), f)
            slot:SetSize(SLOT, SLOT)
            slot:SetPoint("TOPLEFT", LABEL_W + 6 + (layer - 1) * (SLOT + GAP), y)
            slot.grip, slot.layer = g, layer
            slot.icon = slot:CreateTexture(nil, "ARTWORK")
            slot.icon:SetAllPoints()
            slot:RegisterForDrag("LeftButton")
            slot:SetScript("OnReceiveDrag", onReceive)
            slot:SetScript("OnClick", onReceive)
            slot:SetScript("OnDragStart", onDragStart)
            f.slots[#f.slots + 1] = slot
        end
    end

    self.frame = f
    G.OnSlotsChanged = function() S:Refresh() end
end

function S:Refresh()
    if not self.frame then return end
    for _, slot in ipairs(self.frame.slots) do
        local action = DH.Grips:GetAction(slot.grip, slot.layer)
        slot.icon:SetTexture(DH.Grips.IconFor(action) or "Interface\\Buttons\\UI-Quickslot2")
        slot.icon:SetAlpha(action and 1 or 0.35)
    end
end

function S:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function S:SetShown(shown)
    self:Build()
    self.frame:SetShown(shown)
    self:Refresh()
end
