-- Boilerdeck: back grip buttons with trigger layers.
--
-- Steam Input sends a keyboard key for each Steam Deck back grip (Boilerdeck's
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

-- Same size and art as the crossbar's square (D-pad) buttons
-- (Blizzard_GamepadActionBars: square style, expanded size 40).
local BUTTON_SIZE = 40
local ROW_GAP = 8
local ART = {
    shadow = "gamepad-actionbar-squareslot-dropshadow",
    empty = "gamepad-actionbar-slot-bg-empty",
    border = "gamepad-actionbar-squareslot-border-normal",
    pushed = "gamepad-actionbar-squareslot-border-pressed",
    mask = "SquareMask",
}
local pending = false

-- --------------------------------------------------------------------------
-- Saved actions, per character: DH.charDB.slots[grip][layer] = { kind, id }
-- --------------------------------------------------------------------------

local applyLayer   -- defined with the secure buttons below

local function slots(g)
    local db = DH.charDB.slots
    db[g] = db[g] or {}
    return db[g]
end

function G:GetAction(g, layer)
    return slots(g)[layer]
end

-- The spell a slot casts right now. The game can replace a spell while
-- something is active (C_Spell.GetOverrideSpell), e.g. Stealth turning into
-- its cancel while stealthed; the crossbar's action slots follow that, but a
-- secure "spell" button casts exactly the ID it's given (SecureTemplates:
-- CastSpellByID), so grips follow it themselves. A pinned lower rank isn't
-- "overridden" to another rank of the same spell.
local function effectiveSpell(action)
    local ok, over = pcall(C_Spell.GetOverrideSpell, action.id)
    if not ok or type(over) ~= "number" or over == action.id or over == 0 then return action.id end
    if issecretvalue ~= nil and issecretvalue(over) then return action.id end
    if action.pinned and C_Spell.GetSpellName(over) == (action.name or C_Spell.GetSpellName(action.id)) then
        return action.id
    end
    return over
end
G.EffectiveSpell = effectiveSpell

local function iconFor(action)
    if not action then return nil end
    if action.kind == "spell" then
        return C_Spell.GetSpellTexture(effectiveSpell(action))
    elseif action.kind == "item" then
        -- The saved icon covers items not cached yet (e.g. none left).
        return C_Item.GetItemIconByID(action.id) or action.icon
    elseif action.kind == "macro" then
        if action.missing then return action.icon end
        local _, icon = GetMacroInfo(action.id)
        return icon or action.icon
    end
end
G.IconFor = iconFor

-- Tooltip for an action (spell, item or macro), with optional extra lines.
function G.ShowTooltip(owner, action, ...)
    if not action then return end
    G.tooltipOwner = owner
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if action.kind == "spell" then
        GameTooltip:SetSpellByID(effectiveSpell(action))
    elseif action.kind == "item" then
        GameTooltip:SetItemByID(action.id)
    else
        local name, _, body = GetMacroInfo(action.id)
        GameTooltip:SetText(name or action.name or "Macro")
        if body and body ~= "" then GameTooltip:AddLine(body, 1, 1, 1, true) end
    end
    for i = 1, select("#", ...) do
        local line = select(i, ...)
        if line then GameTooltip:AddLine(line, 0.53, 0.81, 0.98) end
    end
    GameTooltip:Show()
end

function G.HideTooltip(owner)
    if G.tooltipOwner == owner then
        G.tooltipOwner = nil
        GameTooltip:Hide()
    end
end

function G:CursorAction()
    local kind, a, _, d = GetCursorInfo()
    if kind == "spell" then
        return d and { kind = "spell", id = d } or nil   -- "spell", index, book, spellID
    elseif kind == "item" then
        return { kind = "item", id = a }
    elseif kind == "macro" then
        return { kind = "macro", id = a, name = (GetMacroInfo(a)) }
    end
end

