-- DeckHand: grip setup panel.
--
-- Left: a 4 x 4 grid of grip slots (L4/R4/L5/R5 x alone/LT/RT/LT+RT).
-- Right: your spells, macros or bag items (picked with a dropdown). Tap a
-- slot, then tap one to put it there; "Clear" empties the selected slot. Everything works by tapping
-- (touchscreen or trackpad), because Forever's gamepad spellbook doesn't
-- put spells on the cursor for drag and drop. Dragging still works where
-- the cursor can carry a spell (e.g. from macros or bags).

local _, DH = ...
local S = DH:RegisterModule("GripSetup", {})
DH.GripSetup = S

local SLOT = 40
local GAP = 6
local LABEL_W = 36
local HEADER_H = 40
local LIST_COLS, LIST_ROWS = 6, 5
local LIST_ICON = 36
-- The crossbar's square slot art (Blizzard_GamepadActionBars).
local ART = {
    shadow = "gamepad-actionbar-squareslot-dropshadow",
    empty = "gamepad-actionbar-slot-bg-empty",
    border = "gamepad-actionbar-squareslot-border-normal",
    selected = "gamepad-actionbar-squareslot-border-selected",
    mask = "SquareMask",
}

S.selected = { 1, 1 }   -- { grip, layer }
S.page = 1
S.category = "spell"    -- what the list shows: "spell", "macro" or "item"

S.CATEGORIES = {
    { key = "spell", label = "Spells" },
    { key = "macro", label = "Macros" },
    { key = "item", label = "Bag items" },
}

-- --------------------------------------------------------------------------
-- Spell list: castable (non-passive) spells from the player's spellbook
-- --------------------------------------------------------------------------

