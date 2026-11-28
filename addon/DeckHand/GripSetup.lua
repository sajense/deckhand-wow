-- DeckHand: grip setup panel.
--
-- Left: a 4 x 4 grid of grip slots (L4/R4/L5/R5 x alone/LT/RT/LT+RT).
-- Right: your castable spells. Tap a slot, then tap a spell to put it
-- there; "Clear" empties the selected slot. Everything works by tapping
-- (touchscreen or trackpad), because Forever's gamepad spellbook doesn't
-- put spells on the cursor for drag and drop. Dragging still works where
-- the cursor can carry a spell (e.g. from macros or bags).

local _, DH = ...
local S = DH:RegisterModule("GripSetup", {})
DH.GripSetup = S

local SLOT = 40
local GAP = 6
local LABEL_W = 36
local HEADER_H = 26
local LIST_COLS, LIST_ROWS = 6, 5
local LIST_ICON = 36
local EMPTY_ICON = "Interface\\Buttons\\UI-Quickslot2"
local SELECTED = { 0.31, 0.76, 0.97, 1 }

S.selected = { 1, 1 }   -- { grip, layer }
S.page = 1

-- --------------------------------------------------------------------------
-- Spell list: castable (non-passive) spells from the player's spellbook
-- --------------------------------------------------------------------------

function S:CollectSpells()
    local spells, seen = {}, {}
    local book = C_SpellBook
    if not book or not book.GetNumSpellBookSkillLines then return spells end
    local bank = Enum.SpellBookSpellBank.Player
    for line = 1, book.GetNumSpellBookSkillLines() do
        local info = book.GetSpellBookSkillLineInfo(line)
        if info and not info.shouldHide and not info.offSpecID then
            for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local item = book.GetSpellBookItemInfo(i, bank)
                if item and item.itemType == Enum.SpellBookItemType.Spell
                    and not item.isPassive and not item.isOffSpec and not seen[item.actionID] then
                    seen[item.actionID] = true
                    spells[#spells + 1] = { id = item.actionID, name = item.name, icon = item.iconID }
                end
            end
        end
    end
    return spells
end

-- --------------------------------------------------------------------------
-- Actions
-- --------------------------------------------------------------------------

function S:Select(grip, layer)
    self.selected = { grip, layer }
    self:Refresh()
end

function S:AssignSpell(spellID)
    if InCombatLockdown() then
        DH:Print("can't change grips in combat")
        return
    end
    local g, layer = self.selected[1], self.selected[2]
    DH.Grips:SetAction(g, layer, { kind = "spell", id = spellID })
    -- Move on to the next slot so filling a row is quick.
    if layer < DH.Grips.NUM_LAYERS then
        self.selected = { g, layer + 1 }
    elseif g < #DH.Grips.GRIPS then
        self.selected = { g + 1, 1 }
    end
    self:Refresh()
end

function S:ClearSelected()
    DH.Grips:SetAction(self.selected[1], self.selected[2], nil)
    self:Refresh()
end

-- Drag and drop, for anything that is on the cursor.
local function onReceive(slot)
    local G = DH.Grips
    local action = G:CursorAction()
    if not action or InCombatLockdown() then return false end
    local old = G:GetAction(slot.grip, slot.layer)
    if G:SetAction(slot.grip, slot.layer, action) then
        ClearCursor()
        G:PickUp(old)
    end
    return true
end

local function onSlotClick(slot)
    if not onReceive(slot) then
        S:Select(slot.grip, slot.layer)
    end
end

local function onDragStart(slot)
    local G = DH.Grips
    local action = G:GetAction(slot.grip, slot.layer)
    if action and G:SetAction(slot.grip, slot.layer, nil) then
        G:PickUp(action)
    end
end

-- --------------------------------------------------------------------------
-- Frame
-- --------------------------------------------------------------------------

local function button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 26)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