-- Macros are stored by index, and indexes shift when macros are created or
-- deleted. Each macro slot keeps its name; find it again by name if the
-- index now holds something else.
local function findMacro(name)
    local numAccount, numChar = GetNumMacros()
    for i = 1, numAccount or 0 do
        if GetMacroInfo(i) == name then return i end
    end
    local base = Constants.MacroConsts.MAX_ACCOUNT_MACROS
    for i = base + 1, base + (numChar or 0) do
        if GetMacroInfo(i) == name then return i end
    end
end

-- A deleted macro leaves the slot bound but inactive (shown dimmed), so
-- the grip never fires whatever macro now sits at the old index.
local function resolveMacro(action)
    if not (action and action.kind == "macro" and action.name) then return end
    if GetMacroInfo(action.id) == action.name then
        action.missing = nil
        return
    end
    local index = findMacro(action.name)
    if index then action.id = index end
    action.missing = (index == nil) or nil
end
G.ResolveMacro = resolveMacro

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
-- Spell ranks (WoW Forever)
--
-- Every rank is its own spell, and the game doesn't swap new ranks onto
-- bars for mana users. Grip spells therefore follow the highest rank you
-- know, unless a slot is pinned to a rank (for downranking).
-- --------------------------------------------------------------------------

local function rankOf(id, subName)
    local text = subName
    if not text or text == "" then
        text = C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(id) or ""
    end
    return tonumber((text or ""):match("%d+")) or 0
end

-- The ranks a spellbook slot stands for. The API docs call actionID "a base
-- spellID" and spellID "the overriding spellID if spell is overriden". For
-- ranked spells either one can be the slot's own rank: a lower rank's
-- spellID can point at a higher rank, and several ranks can share one base
-- actionID (then only spellID tells them apart, and the rank row lost every
-- rank but one). So both are kept when spellID is another rank of the same
-- spell (same name, its own "Rank N" text); the list drops repeats.
local function slotRanks(item)
    local base = item.actionID or item.spellID
    local other = item.spellID
    if other and other ~= base and not (issecretvalue ~= nil and issecretvalue(other))
        and C_Spell.GetSpellName(other) == item.name and rankOf(other) > 0 then
        -- Two spells: the slot's "Rank N" text can belong to either one.
        return {
            { id = base, name = item.name, icon = item.iconID, rank = rankOf(base) },
            { id = other, name = item.name, icon = C_Spell.GetSpellTexture(other) or item.iconID,
                rank = rankOf(other) },
        }
    end
    return { { id = base, name = item.name, icon = item.iconID, rank = rankOf(base, item.subName) } }
end

-- All castable spells in the spellbook, every known rank, with flyouts
-- (spells that pop out, e.g. portals) expanded: { id, name, icon, rank }.
-- The spellbook API lists lower ranks too; Blizzard's spellbook only hides
-- them for display.
function G:ScanSpellbook()
    local spells, seen = {}, {}
    local function add(sp)
        if seen[sp.id] then return end
        seen[sp.id] = true
        spells[#spells + 1] = sp
    end
    local book = C_SpellBook
    if not book or not book.GetNumSpellBookSkillLines then return spells end
    local bank = Enum.SpellBookSpellBank.Player
    local types = Enum.SpellBookItemType
    for line = 1, book.GetNumSpellBookSkillLines() do
        local info = book.GetSpellBookSkillLineInfo(line)
        if info and not info.shouldHide and not info.offSpecID then
            for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local item = book.GetSpellBookItemInfo(i, bank)
                if item and item.itemType == types.Spell and not item.isPassive and not item.isOffSpec then
                    for _, sp in ipairs(slotRanks(item)) do add(sp) end
                elseif item and item.itemType == types.Flyout and C_Flyout and not item.isOffSpec then
                    local flyout = C_Flyout.GetFlyoutInfo(item.actionID)
                    for slot = 1, (flyout and flyout.numSlots or 0) do
                        local si = C_Flyout.GetFlyoutSlotInfo(item.actionID, slot)
                        if si and si.isKnown then
                            local id = si.spellID
                            if si.overrideSpellID and si.overrideSpellID ~= 0 then id = si.overrideSpellID end
                            add({
                                id = id,
                                name = si.name or C_Spell.GetSpellName(id),
                                icon = C_Spell.GetSpellTexture(id),
                                rank = rankOf(id),
                            })
                        end
                    end
                end
            end
        end
    end
    -- "Rank N" text can be missing until the spell's data loads (often at
    -- login). Then number a spell's ranks in spellbook order, which is
    -- lowest first, so rank 0 never makes a low rank look like the highest.
    local byName = {}
    for i, sp in ipairs(spells) do
        sp.order = i
        byName[sp.name] = byName[sp.name] or {}
        table.insert(byName[sp.name], sp)
    end
    for _, list in pairs(byName) do
        local missing = false
        for _, sp in ipairs(list) do missing = missing or sp.rank == 0 end
        if missing and #list > 1 then
            for n, sp in ipairs(list) do sp.rank = n end
        end
    end
    return spells