-- One entry per spell (its highest known rank), with all known ranks
-- kept for the rank picker.
-- Ranks are numbered from their "Rank N" text; when that isn't loaded yet
-- they're numbered in spellbook order (lowest first, like Blizzard's).
function S:CollectSpells()
    local byName, order = {}, {}
    for _, sp in ipairs(DH.Grips:ScanSpellbook()) do
        local entry = byName[sp.name]
        if not entry then
            entry = { name = sp.name, icon = sp.icon, ranks = {} }
            byName[sp.name] = entry
            order[#order + 1] = sp.name
        end
        local dup = false
        for _, r in ipairs(entry.ranks) do dup = dup or r.id == sp.id end
        if not dup then
            entry.ranks[#entry.ranks + 1] = { id = sp.id, rank = sp.rank, icon = sp.icon, seen = #entry.ranks }
        end
    end
    local spells = {}
    for i, name in ipairs(order) do
        local entry = byName[name]
        local allNumbered = true
        for _, r in ipairs(entry.ranks) do allNumbered = allNumbered and r.rank > 0 end
        table.sort(entry.ranks, function(a, b)
            if allNumbered then return a.rank < b.rank end
            return a.seen < b.seen
        end)
        for n, r in ipairs(entry.ranks) do
            if not allNumbered then r.rank = #entry.ranks > 1 and n or 0 end
            r.seen = nil
        end
        local top = entry.ranks[#entry.ranks]
        entry.id, entry.rank, entry.icon = top.id, top.rank, top.icon or entry.icon
        spells[i] = entry
    end
    return spells
end

-- Your macros: account macros, then character macros.
function S:CollectMacros()
    local list = {}
    local numAccount, numChar = GetNumMacros()
    local base = Constants.MacroConsts.MAX_ACCOUNT_MACROS
    local function add(i)
        local name, icon = GetMacroInfo(i)
        if name then list[#list + 1] = { kind = "macro", id = i, name = name, icon = icon } end
    end
    for i = 1, numAccount or 0 do add(i) end
    for i = base + 1, base + (numChar or 0) do add(i) end
    return list
end

-- Items in your bags that do something when used (potions, food, scrolls,
-- hearthstone...), once each.
function S:CollectItems()
    local list, seen = {}, {}
    for bag = Enum.BagIndex.Backpack, Enum.BagIndex.ReagentBag do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and not seen[id] and C_Item.GetItemSpell(id) then
                seen[id] = true
                local info = C_Container.GetContainerItemInfo(bag, slot)
                list[#list + 1] = {
                    kind = "item", id = id,
                    name = C_Item.GetItemNameByID(id) or (info and info.itemName) or ("item " .. id),
                    icon = info and info.iconFileID or C_Item.GetItemIconByID(id),
                }
            end
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

function S:CollectEntries()
    if self.category == "macro" then return self:CollectMacros() end
    if self.category == "item" then return self:CollectItems() end
    return self:CollectSpells()
end

function S:SetCategory(key)
    self.category = key
    self:HideRankPicker()
    self.spells = self:CollectEntries()
    self.page = 1
    self:Refresh()
end

-- --------------------------------------------------------------------------
-- Actions
-- --------------------------------------------------------------------------

function S:Select(grip, layer)
    self.selected = { grip, layer }
    self:Refresh()
end

-- After picking a slot the D-pad moves to the list, and back to the slots
-- once something is put there.
function S:SlotChosen()
    if self.frame then self:FocusPanel(self.frame.listPanel) end
end

function S:Placed()
    if self.frame then self:FocusPanel(self.frame.gridPanel) end
end

-- Tapping a spell: one rank -> assign it; several -> pop out its ranks
-- (tapping it again closes them).
function S:PickSpell(spell, anchor)
    if spell.kind == "macro" or spell.kind == "item" then
        self:HideRankPicker()
        self:AssignOther(spell)
    elseif #(spell.ranks or {}) > 1 then
        if self.pickerSpell == spell then
            self:HideRankPicker()
        else
            self:ShowRankPicker(spell, anchor)
        end
    else
        self:AssignSpell(spell)
    end
end

-- rankID: a specific rank (pinned if it isn't the highest), or nil for
-- "highest, follow new ranks".
function S:AssignSpell(spell, rankID)
    if InCombatLockdown() then
        DH:Print("can't change grips in combat")
        return
    end
    self:HideRankPicker()
    local g, layer = self.selected[1], self.selected[2]
    local id = rankID or spell.id
    local pinned = (rankID ~= nil and rankID ~= spell.id) or nil
    local rank
    for _, r in ipairs(spell.ranks or {}) do
        if r.id == id and r.rank > 0 then rank = r.rank end
    end
    -- The slot stays selected, so "Selected:" shows what you just set.
    DH.Grips:SetAction(g, layer, { kind = "spell", id = id, name = spell.name, rank = rank, pinned = pinned })
    self:Refresh()
    self:Placed()
end

-- Macros and bag items. An item stays bound when you run out; the grip
-- then shows 0 and dims, like an action button.
function S:AssignOther(entry)
    if InCombatLockdown() then
        DH:Print("can't change grips in combat")
        return
    end
    local g, layer = self.selected[1], self.selected[2]
    DH.Grips:SetAction(g, layer, { kind = entry.kind, id = entry.id, name = entry.name, icon = entry.icon })
    self:Refresh()
    self:Placed()
end

-- Pin the selected spell to its current rank (downranking), or let it
-- follow the highest rank again.
function S:TogglePinned()
    local G = DH.Grips
    local g, layer = self.selected[1], self.selected[2]
    local action = G:GetAction(g, layer)
    if not action or action.kind ~= "spell" then return end
    local copy = {
        kind = "spell", id = action.id, name = action.name, rank = action.rank, pinned = not action.pinned or nil,
    }
    G:SetAction(g, layer, copy)
    if not copy.pinned then G:UpgradeRanks() end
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
    S:HideRankPicker()
    if S.pending then
        local entry = S.pending
        S.pending = nil
        S:Select(slot.grip, slot.layer)
        S:AssignOther(entry)
        S:UpdateTitle()
        return
    end
    if not onReceive(slot) then
        S:Select(slot.grip, slot.layer)
        S:SlotChosen()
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

-- A slot in the crossbar's square style: shadow, empty art, masked icon,
-- border (swapped for the "selected" border when chosen).
local function styleSlot(slot, size)
    slot:SetSize(size, size)
    slot.shadow = slot:CreateTexture(nil, "BACKGROUND", nil, -1)
    slot.shadow:SetAtlas(ART.shadow)
    slot.shadow:SetPoint("CENTER")
    slot.shadow:SetSize(size * 1.4, size * 1.4)
    slot.empty = slot:CreateTexture(nil, "BACKGROUND")
    slot.empty:SetAtlas(ART.empty)
    slot.empty:SetAllPoints()
    slot.icon = slot:CreateTexture(nil, "ARTWORK")
    slot.icon:SetAllPoints()
    local mask = slot:CreateMaskTexture()
    mask:SetAtlas(ART.mask)
    mask:SetAllPoints()
    slot.icon:AddMaskTexture(mask)
    slot.border = slot:CreateTexture(nil, "OVERLAY")
    slot.border:SetAtlas(ART.border)
    slot.border:SetPoint("CENTER")
    slot.border:SetSize(size * 1.1, size * 1.1)
end

local function setSlotIcon(slot, icon)
    slot.icon:SetTexture(icon)
    slot.icon:SetShown(icon ~= nil)
    slot.empty:SetShown(icon == nil)
end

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
    local f = CreateFrame("Frame", "DeckHandGripSetup", UIParent, "ButtonFrameTemplate")
    f:SetSize(gridW + listW + 56, math.max(HEADER_H + LIST_ROWS * (LIST_ICON + 4) + 120, 500))
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:Hide()
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
    if f.SetTitle then f:SetTitle("DeckHand") end
    f:HookScript("OnHide", function()
        S:SetNavPanels({})
        S:OnClosed()
    end)

    -- Tabs: Grips | Macros (Blizzard's panel tabs, under the window).
    local pane = CreateFrame("Frame", "DeckHandGripsPane", f)
    pane:SetAllPoints()
    f.gripsPane = pane
    f.Tabs = {}
    for i, text in ipairs({ "Grips", "Macros" }) do
        local tab = CreateFrame("Button", "DeckHandGripSetupTab" .. i, f, "PanelTabButtonTemplate")
        tab:SetID(i)
        tab:SetText(text)
        if i == 1 then
            tab:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 12, 2)
        else
            tab:SetPoint("LEFT", f.Tabs[i - 1], "RIGHT", 4, 0)
        end
        tab:SetScript("OnClick", function(t) S:SelectTab(t:GetID()) end)
        f.Tabs[i] = tab
    end
    PanelTemplates_SetNumTabs(f, #f.Tabs)

    f.title = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.title:SetPoint("TOPLEFT", 16, -34)
    f.title:SetText("Pick a slot, then a spell (D-pad + A, or tap)")

    f.close = button(f, "Done", 80, function() S:SetShown(false) end)
    f.close:SetPoint("BOTTOMRIGHT", -10, 6)

    -- Grid --------------------------------------------------------------------
    local gridTop = -HEADER_H - 46
    for layer, name in ipairs(G.LAYERS) do
        local h = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        h:SetPoint("TOPLEFT", LABEL_W + 16 + (layer - 1) * (SLOT + GAP), gridTop + 16)
        h:SetWidth(SLOT)
        h:SetJustifyH("CENTER")
        h:SetText(name == "" and "Alone" or name)
    end

    f.slots = {}
    for g, grip in ipairs(G.GRIPS) do
        local y = gridTop - (g - 1) * (SLOT + GAP)
        local label = pane:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("TOPLEFT", 16, y - SLOT / 2 + 6)
        label:SetText(grip.label)
        for layer = 1, G.NUM_LAYERS do
            local slot = CreateFrame("Button", string.format("DeckHandGripSetupSlot%d_%d", g, layer), pane)
            styleSlot(slot, SLOT)
            slot:SetPoint("TOPLEFT", LABEL_W + 16 + (layer - 1) * (SLOT + GAP), y)
            slot.grip, slot.layer = g, layer
            slot:RegisterForDrag("LeftButton")
            slot:SetScript("OnReceiveDrag", onReceive)
            slot:SetScript("OnClick", onSlotClick)
            slot:SetScript("OnDragStart", onDragStart)
            slot:SetScript("OnEnter", function(btn)
                DH.Grips.ShowTooltip(btn, DH.Grips:GetAction(btn.grip, btn.layer))
            end)
            slot:SetScript("OnLeave", function(btn) DH.Grips.HideTooltip(btn) end)
            f.slots[#f.slots + 1] = slot
        end
    end

    f.selectedText = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.selectedText:SetPoint("TOPLEFT", 16, gridTop - #G.GRIPS * (SLOT + GAP) - 6)
    f.selectedText:SetWidth(gridW)
    f.selectedText:SetJustifyH("LEFT")

    f.clear = button(pane, "Clear slot", 100, function() S:ClearSelected() end)
    f.clear:SetPoint("TOPLEFT", f.selectedText, "BOTTOMLEFT", 0, -6)

    f.pin = button(pane, "Pin rank", 100, function() S:TogglePinned() end)
    f.pin:SetPoint("LEFT", f.clear, "RIGHT", 8, 0)

    -- Spell list --------------------------------------------------------------
    local listLeft = gridW + 36
    -- Blizzard's own dropdown (gamepad-friendly, like the options menus).
    -- A chooser that looks like Blizzard's dropdown (see Choice.lua).
    -- Top row: category, then the page arrows, so the D-pad reaches one of
    -- them going up from any column (it only moves within 45 degrees).
    f.category = DH.Choice.Create(pane, "DeckHandGripSetupCategory", 116, function(_, root)
        for _, c in ipairs(S.CATEGORIES) do
            root:CreateRadio(c.label,
                function(key) return S.category == key end,
                function(key) S:SetCategory(key) end,
                c.key)
        end
    end)
    f.category:SetPoint("TOPLEFT", listLeft - 2, gridTop + 38)

    f.list = {}
    for i = 1, LIST_COLS * LIST_ROWS do
        local col, row = (i - 1) % LIST_COLS, math.floor((i - 1) / LIST_COLS)
        local b = CreateFrame("Button", "DeckHandGripSetupSpell" .. i, pane)
        styleSlot(b, LIST_ICON)
        b:SetPoint("TOPLEFT", listLeft + col * (LIST_ICON + 4), gridTop - row * (LIST_ICON + 4))
        b:SetScript("OnClick", function(btn)
            if btn.spell then S:PickSpell(btn.spell, btn) end
        end)
        b:SetScript("OnEnter", function(btn)
            local sp = btn.spell
            if not sp then return end
            if sp.kind == "macro" or sp.kind == "item" then
                DH.Grips.ShowTooltip(btn, sp)
                return
            end
            local n = #sp.ranks
            DH.Grips.ShowTooltip(btn, { kind = "spell", id = sp.id },
                n > 1 and (n .. " ranks - tap to choose") or nil)
        end)
        b:SetScript("OnLeave", function(btn) DH.Grips.HideTooltip(btn) end)

        f.list[i] = b
    end

    f.pageText = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.prev = button(pane, "<", 40, function() S:SetPage(S.page - 1) end)
    f.next = button(pane, ">", 40, function() S:SetPage(S.page + 1) end)
    f.prev:SetSize(26, 22)
    f.next:SetSize(26, 22)
    f.prev:SetPoint("TOPLEFT", listLeft + 122, gridTop + 36)
    f.next:SetPoint("TOPLEFT", listLeft + 188, gridTop + 36)
    f.pageText:SetPoint("LEFT", f.prev, "RIGHT", 0, 0)
    f.pageText:SetPoint("RIGHT", f.next, "LEFT", 0, 0)
    f.pageText:SetJustifyH("CENTER")
    f.pageText:SetWordWrap(false)

    -- Two gamepad panels, like bags and the bank: LT / RT switch between
    -- the grip slots and the list (Forever's frame manager does that for
    -- any two windows it knows about).
    local function panel(name, left, right)
        local pn = CreateFrame("Frame", name, pane)
        pn:SetPoint("TOPLEFT", pane, "TOPLEFT", left, 0)
        if right then
            pn:SetPoint("BOTTOMRIGHT", pane, "BOTTOMLEFT", right, 0)
        else
            pn:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT")
        end
        pn.SmartNavigationCloseHandler = function()
            S:SetShown(false)
            return true
        end
        return pn
    end
    f.gridPanel = panel("DeckHandGripsGridPanel", 0, listLeft - 12)
    f.listPanel = panel("DeckHandGripsListPanel", listLeft - 12)
    for _, slot in ipairs(f.slots) do slot:SetParent(f.gridPanel) end
    f.clear:SetParent(f.gridPanel)
    f.pin:SetParent(f.gridPanel)
    for _, w in ipairs({ f.category, f.prev, f.next }) do w:SetParent(f.listPanel) end
    for _, b in ipairs(f.list) do b:SetParent(f.listPanel) end

    self.frame = f
    G.OnSlotsChanged = function() S:Refresh() end
end

-- --------------------------------------------------------------------------
-- Rank flyout: like Blizzard's spell flyouts, the spell's ranks pop out
-- as a row of buttons, highest first. Each has a tooltip saying which rank
-- it is. The highest follows new ranks; a lower one is pinned.
-- --------------------------------------------------------------------------

local MAX_RANKS = 16
local FLYOUT_ICON = 34

function S:BuildRankPicker()
    local f = self.frame
    local p = CreateFrame("Frame", "DeckHandGripRankPicker", f)
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:EnableMouse(true)
    p:Hide()
    p.bg = p:CreateTexture(nil, "BACKGROUND")
    p.bg:SetColorTexture(0, 0, 0, 0.75)
    p.bg:SetAllPoints()
    -- B closes the row (gamepad navigation's close handler).
    p.SmartNavigationCloseHandler = function()
        S:HideRankPicker()
        return true
    end
    p.buttons = {}
    for i = 1, MAX_RANKS do
        local b = CreateFrame("Button", "DeckHandGripRankPickerButton" .. i, p)
        styleSlot(b, FLYOUT_ICON)
        b:SetPoint("LEFT", 6 + (i - 1) * (FLYOUT_ICON + 4), 0)
        b.rankText = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        b.rankText:SetPoint("BOTTOMRIGHT", -2, 2)
        b:SetScript("OnClick", function(btn)
            local spell, onPick = S.pickerSpell, S.rankCallback
            if onPick then
                p:Hide()
                onPick(spell, btn.rank)
            else
                S:AssignSpell(spell, btn.rankID)
            end
        end)
        b:SetScript("OnEnter", function(btn)
            DH.Grips.ShowTooltip(btn, { kind = "spell", id = btn.spellID }, btn.note)
        end)
        b:SetScript("OnLeave", function(btn) DH.Grips.HideTooltip(btn) end)
        b:Hide()
        p.buttons[i] = b
    end
    p:HookScript("OnHide", function(frame)
        S.pickerSpell, S.rankCallback = nil, nil
        S:GamepadPopup(frame, false)
    end)
    f.rankPicker = p
end

-- onPick(spell, rank): for the macro editor's picker; without it the
-- rank goes on the selected grip slot.
function S:ShowRankPicker(spell, anchor, onPick)
    if not self.frame.rankPicker then self:BuildRankPicker() end
    local p = self.frame.rankPicker
    -- Re-open from scratch so gamepad focus moves to the new row.
    if p:IsShown() then p:Hide() end
    self.pickerSpell, self.rankCallback = spell, onPick
    local shown = 0
    for i, b in ipairs(p.buttons) do
        local r = spell.ranks[#spell.ranks - i + 1]   -- highest first
        if r then
            local highest = i == 1
            b.spellID = r.id
            b.rankID = (not highest) and r.id or nil   -- nil: follow new ranks
            b.rank = r.rank
            if onPick then
                b.note = highest and ("Rank " .. r.rank .. " - casts your highest rank")
                    or ("Rank " .. r.rank .. " - always this rank")
            else
                b.note = highest and ("Rank " .. r.rank .. " - follows new ranks")
                    or ("Rank " .. r.rank .. " - pinned, stays on this rank")
            end
            setSlotIcon(b, r.icon or spell.icon)
            b.rankText:SetText(r.rank)
            b:Show()
            shown = shown + 1
        else
            b:Hide()
        end
    end
    p:SetSize(12 + shown * (FLYOUT_ICON + 4) - 4, FLYOUT_ICON + 12)
    p:ClearAllPoints()
    p:SetPoint("LEFT", anchor or self.frame, "RIGHT", 4, 0)
    p:Show()
    self:GamepadPopup(p, true)
end

function S:HideRankPicker()
    if self.frame and self.frame.rankPicker then self.frame.rankPicker:Hide() end
    self.pickerSpell = nil
end

function S:SetPage(page)
    self:HideRankPicker()
    local pages = math.max(1, math.ceil(#(self.spells or {}) / (LIST_COLS * LIST_ROWS)))
    self.page = math.min(math.max(page, 1), pages)
    self:Refresh()
end

local function actionName(action)
    if not action then return "empty" end
    if action.kind == "spell" then
        local name = C_Spell.GetSpellName(action.id) or ("spell " .. action.id)
        local sub = action.rank and ("Rank " .. action.rank)
            or (C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(action.id))
        if sub and sub ~= "" then name = name .. " (" .. sub .. ")" end
        return name
    elseif action.kind == "item" then
        return C_Item.GetItemNameByID(action.id) or action.name or ("item " .. action.id)
    elseif action.kind == "macro" then
        if action.missing then return (action.name or "macro") .. " (deleted)" end
        return (GetMacroInfo(action.id)) or action.name or ("macro " .. action.id)
    end
end
S.ActionName = actionName

function S:Refresh()
    local f = self.frame
    if not f then return end
    local G = DH.Grips
    local sg, sl = self.selected[1], self.selected[2]
    for _, slot in ipairs(f.slots) do
        setSlotIcon(slot, G.IconFor(G:GetAction(slot.grip, slot.layer)))
        local selected = slot.grip == sg and slot.layer == sl
        slot.border:SetAtlas(selected and ART.selected or ART.border)
    end
    local layerName = G.LAYERS[sl] == "" and "alone" or ("with " .. G.LAYERS[sl])
    local action = G:GetAction(sg, sl)
    local note = ""
    if action and action.kind == "spell" then
        note = action.pinned and " - pinned" or " - follows new ranks"
    end
    f.selectedText:SetText(string.format("Selected: %s %s - %s%s",
        G.GRIPS[sg].label, layerName, actionName(action), note))
    -- Ranks are a spell thing: the pin button only shows for spells.
    f.pin:SetText(action and action.pinned and "Unpin rank" or "Pin rank")
    f.pin:SetShown(action ~= nil and action.kind == "spell")

    local perPage = LIST_COLS * LIST_ROWS
    local spells = self.spells or {}
    local first = (self.page - 1) * perPage
    for i, b in ipairs(f.list) do
        local spell = spells[first + i]
        b.spell = spell
        setSlotIcon(b, spell and spell.icon or nil)
        b:SetShown(spell ~= nil)
    end
    local pages = math.max(1, math.ceil(#spells / perPage))
    f.pageText:SetText(string.format("%d/%d", self.page, pages))
end

function S:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function S:SetShown(shown)
    -- Gamepad navigation only takes add-on windows out of combat (Blizzard's
    -- guard blocks it in combat), and grips can't change in combat anyway.
    if InCombatLockdown() then
        if shown then DH:Print("grip setup isn't available in combat") end
        return
    end
    self:Build()
    if shown then
        self.spells = self:CollectEntries()
        self.page = 1
    end
    self.frame:SetShown(shown)
    if shown then self:SelectTab(self.tab or 1) end
    self:Refresh()
    -- The grip tester would sit on top of the panel; hide it meanwhile.
    if DH.GripTester then DH.GripTester:SetSuppressed(shown) end
    if DH.Options and DH.Options.category then DH.Options.Refresh() end
end

-- Hand the panel to Forever's gamepad navigation, like Blizzard's own
-- windows: the D-pad moves between slots and spells, A presses, B closes.
-- Blizzard wraps FrameShown/FrameHidden in a taint barrier for callers
-- like this.
function S:GamepadFocus(frame, shown)
    local manager = GamepadMode and GamepadMode.FrameControlsManager -- dh:forever-only
    if not manager then return end
    if shown then
        manager:FrameShown(frame) -- dh:forever-only
    else
        manager:FrameHidden(frame) -- dh:forever-only
    end
end

-- Panels registered with the frame manager: { [frame] = true }.
S.navPanels = {}

-- list: { { frame, focus }, ... } for the tab that's showing; {} to clear.
function S:SetNavPanels(list)
    local manager = GamepadMode and GamepadMode.FrameControlsManager -- dh:forever-only
    if not manager then return end
    local want = {}
    for _, entry in ipairs(list) do want[entry[1]] = true end
    for frame in pairs(self.navPanels) do
        if not want[frame] then
            manager:FrameHidden(frame) -- dh:forever-only
            self.navPanels[frame] = nil
        end
    end
    for _, entry in ipairs(list) do
        if not self.navPanels[entry[1]] then
            manager:FrameShown(entry[1], false, entry[2]) -- dh:forever-only
            self.navPanels[entry[1]] = true
        end
    end
end

-- Move gamepad focus to one of the registered panels.
function S:FocusPanel(frame)
    local manager = GamepadMode and GamepadMode.FrameControlsManager -- dh:forever-only
    if not manager or not self.navPanels[frame] then return end
    manager:FrameHidden(frame) -- dh:forever-only
    manager:FrameShown(frame, false, true) -- dh:forever-only
end

function S:UpdateNav()
    local f = self.frame
    if not f or not f:IsShown() then return self:SetNavPanels({}) end
    if self.tab == 2 and DH.MacroEditor.frame then
        local e = DH.MacroEditor.frame
        self:SetNavPanels({ { e.left, true }, { e.right, false } })
    else
        self:SetNavPanels({ { f.gridPanel, true }, { f.listPanel, false } })
    end
end

-- The rank row is a popup to gamepad navigation, like Blizzard's menus:
-- the D-pad stays inside it while it's open, and closing it hands focus
-- back to the spell you came from.
function S:GamepadPopup(frame, shown)
    local manager = GamepadMode and GamepadMode.FrameControlsManager -- dh:forever-only
    if not manager then return end
    if shown then
        manager:HandlePopupShown(frame) -- dh:forever-only
    else
        manager:HandlePopupHide(frame) -- dh:forever-only
    end
end

-- Closing with the window's X button.
function S:OnClosed()
    DH.Choice:Close()
    if self.pending then
        self.pending = nil
        self:UpdateTitle()
    end
    if DH.GripTester then DH.GripTester:SetSuppressed(false) end
    if DH.Options and DH.Options.category then DH.Options.Refresh() end
end

-- --------------------------------------------------------------------------
-- Tabs
-- --------------------------------------------------------------------------

S.tab = 1

function S:UpdateTitle()
    local f = self.frame
    if not f then return end
    if self.pending then
        f.title:SetText("Pick a slot for " .. (self.pending.name or "your macro"))
    else
        f.title:SetText("Pick a slot, then a spell (D-pad + A, or tap)")
    end
end

function S:SelectTab(id)
    local f = self.frame
    if not f then return end
    self.tab = id
    PanelTemplates_SetTab(f, id)
    self:HideRankPicker()
    DH.Choice:Close()
    if f.picker then f.picker:Hide() end
    if id == 2 then DH.MacroEditor:Build(f) end
    -- Tabs go with the left panel and Done with the right one, so the D-pad
    -- reaches them in either tab.
    local left = id == 2 and DH.MacroEditor.frame.left or f.gridPanel
    local right = id == 2 and DH.MacroEditor.frame.right or f.listPanel
    for _, tab in ipairs(f.Tabs) do tab:SetParent(left) end
    f.close:SetParent(right)
    self:SetNavPanels({})
    f.gripsPane:SetShown(id == 1)
    DH.MacroEditor:SetShown(id == 2)
    if id == 1 then self:Refresh() end
    self:UpdateNav()
end

-- Open the window on a tab (from the settings page or /dh macros).
function S:ShowTab(id)
    self.tab = id
    if self:IsShown() then self:SelectTab(id) else self:SetShown(true) end
end

-- From the macro editor: show the Grips tab with this ready to place.
function S:OfferEntry(entry)
    self.pending = entry
    self:SelectTab(1)
    self:UpdateTitle()
end

-- --------------------------------------------------------------------------
-- Picker popup (spells or bag items) for the macro editor
-- --------------------------------------------------------------------------

local PICK_COLS, PICK_ROWS = 6, 4

function S:BuildPicker()
    local f = self.frame
    local p = CreateFrame("Frame", "DeckHandPicker", f, "DefaultPanelFlatTemplate")
    p:SetSize(PICK_COLS * (LIST_ICON + 4) + 28, PICK_ROWS * (LIST_ICON + 4) + 84)
    p:SetPoint("CENTER", f, "CENTER", 0, 20)
    p:SetFrameStrata("FULLSCREEN")
    p:EnableMouse(true)
    p:Hide()
    p:SetTitle("Choose")
    p.category = DH.Choice.Create(p, "DeckHandPickerCategory", 116, function(_, root)
        for _, c in ipairs({ { key = "spell", label = "Spells" }, { key = "item", label = "Bag items" } }) do
            root:CreateRadio(c.label, function(k) return p.kind == k end, function(k) S:PickerList(k) end, c.key)
        end
    end)
    p.category:SetPoint("TOPLEFT", 12, -28)
    p.SmartNavigationCloseHandler = function()
        p:Hide()
        return true
    end
    p.buttons = {}
    for i = 1, PICK_COLS * PICK_ROWS do
        local col, row = (i - 1) % PICK_COLS, math.floor((i - 1) / PICK_COLS)
        local b = CreateFrame("Button", "DeckHandPickerEntry" .. i, p)
        styleSlot(b, LIST_ICON)
        b:SetPoint("TOPLEFT", 14 + col * (LIST_ICON + 4), -72 - row * (LIST_ICON + 4))
        b:SetScript("OnClick", function(btn) S:PickerChoose(btn) end)
        b:SetScript("OnEnter", function(btn)
            if btn.entry then DH.Grips.ShowTooltip(btn, btn.entry.kind == "item" and btn.entry
                or { kind = "spell", id = btn.entry.id }) end
        end)
        b:SetScript("OnLeave", function(btn) DH.Grips.HideTooltip(btn) end)
        p.buttons[i] = b
    end
    p.prev = button(p, "<", 26, function() S:PickerPage(-1) end)
    p.prev:SetPoint("TOPLEFT", 14 + 122, -30)
    p.next = button(p, ">", 26, function() S:PickerPage(1) end)
    p.next:SetPoint("TOPLEFT", 14 + 188, -30)
    p.pageText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.pageText:SetPoint("LEFT", p.prev, "RIGHT", 0, 0)
    p.pageText:SetPoint("RIGHT", p.next, "LEFT", 0, 0)
    p.pageText:SetJustifyH("CENTER")
    p.pageText:SetWordWrap(false)
    p.cancel = button(p, "Cancel", 80, function() p:Hide() end)
    p.cancel:SetPoint("BOTTOMRIGHT", -12, 10)
    p:HookScript("OnShow", function(frame) S:GamepadPopup(frame, true) end)
    p:HookScript("OnHide", function(frame)
        S:HideRankPicker()
        S:GamepadPopup(frame, false)
    end)
    f.picker = p
end

function S:ShowPicker(onPick)
    if not self.frame.picker then self:BuildPicker() end
    local p = self.frame.picker
    p.onPick = onPick
    p:Show()
    self:PickerList(p.kind or "spell")
end

function S:PickerList(kind)
    local p = self.frame.picker
    p.kind = kind
    p.entries = kind == "item" and self:CollectItems() or self:CollectSpells()
    p.page = 1
    p.category:GenerateMenu()
    self:PickerPage(0)
end

function S:PickerPage(delta)
    local p = self.frame.picker
    local per = PICK_COLS * PICK_ROWS
    local pages = math.max(1, math.ceil(#p.entries / per))
    p.page = math.max(1, math.min(pages, p.page + delta))
    self:HideRankPicker()
    for i, b in ipairs(p.buttons) do
        local entry = p.entries[(p.page - 1) * per + i]
        b.entry = entry
        setSlotIcon(b, entry and entry.icon or nil)
        b:SetShown(entry ~= nil)
    end
    p.pageText:SetText(string.format("%d/%d", p.page, pages))
end

function S:PickerChoose(btn)
    local p, entry = self.frame.picker, btn.entry
    if not entry then return end
    local function done(chosen, rank)
        p:Hide()
        if p.onPick then p.onPick(chosen, rank) end
    end
    if entry.ranks and #entry.ranks > 1 then
        self:ShowRankPicker(entry, btn, done)
    else
        done(entry, entry.rank)
    end
end

-- Close the window just before combat locks things down, so it hands
-- gamepad focus back while that's still allowed.
DH:On("PLAYER_REGEN_DISABLED", function()
    if S:IsShown() then S:SetShown(false) end
end)

local function relist(category)
    return function()
        if S:IsShown() and S.category == category then
            S.spells = S:CollectEntries()
            S:SetPage(S.page)
        end
    end
end
DH:On("SPELLS_CHANGED", relist("spell"))
DH:On("UPDATE_MACROS", relist("macro"))
DH:On("BAG_UPDATE_DELAYED", relist("item"))