function S:Build()
    if self.frame then return end
    local G = DH.Grips
    local gridW = LABEL_W + G.NUM_LAYERS * (SLOT + GAP)
    local listW = LIST_COLS * (LIST_ICON + 4)
    local f = CreateFrame("Frame", "DeckHandGripSetup", UIParent, "BackdropTemplate")
    f:SetSize(gridW + listW + 40, HEADER_H + LIST_ROWS * (LIST_ICON + 4) + 90)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
    f:SetFrameStrata("DIALOG")
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    f:SetBackdropColor(0, 0, 0, 0.85)
    f:SetBackdropBorderColor(0.31, 0.76, 0.97, 0.9)
    f:EnableMouse(true)
    f:Hide()

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 10, -8)
    f.title:SetText("DeckHand grips: tap a slot, then tap a spell")

    f.close = button(f, "Done", 70, function() S:SetShown(false) end)
    f.close:SetPoint("TOPRIGHT", -8, -6)

    -- Grid --------------------------------------------------------------------
    local gridTop = -HEADER_H - 22
    for layer, name in ipairs(G.LAYERS) do
        local h = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        h:SetPoint("TOPLEFT", LABEL_W + 10 + (layer - 1) * (SLOT + GAP), -HEADER_H - 6)
        h:SetWidth(SLOT)
        h:SetJustifyH("CENTER")
        h:SetText(name == "" and "Alone" or name)
    end

    f.slots = {}
    for g, grip in ipairs(G.GRIPS) do
        local y = gridTop - (g - 1) * (SLOT + GAP)
        local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("TOPLEFT", 10, y - SLOT / 2 + 6)
        label:SetText(grip.label)
        for layer = 1, G.NUM_LAYERS do
            local slot = CreateFrame("Button", string.format("DeckHandGripSetupSlot%d_%d", g, layer), f, "BackdropTemplate")
            slot:SetSize(SLOT, SLOT)
            slot:SetPoint("TOPLEFT", LABEL_W + 10 + (layer - 1) * (SLOT + GAP), y)
            slot:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
            slot.grip, slot.layer = g, layer
            slot.icon = slot:CreateTexture(nil, "ARTWORK")
            slot.icon:SetPoint("TOPLEFT", 2, -2)
            slot.icon:SetPoint("BOTTOMRIGHT", -2, 2)
            slot:RegisterForDrag("LeftButton")
            slot:SetScript("OnReceiveDrag", onReceive)
            slot:SetScript("OnClick", onSlotClick)
            slot:SetScript("OnDragStart", onDragStart)
            f.slots[#f.slots + 1] = slot
        end
    end

    f.selectedText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.selectedText:SetPoint("TOPLEFT", 10, gridTop - #G.GRIPS * (SLOT + GAP) - 6)
    f.selectedText:SetWidth(gridW)
    f.selectedText:SetJustifyH("LEFT")

    f.clear = button(f, "Clear slot", 100, function() S:ClearSelected() end)
    f.clear:SetPoint("TOPLEFT", f.selectedText, "BOTTOMLEFT", 0, -6)

    -- Spell list --------------------------------------------------------------
    local listLeft = gridW + 24
    f.listTitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.listTitle:SetPoint("TOPLEFT", listLeft, -HEADER_H - 6)
    f.listTitle:SetText("Your spells")

    f.list = {}
    for i = 1, LIST_COLS * LIST_ROWS do
        local col, row = (i - 1) % LIST_COLS, math.floor((i - 1) / LIST_COLS)
        local b = CreateFrame("Button", "DeckHandGripSetupSpell" .. i, f)
        b:SetSize(LIST_ICON, LIST_ICON)
        b:SetPoint("TOPLEFT", listLeft + col * (LIST_ICON + 4), gridTop - row * (LIST_ICON + 4))
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b:SetScript("OnClick", function(self)
            if self.spell then S:AssignSpell(self.spell.id) end
        end)
        f.list[i] = b
    end

    f.pageText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.prev = button(f, "<", 40, function() S:SetPage(S.page - 1) end)
    f.next = button(f, ">", 40, function() S:SetPage(S.page + 1) end)
    f.prev:SetPoint("TOPLEFT", listLeft, gridTop - LIST_ROWS * (LIST_ICON + 4) - 6)
    f.next:SetPoint("LEFT", f.prev, "RIGHT", 70, 0)
    f.pageText:SetPoint("LEFT", f.prev, "RIGHT", 6, 0)
    f.pageText:SetWidth(58)
    f.pageText:SetJustifyH("CENTER")

    self.frame = f
    G.OnSlotsChanged = function() S:Refresh() end
end

function S:SetPage(page)
    local pages = math.max(1, math.ceil(#(self.spells or {}) / (LIST_COLS * LIST_ROWS)))
    self.page = math.min(math.max(page, 1), pages)
    self:Refresh()
end

local function actionName(action)
    if not action then return "empty" end
    if action.kind == "spell" then
        return C_Spell.GetSpellName(action.id) or ("spell " .. action.id)
    elseif action.kind == "item" then
        return C_Item.GetItemNameByID(action.id) or ("item " .. action.id)
    elseif action.kind == "macro" then
        return (GetMacroInfo(action.id)) or ("macro " .. action.id)
    end
end
S.ActionName = actionName

function S:Refresh()
    local f = self.frame
    if not f then return end
    local G = DH.Grips
    local sg, sl = self.selected[1], self.selected[2]
    for _, slot in ipairs(f.slots) do
        local action = G:GetAction(slot.grip, slot.layer)
        slot.icon:SetTexture(G.IconFor(action) or EMPTY_ICON)
        slot.icon:SetAlpha(action and 1 or 0.35)
        local selected = slot.grip == sg and slot.layer == sl
        local c = selected and SELECTED or { 0, 0, 0, 0 }
        slot:SetBackdropBorderColor(c[1], c[2], c[3], c[4])
    end
    local layerName = G.LAYERS[sl] == "" and "alone" or ("with " .. G.LAYERS[sl])
    f.selectedText:SetText(string.format("Selected: %s %s - %s",
        G.GRIPS[sg].label, layerName, actionName(G:GetAction(sg, sl))))

    local perPage = LIST_COLS * LIST_ROWS
    local spells = self.spells or {}
    local first = (self.page - 1) * perPage
    for i, b in ipairs(f.list) do
        local spell = spells[first + i]
        b.spell = spell
        b.icon:SetTexture(spell and spell.icon or nil)
        b:SetShown(spell ~= nil)
    end
    local pages = math.max(1, math.ceil(#spells / perPage))
    f.pageText:SetText(string.format("%d / %d", self.page, pages))
end

function S:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function S:SetShown(shown)
    self:Build()
    if shown then
        self.spells = self:CollectSpells()
        self.page = 1
    end
    self.frame:SetShown(shown)
    self:Refresh()
    if DH.Options and DH.Options.category then DH.Options.Refresh() end
end

DH:On("SPELLS_CHANGED", function()
    if S:IsShown() then
        S.spells = S:CollectSpells()
        S:SetPage(S.page)
    end
end)