end

-- The highest known rank of the spell with this name, or nil.
function G:HighestRank(name, spells)
    local best
    for _, sp in ipairs(spells or self:ScanSpellbook()) do
        if sp.name == name and (not best or sp.rank > best.rank) then
            best = sp
        end
    end
    return best
end

-- After learning spells: move "highest rank" grip spells to the new rank.
function G:UpgradeRanks()
    if not self.buttons or InCombatLockdown() then
        self.ranksPending = true
        return
    end
    self.ranksPending = nil
    local spells = self:ScanSpellbook()
    local byID = {}
    for _, sp in ipairs(spells) do byID[sp.id] = sp end
    for g = 1, #G.GRIPS do
        for layer = 1, G.NUM_LAYERS do
            local action = slots(g)[layer]
            if action and action.kind == "spell" and not action.pinned then
                local name = action.name or C_Spell.GetSpellName(action.id)
                local best = name and self:HighestRank(name, spells)
                local current = byID[action.id]
                -- Only ever move up: never onto a rank that isn't higher.
                if best and best.id ~= action.id and (not current or best.order > current.order) then
                    -- A new rank is still the same spell: keep what was
                    -- learned about it (stealth).
                    slots(g)[layer] = { kind = "spell", id = best.id, name = name, rank = best.rank,
                        stealth = action.stealth }
                    applyLayer(self.buttons[g], layer, slots(g)[layer])
                    local where = G.GRIPS[g].label .. (G.LAYERS[layer] ~= "" and (" " .. G.LAYERS[layer]) or "")
                    DH:Print("%s: %s upgraded to rank %d", where, name, best.rank)
                end
            end
        end
    end
    self:UpdateIcons()
    if self.OnSlotsChanged then self:OnSlotsChanged() end
end

-- --------------------------------------------------------------------------
-- Secure buttons
-- --------------------------------------------------------------------------

-- Runs in the secure environment before each click: pick the layer from the
-- triggers and copy that layer's action onto the button's normal attributes.
-- The grip's secure pre-click snippet.
--
-- Blizzard compiles snippets with BuildRestrictedClosure
-- (Blizzard_RestrictedAddOnEnvironment/RestrictedExecution.lua), which
-- rejects the whole snippet if its text contains the word "function" or a
-- curly brace anywhere, comments included. So comments about it live here,
-- outside the snippet.
--
-- Stealth: a stealth spell pressed while stealthed cancels it, like the
-- crossbar. IsStealthed is in the restricted environment's list of macro
-- condition helpers (RestrictedEnvironment.lua, it backs [stealth]), and
-- the "cancelaura" action with a spell name is SecureTemplates'
-- CancelSpellByName, the same call /cancelaura makes.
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
    local spell = kind == "spell" and self:GetAttribute("dh-value" .. layer) or nil
    local cancel = self:GetAttribute("dh-cancel" .. layer)
    if kind == "spell" and cancel and IsStealthed() then
        kind, spell = "cancelaura", cancel
    end
    self:SetAttribute("type", kind)
    self:SetAttribute("spell", spell)
    self:SetAttribute("item", kind == "item" and self:GetAttribute("dh-value" .. layer) or nil)
    self:SetAttribute("macro", kind == "macro" and self:GetAttribute("dh-value" .. layer) or nil)
]]

