-- DeckHand: grip bars.
--
-- WoW Forever's gamepad crossbar gives you a bar for no trigger, L2, R2 and
-- L2+R2. The Steam Deck's back grips (L4, R4, L5, R5) aren't visible to WoW,
-- so Steam Input maps them to keyboard modifiers (see docs/steam-input.md).
-- Each modifier gets its own 8-slot bar, laid out like a crossbar bar:
--
--          D-pad                 Face buttons
--            2                       6
--          1   3                   5   7
--            4                       8
--
-- While the grip is held, the bar is shown and the D-pad / face buttons cast
-- from it. This works through secure action buttons and override bindings,
-- which are allowed for add-ons and keep working in combat.

local _, DH = ...
local G = DH:RegisterModule("GripBars", {})
DH.GripBars = G

G.NUM_SLOTS = 8

-- Gamepad button for each slot, in crossbar order.
G.SLOT_KEYS = {
    "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN",  -- left diamond
    "PAD3", "PAD4", "PAD2", "PAD1",                  -- right diamond: X, Y, B, A
}
G.SLOT_GLYPHS = { "<", "^", ">", "v", "X", "Y", "B", "A" }

-- One bar per grip. `binding` is the modifier prefix WoW uses for bindings
-- (always in ALT-CTRL-SHIFT- order); `condition` decides when it's shown.
G.BARS = {
    { grip = "L4", mods = "Shift",        binding = "SHIFT-",
      condition = "[mod:shift,nomod:ctrl,nomod:alt]" },
    { grip = "R4", mods = "Ctrl",         binding = "CTRL-",
      condition = "[mod:ctrl,nomod:shift,nomod:alt]" },
    { grip = "L5", mods = "Alt",          binding = "ALT-",
      condition = "[mod:alt,nomod:shift,nomod:ctrl]" },
    { grip = "R5", mods = "Shift + Ctrl", binding = "CTRL-SHIFT-",
      condition = "[mod:shift,mod:ctrl,nomod:alt]" },
}

local BUTTON_SIZE = 40
local DIAMOND_OFFSET = 34   -- distance from diamond centre to a button
local DIAMOND_GAP = 120     -- distance from bar centre to each diamond centre
local EMPTY_ICON = "Interface\\Buttons\\UI-Quickslot2"

local pending = false

-- --------------------------------------------------------------------------
-- Saved data
-- --------------------------------------------------------------------------

local function barDB(b)
    local db = DH.db.gripBars
    db.bars[b] = db.bars[b] or { enabled = true, slots = {} }
    return db.bars[b]
end

-- An action stored in a slot: { kind = "spell"|"item"|"macro", id = number }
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

-- Read what's on the cursor as a storable action, or nil.
function G:CursorAction()
    local kind, a, _, d = GetCursorInfo()
    if kind == "spell" then
        -- GetCursorInfo returns: "spell", spellIndex, bookType, spellID
        return d and { kind = "spell", id = d } or nil
    elseif kind == "item" then
        return { kind = "item", id = a }
    elseif kind == "macro" then
        return { kind = "macro", id = a }
    end
end

-- --------------------------------------------------------------------------
-- Buttons
-- --------------------------------------------------------------------------

local function applyAction(button, action)
    -- Secure attributes can only change out of combat.
    if InCombatLockdown() then return false end
    if not action then
        button:SetAttribute("type", nil)
        button:SetAttribute("spell", nil)
        button:SetAttribute("item", nil)
        button:SetAttribute("macro", nil)
    elseif action.kind == "spell" then
        button:SetAttribute("type", "spell")
        button:SetAttribute("spell", action.id)
    elseif action.kind == "item" then
        button:SetAttribute("type", "item")
        button:SetAttribute("item", "item:" .. action.id)
    elseif action.kind == "macro" then
        button:SetAttribute("type", "macro")
        button:SetAttribute("macro", action.id)
    end
    button.icon:SetTexture(iconFor(action) or EMPTY_ICON)
    button.icon:SetAlpha(action and 1 or 0.35)
    return true
end

function G:SetSlot(b, i, action)
    if InCombatLockdown() then
        DH:Print("can't change grip bars in combat")
        return false
    end
    barDB(b).slots[i] = action
    return applyAction(self.bars[b].buttons[i], action)
end

local function pickUp(action)
    if action.kind == "spell" then
        C_Spell.PickupSpell(action.id)
    elseif action.kind == "item" then
        C_Item.PickupItem(action.id)
    elseif action.kind == "macro" then
        PickupMacro(action.id)
    end
end

-- Dropping something on a slot (touchscreen / trackpad drag, or click while
-- carrying it) stores it. Only while setting up, so nothing changes by accident.
local function onReceive(button)
    if not G:IsSetupShown() or InCombatLockdown() then return end
    local action = G:CursorAction()
    if not action then return end
    local old = barDB(button.bar).slots[button.slot]
    G:SetSlot(button.bar, button.slot, action)
    ClearCursor()
    if old then pickUp(old) end  -- swap, like normal action bars
end

