-- DeckHand: back grip buttons with trigger layers.
--
-- Steam Input sends a keyboard key for each Steam Deck back grip (DeckHand's
-- template uses F6-F9). Each grip is a secure action button with four
-- layers, picked by the triggers at the moment you press the grip:
--
--     alone      with LT      with RT      with LT + RT
--
-- The layer is chosen inside Blizzard's secure environment, which can read
-- the gamepad state (GetGamePadState), so it works in combat. The crossbar
-- keeps L2/R2 as they are; the grips simply add 16 more slots beside it.

local _, DH = ...
local G = DH:RegisterModule("Grips", {})
DH.Grips = G

G.GRIPS = {
    { label = "L4", key = "F6", side = "left",  row = 1 },
    { label = "R4", key = "F7", side = "right", row = 1 },
    { label = "L5", key = "F8", side = "left",  row = 2 },
    { label = "R5", key = "F9", side = "right", row = 2 },
}
G.LAYERS = { "", "LT", "RT", "LT+RT" }
G.NUM_LAYERS = #G.LAYERS

-- Same size and art as the crossbar's round buttons (Blizzard_GamepadActionBars:
-- circle style, expanded size 38).
local BUTTON_SIZE = 38
local ROW_GAP = 8
local ART = {
    shadow = "gamepad-actionbar-circleslot-dropshadow",
    empty = "gamepad-actionbar-slot-bg-empty",
    border = "gamepad-actionbar-circleslot-border-normal",
    pushed = "gamepad-actionbar-circleslot-border-pressed",
    iconBorder = "gamepad-actionbar-circleslot-iconframe-border",
    mask = "CircleMask",
}
local pending = false

-- --------------------------------------------------------------------------
-- Saved actions: DH.db.grips.slots[grip][layer] = { kind, id }
-- --------------------------------------------------------------------------

local function slots(g)
    local db = DH.db.grips.slots
    db[g] = db[g] or {}
    return db[g]
end

function G:GetAction(g, layer)
    return slots(g)[layer]
end

local function iconFor(action)
    if not action then return nil end
    if action.kind == "spell" then
        return C_Spell.GetSpellTexture(action.id)
    elseif action.kind == "item" then
        return C_Item.GetItemIconByID(action.id)
    elseif action.kind == "macro" then
        local _, icon = GetMacroInfo(action.id)
        return icon
    end
end
G.IconFor = iconFor

function G:CursorAction()
    local kind, a, _, d = GetCursorInfo()
    if kind == "spell" then
        return d and { kind = "spell", id = d } or nil   -- "spell", index, book, spellID
    elseif kind == "item" then
        return { kind = "item", id = a }
    elseif kind == "macro" then
        return { kind = "macro", id = a }
    end
end

function G:PickUp(action)
    if not action then return end
    if action.kind == "spell" then
        C_Spell.PickupSpell(action.id)
    elseif action.kind == "item" then
        C_Item.PickupItem(action.id)
    elseif action.kind == "macro" then
        PickupMacro(action.id)
    end
end

-- --------------------------------------------------------------------------
-- Secure buttons
-- --------------------------------------------------------------------------

-- Runs in the secure environment before each click: pick the layer from the
-- triggers and copy that layer's action onto the button's normal attributes.
local PRE_CLICK = [[
    local lt, rt = false, false
    local state = GetGamePadState()
    if state and state.buttons then
        local ltIndex, rtIndex = self:GetAttribute("dh-lt"), self:GetAttribute("dh-rt")
        lt = ltIndex and state.buttons[ltIndex] or false
        rt = rtIndex and state.buttons[rtIndex] or false
    end
    local layer = (lt and rt) and 4 or (lt and 2) or (rt and 3) or 1
    local kind = self:GetAttribute("dh-type" .. layer)
    self:SetAttribute("type", kind)
    self:SetAttribute("spell", kind == "spell" and self:GetAttribute("dh-value" .. layer) or nil)
    self:SetAttribute("item", kind == "item" and self:GetAttribute("dh-value" .. layer) or nil)
    self:SetAttribute("macro", kind == "macro" and self:GetAttribute("dh-value" .. layer) or nil)
]]