applyLayer = function(button, layer, action)
    -- Secure attributes can only change out of combat.
    if InCombatLockdown() then return false end
    if not action or action.missing then
        button:SetAttribute("dh-type" .. layer, nil)
        button:SetAttribute("dh-value" .. layer, nil)
        button:SetAttribute("dh-cancel" .. layer, nil)
    elseif action.kind == "item" then
        button:SetAttribute("dh-cancel" .. layer, nil)
        button:SetAttribute("dh-type" .. layer, "item")
        button:SetAttribute("dh-value" .. layer, "item:" .. action.id)
    elseif action.kind == "spell" then
        local id = effectiveSpell(action)
        button:SetAttribute("dh-type" .. layer, "spell")
        button:SetAttribute("dh-value" .. layer, id)
        button:SetAttribute("dh-cancel" .. layer,
            action.stealth and (action.name or C_Spell.GetSpellName(action.id)) or nil)
        button.applied = button.applied or {}
        button.applied[layer] = id
    else
        button:SetAttribute("dh-cancel" .. layer, nil)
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
    local button = CreateFrame("Button", "BoilerdeckGrip" .. g, UIParent, "SecureActionButtonTemplate")
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetAttribute("useOnKeyDown", true)
    button.grip = g

    -- Square crossbar look: shadow, empty-slot art, masked icon, border.
    button.shadow = button:CreateTexture(nil, "BACKGROUND", nil, -1)
    button.shadow:SetAtlas(ART.shadow)
    button.shadow:SetPoint("CENTER")
    button.shadow:SetSize(BUTTON_SIZE * 1.4, BUTTON_SIZE * 1.4)

    -- Empty look: a dark filled square with the grip name in the middle.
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

    -- Item count (consumables), bottom right like action buttons.
    button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    button.count:SetPoint("BOTTOMRIGHT", -2, 2)
    button.count:SetJustifyH("RIGHT")

    -- The border is the button's own normal / pushed texture, as on the
    -- crossbar (GamepadActionBarButtonMixin:SetShapeToSquare): while the
    -- button is PUSHED the game swaps the normal border for the pressed
    -- one. It sits a little outside the icon so no icon edge shows.
    button:SetNormalAtlas(ART.border)
    button:SetPushedAtlas(ART.pushed)
    for _, tex in ipairs({ button:GetNormalTexture(), button:GetPushedTexture() }) do
        tex:ClearAllPoints()
        tex:SetPoint("CENTER")
        tex:SetSize(BUTTON_SIZE * 1.1, BUTTON_SIZE * 1.1)
        tex:SetDrawLayer("OVERLAY")
    end
    button.border = button:GetNormalTexture()

    -- Action button feedback, with the crossbar's square art:
    -- "checked" while the spell is active (a toggle, auto attack, a form),
    button.checked = button:CreateTexture(nil, "OVERLAY", nil, 1)
    button.checked:SetAtlas("gamepad-actionbar-squareslot-border-selected")
    button.checked:SetPoint("CENTER")
    button.checked:SetSize(BUTTON_SIZE * 1.1, BUTTON_SIZE * 1.1)
    button.checked:Hide()
    -- a green frame while the item is equipped (like action buttons),
    button.equipped = button:CreateTexture(nil, "OVERLAY", nil, 2)
    button.equipped:SetAtlas("UI-HUD-ActionBar-IconFrame-Border")
    button.equipped:SetAllPoints()
    button.equipped:SetVertexColor(0, 1, 0, 0.35)
    button.equipped:Hide()
    -- and Blizzard's proc glow when the spell lights up. Boilerdeck's own
    -- instance of the template, not Blizzard's shared alert manager.
    local okAlert, alert = pcall(CreateFrame, "Frame", nil, button, "ActionButtonSpellAlertTemplate")
    if okAlert and alert then
        alert:SetSize(BUTTON_SIZE * 1.4, BUTTON_SIZE * 1.4)
        alert:SetPoint("CENTER")
        alert:Hide()
        button.procGlow = alert
    end

    -- Button prompt badge (like the Y/B/A glyphs on the crossbar): a dark
    -- circle with a round rim and the grip's name. Blizzard has no glyph art
    -- for back grips, so it's built from its circle mask and slot rim.
    local badge = CreateFrame("Frame", nil, button)
    badge:SetSize(20, 20)
    badge:SetPoint("CENTER", button, "TOPRIGHT", -3, -3)
    badge:SetFrameLevel(button:GetFrameLevel() + 5)
    badge.bg = badge:CreateTexture(nil, "BACKGROUND")
    badge.bg:SetColorTexture(0.12, 0.12, 0.14, 0.95)
    badge.bg:SetAllPoints()
    local badgeMask = badge:CreateMaskTexture()
    badgeMask:SetAtlas("CircleMask")
    badgeMask:SetAllPoints(badge.bg)
    badge.bg:AddMaskTexture(badgeMask)
    badge.rim = badge:CreateTexture(nil, "ARTWORK")
    badge.rim:SetAtlas("gamepad-actionbar-circleslot-border-normal")
    badge.rim:SetPoint("CENTER")
    badge.rim:SetSize(24, 24)
    badge.text = badge:CreateFontString(nil, "OVERLAY", "SystemFont_Tiny")
    badge.text:SetPoint("CENTER", 0, 0)
    badge.text:SetText(grip.label)
    button.badge = badge

    SecureHandlerWrapScript(button, "OnClick", G.header, PRE_CLICK)
    if DH.Cooldowns then DH.Cooldowns:Attach(button) end
    if DH.CastAnim then DH.CastAnim:Attach(button) end

    -- Tooltip for whatever the triggers you hold point at (mouse hover).
    button:HookScript("OnEnter", function(self) G:ShowGripTooltip(self) end)
    button:HookScript("OnLeave", function(self) G.HideTooltip(self) end)

    -- Key bindings don't change a button's look by themselves: the crossbar
    -- sets PUSHED on press and NORMAL on release
    -- (GamepadMainActionBarFrameMixin:PressActionButton). A grip's binding
    -- clicks once on press and once on release, so do the same from the
    -- click's "down". Display only; SetButtonState isn't protected.
    button:HookScript("PreClick", function(self, _, down)
        if down == true then
            self:SetButtonState("PUSHED")
        elseif down == false then
            self:SetButtonState("NORMAL")
        end
    end)
    button:HookScript("OnHide", function(self) self:SetButtonState("NORMAL") end)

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