local function onDragStart(button)
    if not G:IsSetupShown() or InCombatLockdown() then return end
    local action = barDB(button.bar).slots[button.slot]
    if action then
        G:SetSlot(button.bar, button.slot, nil)
        pickUp(action)
    end
end

local function createButton(bar, b, i)
    local name = string.format("DeckHandGrip%dButton%d", b, i)
    local button = CreateFrame("Button", name, bar, "SecureActionButtonTemplate")
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button.bar, button.slot = b, i
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:RegisterForDrag("LeftButton")

    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()

    button.glyph = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.glyph:SetPoint("BOTTOMRIGHT", -2, 2)
    button.glyph:SetText(G.SLOT_GLYPHS[i])

    -- Clicking while carrying a spell places it instead of casting.
    button:SetScript("PreClick", function(self)
        if G:IsSetupShown() and not InCombatLockdown() and GetCursorInfo() then
            self.placing = true
            self:SetAttribute("type", nil)
        end
    end)
    button:SetScript("PostClick", function(self)
        if self.placing then
            self.placing = nil
            onReceive(self)
            applyAction(self, barDB(self.bar).slots[self.slot])
        end
    end)
    button:SetScript("OnReceiveDrag", onReceive)
    button:SetScript("OnDragStart", onDragStart)

    -- Position in the crossbar diamonds.
    local left = i <= 4
    local pos = (i - 1) % 4 + 1   -- 1 left, 2 up, 3 right, 4 down
    local dx = ({ -DIAMOND_OFFSET, 0, DIAMOND_OFFSET, 0 })[pos]
    local dy = ({ 0, DIAMOND_OFFSET, 0, -DIAMOND_OFFSET })[pos]
    button:SetPoint("CENTER", bar, "CENTER", (left and -DIAMOND_GAP or DIAMOND_GAP) + dx, dy)
    return button
end

local function createBar(b)
    local info = G.BARS[b]
    local bar = CreateFrame("Frame", "DeckHandGripBar" .. b, UIParent, "SecureHandlerStateTemplate")
    bar:SetSize(2 * (DIAMOND_GAP + DIAMOND_OFFSET + BUTTON_SIZE), 3 * BUTTON_SIZE)
    bar:SetFrameStrata("HIGH")
    bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 220)

    bar.label = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bar.label:SetPoint("CENTER")
    bar.label:SetText(info.grip)

    bar.buttons = {}
    for i = 1, G.NUM_SLOTS do
        bar.buttons[i] = createButton(bar, b, i)
    end
    return bar
end

-- --------------------------------------------------------------------------
-- Visibility and bindings
-- --------------------------------------------------------------------------

function G:IsSetupShown()
    return DH.db.gripBars.setup == true
end

local function visibilityFor(b)
    if not barDB(b).enabled then return "hide" end
    if G:IsSetupShown() then return "show" end
    return G.BARS[b].condition .. " show; hide"
end

-- Bars are laid out side by side while setting up, stacked otherwise.
local function positionBar(b)
    local bar = G.bars[b]
    local pos = DH.db.gripBars.position
    bar:ClearAllPoints()
    if G:IsSetupShown() then
        bar:SetPoint("CENTER", UIParent, "CENTER", 0, 200 - (b - 1) * (3 * BUTTON_SIZE + 10))
    else
        bar:SetPoint(pos[1], UIParent, pos[3], pos[4], pos[5])
    end
    bar:SetScale(DH.db.gripBars.scale or 1)
end

function G:Refresh()
    if not self.bars then return end
    if InCombatLockdown() then
        pending = true
        return
    end
    pending = false

    ClearOverrideBindings(self.owner)
    for b = 1, #G.BARS do
        local bar = self.bars[b]
        positionBar(b)
        RegisterStateDriver(bar, "visibility", visibilityFor(b))
        if barDB(b).enabled then
            for i, key in ipairs(G.SLOT_KEYS) do
                SetOverrideBindingClick(self.owner, true, G.BARS[b].binding .. key,
                    bar.buttons[i]:GetName(), "LeftButton")
            end
        end
        for i = 1, G.NUM_SLOTS do
            applyAction(bar.buttons[i], barDB(b).slots[i])
        end
    end
end

function G:SetSetupShown(shown)
    if InCombatLockdown() then
        DH:Print("can't change grip bars in combat")
        return false
    end
    DH.db.gripBars.setup = shown and true or false
    self:Refresh()
    return true
end

function G:SetBarEnabled(b, enabled)
    barDB(b).enabled = enabled and true or false
    self:Refresh()
end

function G:OnLogin()
    -- Override bindings need an owner frame; it never shows.
    self.owner = CreateFrame("Frame", "DeckHandGripBindingOwner", UIParent)
    self.bars = {}
    for b = 1, #G.BARS do
        self.bars[b] = createBar(b)
    end
    -- Never start a session in setup mode.
    DH.db.gripBars.setup = false
    self:Refresh()
end

DH:On("PLAYER_REGEN_ENABLED", function()
    if pending then G:Refresh() end
end)