local function applyLayer(button, layer, action)
    -- Secure attributes can only change out of combat.
    if InCombatLockdown() then return false end
    if not action then
        button:SetAttribute("dh-type" .. layer, nil)
        button:SetAttribute("dh-value" .. layer, nil)
    elseif action.kind == "item" then
        button:SetAttribute("dh-type" .. layer, "item")
        button:SetAttribute("dh-value" .. layer, "item:" .. action.id)
    else
        button:SetAttribute("dh-type" .. layer, action.kind)
        button:SetAttribute("dh-value" .. layer, action.id)
    end
    return true
end

function G:SetAction(g, layer, action)
    if InCombatLockdown() then
        DH:Print("can't change grips in combat")
        return false
    end
    slots(g)[layer] = action
    applyLayer(self.buttons[g], layer, action)
    self:UpdateIcons()
    if self.OnSlotsChanged then self:OnSlotsChanged() end
    return true
end

local function triggerIndex(binding)
    if not (C_GamePad and C_GamePad.ButtonBindingToIndex) then return nil end
    local index = C_GamePad.ButtonBindingToIndex(binding)
    -- The API is 0-based; the state table is a Lua (1-based) list.
    return index and (index + 1) or nil
end

local function createButton(g)
    local grip = G.GRIPS[g]
    local button = CreateFrame("Button", "DeckHandGrip" .. g, UIParent, "SecureActionButtonTemplate")
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetAttribute("useOnKeyDown", true)
    button.grip = g

    -- Round crossbar look: shadow, empty-slot art, masked icon, border.
    button.shadow = button:CreateTexture(nil, "BACKGROUND", nil, -1)
    button.shadow:SetAtlas(ART.shadow)
    button.shadow:SetPoint("CENTER")
    button.shadow:SetSize(BUTTON_SIZE * 1.5, BUTTON_SIZE * 1.5)

    -- Empty look: a dark filled circle with the grip name in the middle.
    button.fill = button:CreateTexture(nil, "BACKGROUND")
    button.fill:SetColorTexture(0.05, 0.05, 0.08, 0.75)
    button.fill:SetAllPoints()

    button.empty = button:CreateTexture(nil, "BACKGROUND", nil, 1)
    button.empty:SetAtlas(ART.empty)
    button.empty:SetAllPoints()

    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    local mask = button:CreateMaskTexture()
    mask:SetAtlas(ART.mask)
    mask:SetAllPoints(button.icon)
    button.icon:AddMaskTexture(mask)
    button.empty:AddMaskTexture(mask)
    button.fill:AddMaskTexture(mask)

    button.border = button:CreateTexture(nil, "OVERLAY")
    button.border:SetAtlas(ART.iconBorder)
    button.border:SetAllPoints()
    button:SetNormalAtlas(ART.border)
    button:SetPushedAtlas(ART.pushed)

    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline")
    button.label:SetText(grip.label)

    SecureHandlerWrapScript(button, "OnClick", G.header, PRE_CLICK)

    -- Report each press to the grip tester (display only, not secure).
    button:HookScript("PostClick", function(self, _, down)
        if down == false then return end
        local layer = G:CurrentLayer()
        if DH.GripTester then
            DH.GripTester:ShowPress(G.GRIPS[self.grip].label, G.LAYERS[layer], G:GetAction(self.grip, layer))
        end
    end)
    return button
end

-- --------------------------------------------------------------------------
-- Display: icons follow the triggers you're holding (display only)
-- --------------------------------------------------------------------------

function G:CurrentLayer()
    local state = C_GamePad and C_GamePad.GetDeviceMappedState and C_GamePad.GetDeviceMappedState()
    if not state or not state.buttons then return 1 end
    local lt = self.ltIndex and state.buttons[self.ltIndex]
    local rt = self.rtIndex and state.buttons[self.rtIndex]
    return (lt and rt) and 4 or (lt and 2) or (rt and 3) or 1