-- Follow the crossbar's "show button prompts" option (Edit Mode). It lives
-- on the crossbar frame; Boilerdeck only reads it.
function G:PromptsShown()
    local bar = _G.GamepadMainActionBarFrame
    if bar and bar.showButtonIcons ~= nil then
        return bar.showButtonIcons and true or false
    end
    return true
end

function G:UpdatePrompts()
    local shown = self:PromptsShown()
    self.promptsShown = shown
    for _, button in ipairs(self.buttons or {}) do
        button.badge:SetShown(shown)
    end
end

function G:ShowGripTooltip(button)
    local action = slots(button.grip)[self:CurrentLayer()]
    if action then
        G.ShowTooltip(button, action)
    else
        G.HideTooltip(button)
    end
end

function G:UpdateIcons()
    if not self.buttons then return end
    local layer = self:CurrentLayer()
    self.shownLayer = layer
    if DH.CastAnim then DH.CastAnim:SyncLayer(layer) end
    for g, button in ipairs(self.buttons) do
        local action = slots(g)[layer]
        local icon = iconFor(action)
        button.icon:SetTexture(icon)
        button.icon:SetShown(icon ~= nil)
        button.empty:SetShown(icon == nil)
        if G.tooltipOwner == button then self:ShowGripTooltip(button) end
        if DH.Cooldowns then DH.Cooldowns:Update(button, action) end
        self:UpdateState(button, action)
    end
end

local function plain(v)
    return not (issecretvalue ~= nil and issecretvalue(v))
end

-- Count and usable tint, the way action buttons do it: consumables show
-- how many you have (0 included), unusable actions dim, and spells you
-- lack the mana for turn blue.
-- count text, usable, no mana
local function stateOf(action)
    local count, usable, noMana = "", true, false
    if action.kind == "item" then
        if C_Item.IsConsumableItem(action.id) then
            local n = C_Item.GetItemCount(action.id, false, true)
            if plain(n) then count = tostring(n) end
        end
        local u, m = C_Item.IsUsableItem(action.id)
        if plain(u) then usable, noMana = u, m and true or false end
    elseif action.kind == "spell" then
        local id = effectiveSpell(action)
        local u, m = C_Spell.IsSpellUsable(id)
        if plain(u) then usable, noMana = u, m and true or false end
        -- Charges, like action buttons (maxCharges is never secret).
        local charges = C_Spell.GetSpellCharges(id)
        if charges and charges.maxCharges > 1 and plain(charges.currentCharges) then
            count = tostring(charges.currentCharges)
        end
    elseif action.kind == "macro" and action.missing then
        usable = false
    end
    return count, usable, noMana
end

function G:UpdateState(button, action)
    local count, usable, noMana = "", true, false
    if action then
        local ok, c, u, m = pcall(stateOf, action)
        if ok then count, usable, noMana = c, u, m end
    end
    button.count:SetText(count)
    self:UpdateRange(button, action)
    self:UpdateFeedback(button, action)
    if usable then
        button.icon:SetVertexColor(1, 1, 1)
    elseif noMana then
        button.icon:SetVertexColor(0.5, 0.5, 1)
    else
        button.icon:SetVertexColor(0.4, 0.4, 0.4)
    end
end

-- Checked / equipped / proc glow, as action buttons show them.
local function feedbackOf(action)
    if action.kind == "spell" then
        local id = effectiveSpell(action)
        local active = C_Spell.IsCurrentSpell(id) or C_Spell.IsAutoRepeatSpell(id)
        local glow = C_SpellActivationOverlay.IsSpellOverlayed(id)
        return plain(active) and active or false, false, plain(glow) and glow or false
    elseif action.kind == "item" then
        local active = C_Item.IsCurrentItem(action.id)
        local equipped = C_Item.IsEquippedItem(action.id)
        return plain(active) and active or false, plain(equipped) and equipped or false, false
    end
    return false, false, false
end

function G:UpdateFeedback(button, action)
    local active, equipped, glow = false, false, false
    if action then
        local ok, a, e, gl = pcall(feedbackOf, action)
        if ok then active, equipped, glow = a, e, gl end
    end
    button.checked:SetShown(active and true or false)
    button.equipped:SetShown(equipped and true or false)
    local alert = button.procGlow
    if alert and glow and not alert:IsShown() then
        alert:Show()
        alert.ProcStartAnim:Play()
    elseif alert and not glow and alert:IsShown() then
        alert.ProcStartAnim:Stop()
        alert.ProcLoop:Stop()
        alert:Hide()
    end
end

-- Overrides changed (stealth, forms, talents...): point the grips at the
-- spell the game would cast now. Out of combat only; in combat the change
-- waits for combat to end.
function G:RefreshOverrides()
    if not self.buttons then return end
    for g, button in ipairs(self.buttons) do
        for layer = 1, G.NUM_LAYERS do
            local action = slots(g)[layer]
            if action and action.kind == "spell" then
                local id = effectiveSpell(action)
                if (button.applied or {})[layer] ~= id then
                    if InCombatLockdown() then
                        pending = true
                    else
                        applyLayer(button, layer, action)
                    end
                end
            end
        end
    end
    self:UpdateIcons()
end

-- Which grip spells are stealth spells. The game doesn't say which spell
-- put you in stealth, so Boilerdeck notices: a grip spell whose aura
-- (C_UnitAuras.GetPlayerAuraBySpellID) appears as you enter stealth
-- (IsStealthed / UPDATE_STEALTH) is one, e.g. Stealth, Prowl, Shadowmeld.
-- Remembered per slot, so it works from then on, also in combat.
local aurasBefore, knowBefore = {}, false