end

function G:UpdateIcons()
    if not self.buttons then return end
    local layer = self:CurrentLayer()
    self.shownLayer = layer
    for g, button in ipairs(self.buttons) do
        local action = slots(g)[layer]
        local icon = iconFor(action)
        button.icon:SetTexture(icon)
        button.icon:SetShown(icon ~= nil)
        button.empty:SetShown(icon == nil)
        -- Name in the middle when empty, small tag underneath when filled.
        button.label:ClearAllPoints()
        if icon then
            button.label:SetPoint("BOTTOM", button, "BOTTOM", 0, -4)
        else
            button.label:SetPoint("CENTER")
        end
    end
end

-- The crossbar frame from Blizzard_GamepadActionBars, if it's loaded.
local function crossbar()
    return _G.GamepadMainActionBarFrame
end

-- Grips are children of the crossbar, so they show, hide, move and scale
-- together with it (compact mode included). The crossbar frame itself is
-- much wider than its buttons (656 px), so the grips are placed from the
-- centre of its button area (PageUnit), like Blizzard's own class action
-- buttons: L4/L5 left of the D-pad, R4/R5 right of the face buttons.
local BAR_HALF_WIDTH = 160

local function position(button, g)
    local grip = G.GRIPS[g]
    local p = DH.db.grips
    local bar = crossbar()
    local parent = bar or UIParent
    if button:GetParent() ~= parent then
        button:SetParent(parent)
    end
    button:SetScale(p.scale or 1)
    local x = (grip.side == "left" and -1 or 1) * (BAR_HALF_WIDTH + p.gap)
    local y = p.height + (grip.row == 1 and 1 or -1) * (BUTTON_SIZE + ROW_GAP) / 2
    button:ClearAllPoints()
    if bar then
        button:SetPoint("CENTER", bar.PageUnit or bar, "CENTER", x, y)
    else
        button:SetPoint("CENTER", UIParent, "BOTTOM", x, 160 + y)
    end
end

function G:Refresh()
    if not self.buttons then return end
    if InCombatLockdown() then
        pending = true
        return
    end
    pending = false
    ClearOverrideBindings(self.header)
    for g, button in ipairs(self.buttons) do
        button:SetAttribute("dh-lt", self.ltIndex)
        button:SetAttribute("dh-rt", self.rtIndex)
        for layer = 1, G.NUM_LAYERS do
            applyLayer(button, layer, slots(g)[layer])
        end
        position(button, g)
        button:SetShown(DH.db.grips.enabled)
        if DH.db.grips.enabled then
            SetOverrideBindingClick(self.header, true, G.GRIPS[g].key, button:GetName(), "LeftButton")
        end
    end
    self:UpdateIcons()
end

function G:SetEnabled(enabled)
    DH.db.grips.enabled = enabled and true or false
    self:Refresh()
end

function G:OnLogin()
    self.header = CreateFrame("Frame", "DeckHandGripHeader", UIParent, "SecureHandlerBaseTemplate")
    self.ltIndex = triggerIndex("PADLTRIGGER")
    self.rtIndex = triggerIndex("PADRTRIGGER")
    self.buttons = {}
    for g = 1, #G.GRIPS do
        self.buttons[g] = createButton(g)
    end

    -- Keep icons in step with the triggers; cheap, display only.
    local elapsed = 0
    self.header:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.05 then return end
        elapsed = 0
        if G:CurrentLayer() ~= G.shownLayer then G:UpdateIcons() end
    end)

    self:Refresh()
end

DH:On("PLAYER_REGEN_ENABLED", function()
    if pending then G:Refresh() end
end)

-- If the gamepad bars load after DeckHand, move the grips onto them.
DH:On("ADDON_LOADED", function(_, name)
    if name == "Blizzard_GamepadActionBars" then G:Refresh() end
end)