local function hasAura(id)
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
    return ok and plain(aura) and aura ~= nil
end

local function eachGripSpell(fn)
    for g = 1, #G.GRIPS do
        for layer = 1, G.NUM_LAYERS do
            local action = slots(g)[layer]
            if action and action.kind == "spell" and not action.missing then fn(action, g, layer) end
        end
    end
end

function G:WatchStealth()
    if not self.buttons then return end
    if not IsStealthed() then
        wipe(aurasBefore)
        eachGripSpell(function(action)
            if hasAura(action.id) then aurasBefore[action.id] = true end
        end)
        knowBefore = true
        return
    end
    if not knowBefore then return end
    eachGripSpell(function(action, g, layer)
        if not action.stealth and not aurasBefore[action.id]
            and (hasAura(action.id) or hasAura(effectiveSpell(action))) then
            action.stealth = true
            -- Just this slot's attributes: a full Refresh would also redo
            -- the key bindings while the grip that cast Stealth is still
            -- held, and its release would be lost.
            if InCombatLockdown() then
                pending = true
            else
                applyLayer(self.buttons[g], layer, action)
            end
        end
    end)
    knowBefore = false
end

-- Range, the way the crossbar shows it on its A/B/X/Y glyphs: bright
-- ("pressable") when the action checks range and your target is in range,
-- greyed ("disabled") when out of range or there's nothing to check.
local function rangeOf(action)
    if action.kind == "spell" then
        return C_Spell.IsSpellInRange(effectiveSpell(action), "target")
    elseif action.kind == "item" then
        return C_Item.IsItemInRange(action.id, "target")
    elseif action.kind == "macro" and not action.missing then
        local spellID = GetMacroSpell(action.id)
        return spellID and C_Spell.IsSpellInRange(spellID, "target")
    end
end

function G:InRange(action)
    -- No target: nothing to check (greyed, like the crossbar).
    if not action or not UnitExists("target") then return nil end
    local ok, result = pcall(rangeOf, action)
    if ok and plain(result) then return result end
    return nil
end

function G:UpdateRange(button, action)
    local pressable = self:InRange(action) == true
    if button.pressable == pressable then return end
    button.pressable = pressable
    local badge = button.badge
    if pressable then
        badge.text:SetTextColor(1, 1, 1)
        badge.rim:SetDesaturated(false)
        badge.rim:SetAlpha(1)
    else
        badge.text:SetTextColor(0.55, 0.55, 0.55)
        badge.rim:SetDesaturated(true)
        badge.rim:SetAlpha(0.6)
    end
end

function G:UpdateAllRanges(layer)
    if not self.buttons then return end
    layer = layer or self:CurrentLayer()
    for g, button in ipairs(self.buttons) do
        self:UpdateRange(button, slots(g)[layer])
    end
end

function G:UpdateAllStates()
    if not self.buttons then return end
    local layer = self:CurrentLayer()
    for g, button in ipairs(self.buttons) do
        self:UpdateState(button, slots(g)[layer])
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
local BAR_HALF_WIDTH = 162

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
            resolveMacro(slots(g)[layer])
            applyLayer(button, layer, slots(g)[layer])
        end
        position(button, g)
        button:SetShown(DH.db.grips.enabled)
        if DH.db.grips.enabled then
            SetOverrideBindingClick(self.header, true, G.GRIPS[g].key, button:GetName(), "LeftButton")
        end
    end
    self:UpdateIcons()
    self:UpdatePrompts()
end

function G:SetEnabled(enabled)
    DH.db.grips.enabled = enabled and true or false
    self:Refresh()
end

function G:OnLogin()
    -- Secure buttons can't be set up in combat (e.g. a reconnect or /reload
    -- mid-fight); build them as soon as combat ends.
    if InCombatLockdown() then
        self.buildPending = true
        return
    end
    self.buildPending = nil
    self.header = CreateFrame("Frame", "BoilerdeckGripHeader", UIParent, "SecureHandlerBaseTemplate")
    self.ltIndex = triggerIndex("PADLTRIGGER")
    self.rtIndex = triggerIndex("PADRTRIGGER")
    self.buttons = {}
    for g = 1, #G.GRIPS do
        self.buttons[g] = createButton(g)
    end

    -- Keep icons in step with the triggers; cheap, display only.
    local elapsed, rangeElapsed = 0, 0
    self.poll = CreateFrame("Frame")
    self.poll:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        rangeElapsed = rangeElapsed + dt
        if elapsed < 0.05 then return end
        elapsed = 0
        -- Nothing to keep up to date while the grips are off or hidden
        -- (e.g. the crossbar is hidden in a vehicle or cinematic).
        if not DH.db.grips.enabled or not G.buttons[1]:IsVisible() then return end
        local layer = G:CurrentLayer()
        -- Range changes as you or your target move: check 5 times a second.
        if rangeElapsed >= 0.2 then
            rangeElapsed = 0
            G:UpdateAllRanges(layer)
        end
        if layer ~= G.shownLayer then G:UpdateIcons() end
        if G:PromptsShown() ~= G.promptsShown then G:UpdatePrompts() end
    end)

    self:Refresh()
    -- Catch up on ranks learned while Boilerdeck was off or before login.
    self:UpgradeRanks()
end

DH:On("PLAYER_REGEN_ENABLED", function()
    if G.buildPending then G:OnLogin() return end
    if pending then G:Refresh() end
    if G.ranksPending then G:UpgradeRanks() end
end)

-- Fires when you learn a spell (e.g. a new rank at the trainer), but also
-- in bursts (login, shapeshifts, zoning): scan once per burst.
local upgradeQueued = false
DH:On("SPELLS_CHANGED", function()
    if upgradeQueued then return end
    upgradeQueued = true
    C_Timer.After(0.5, function()
        upgradeQueued = false
        G:UpgradeRanks()
    end)
end)

-- Counts and usability change with bags, mana, targets...
local function updateStates() G:UpdateAllStates() end
DH:On("BAG_UPDATE_DELAYED", updateStates)
DH:On("SPELL_UPDATE_USABLE", updateStates)
DH:On("ACTIONBAR_UPDATE_USABLE", updateStates)
DH:On("PLAYER_TARGET_CHANGED", function() G:UpdateAllRanges() end)

-- The events action buttons use for these (ActionButton.lua).
-- Player auras change often in combat: look once per frame at most.
local overridesQueued = false
local function refreshOverrides()
    if overridesQueued then return end
    overridesQueued = true
    C_Timer.After(0, function()
        overridesQueued = false
        G:WatchStealth()
        G:RefreshOverrides()
    end)
end
DH:On("UPDATE_SHAPESHIFT_FORM", refreshOverrides)
DH:On("UPDATE_STEALTH", function() G:WatchStealth() end)
DH:On("SPELL_UPDATE_ICON", refreshOverrides)
DH:On("UNIT_AURA", function(_, unit) if unit == "player" then refreshOverrides() end end)
for _, event in ipairs({ "ACTIONBAR_UPDATE_STATE", "CURRENT_SPELL_CAST_CHANGED", "START_AUTOREPEAT_SPELL",
    "STOP_AUTOREPEAT_SPELL", "PLAYER_ENTER_COMBAT", "PLAYER_LEAVE_COMBAT", "UNIT_INVENTORY_CHANGED",
    "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", "SPELL_UPDATE_CHARGES" }) do
    DH:On(event, updateStates)
end

-- Macros created or deleted: macro slots may have moved.
DH:On("UPDATE_MACROS", function()
    G:Refresh()
end)

-- If the gamepad bars load after Boilerdeck, move the grips onto them.
DH:On("ADDON_LOADED", function(_, name)
    if name == "Blizzard_GamepadActionBars" then G:Refresh() end
end)
