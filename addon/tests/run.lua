-- Headless tests for DeckHand. Run from the repo root:
--   lua addon/tests/run.lua
-- Uses Lua 5.1, the same version WoW embeds.

package.path = "addon/tests/?.lua;" .. package.path
local wow = require("wow_mock")

local ADDON_DIR = "addon/DeckHand/"

local function tocFiles()
    local files = {}
    for line in io.lines(ADDON_DIR .. "DeckHand.toc") do
        if line:match("%.lua%s*$") and not line:match("^#") then
            files[#files + 1] = line:gsub("%s+$", "")
        end
    end
    return files
end

-- Load the add-on fresh, as a new game session would.
-- savedDB simulates SavedVariables carried over from a previous session.
local function boot(cvars, savedDB, charDB, inCombat)
    wow.reset()
    wow.combat = inCombat or false
    for k, v in pairs(cvars or {}) do wow.cvars[k] = v end
    wow.install(_G)
    _G.DeckHandDB = savedDB
    _G.DeckHandCharDB = charDB
    _G.DeckHand = nil
    _G.GamepadMainActionBarFrame = nil
    _G.SLASH_DECKHAND1, _G.SLASH_DECKHAND2 = nil, nil
    local ns = {}
    for _, file in ipairs(tocFiles()) do
        local chunk = assert(loadfile(ADDON_DIR .. file))
        chunk("DeckHand", ns)
    end
    wow.fire("ADDON_LOADED", "DeckHand")
    wow.fire("PLAYER_LOGIN")
    return ns
end

local function slash(msg)
    _G.SlashCmdList.DECKHAND(msg)
end

local DEFAULT_CVARS = {}

local function tester() return _G.DeckHandGripTester end
local function key(k, down)
    local c = tester().catcher
    c.scripts[down and "OnKeyDown" or "OnKeyUp"](c, k)
end
local function lit(i) return tester().slots[i].color[4] == 1 end

local tests = {}

tests["grip tester is shown and listens without eating keys"] = function()
    boot(DEFAULT_CVARS)
    slash("show")
    assert(tester() and tester():IsShown())
    assert(tester().catcher.keyboard == true, "keyboard enabled")
    assert(tester().catcher.propagate == true, "keys passed on to WoW")
end

tests["F6-F9 light up L4, R4, L5, R5 while held"] = function()
    boot(DEFAULT_CVARS)
    slash("show")
    key("F6", true)
    assert(lit(1) and not lit(2))
    key("F9", true)
    assert(lit(4))
    key("F6", false)
    assert(not lit(1) and lit(4))
    assert(tester().last.text == "Last key: F9")
end

tests["other keys only show as last key"] = function()
    boot(DEFAULT_CVARS)
    slash("show")
    key("SHIFT", true)
    for i = 1, 4 do assert(not lit(i)) end
    assert(tester().last.text == "Last key: SHIFT")
end

tests["data from older versions is removed"] = function()
    boot(DEFAULT_CVARS, { modifiers = {}, manageModifiers = true, gripBars = {}, indicator = {} })
    assert(DeckHandDB.modifiers == nil and DeckHandDB.gripBars == nil and DeckHandDB.indicator == nil)
    assert(#wow.setCVarCalls == 0)
end

tests["hide, show, lock and reset"] = function()
    boot(DEFAULT_CVARS)
    slash("hide")
    assert(not tester():IsShown())
    slash("show")
    assert(tester():IsShown())
    slash("lock")
    assert(tester().mouse == false)
    slash("unlock")
    assert(tester().mouse == true)
    DeckHandDB.tester.point = { "LEFT", "UIParent", "LEFT", 1, 2 }
    slash("reset")
    assert(DeckHandDB.tester.point[1] == "TOP")
end

tests["the old tester position is moved off the crossbar"] = function()
    boot(DEFAULT_CVARS, { tester = { shown = true, point = { "CENTER", "UIParent", "CENTER", 0, -180 } } })
    assert(DeckHandDB.tester.point[1] == "TOP")
end

tests["help prints without errors"] = function()
    boot(DEFAULT_CVARS)
    slash("help")
    slash("whatever")
    assert(#wow.output >= 8)
end

-- Grips ---------------------------------------------------------------------------

local function grip(g) return _G["DeckHandGrip" .. g] end
local function setupSlot(g, layer)
    return _G[string.format("DeckHandGripSetupSlot%d_%d", g, layer)]
end

-- Run the grip's secure pre-click snippet the way the restricted
-- environment would, with self = the button and the mock gamepad state.
local casts
local function press(g)
    local b = grip(g)
    local fn = assert(loadstring(b.wrapped.OnClick))
    setfenv(fn, { self = b, GetGamePadState = C_GamePad.GetDeviceMappedState, IsStealthed = IsStealthed })
    fn()
    local t = b:GetAttribute("type")
    local attr = t == "cancelaura" and "spell" or t
    casts[#casts + 1] = t and (t .. ":" .. tostring(b:GetAttribute(attr))) or "nothing"
end

local function drop(g, layer, cursor)
    wow.cursor = cursor
    local slot = setupSlot(g, layer)
    slot.scripts.OnReceiveDrag(slot)
end

tests["grips bind F6-F9 to secure buttons"] = function()
    boot(DEFAULT_CVARS)
    assert(wow.bindings.F6 == "DeckHandGrip1" and wow.bindings.F7 == "DeckHandGrip2")
    assert(wow.bindings.F8 == "DeckHandGrip3" and wow.bindings.F9 == "DeckHandGrip4")
    assert(grip(1).template == "SecureActionButtonTemplate")
    assert(grip(1):GetAttribute("dh-lt") == 7 and grip(1):GetAttribute("dh-rt") == 8)
end

tests["the triggers pick the layer when a grip is pressed"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    drop(1, 1, { "spell", 1, "spell", 100 })
    drop(1, 2, { "spell", 1, "spell", 200 })
    drop(1, 3, { "item", 6948 })
    drop(1, 4, { "macro", 5 })
    casts = {}
    press(1)
    wow.pad.lt = true;  press(1)
    wow.pad.lt, wow.pad.rt = false, true; press(1)
    wow.pad.lt = true;  press(1)
    assert(casts[1] == "spell:100", casts[1])
    assert(casts[2] == "spell:200", casts[2])
    assert(casts[3] == "item:item:6948", casts[3])
    assert(casts[4] == "macro:5", casts[4])
end

tests["an empty layer does nothing"] = function()
    boot(DEFAULT_CVARS)
    casts = {}
    press(2)
    assert(casts[1] == "nothing")
end

tests["grip icons follow the triggers"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    drop(3, 1, { "spell", 1, "spell", 11 })
    drop(3, 2, { "spell", 1, "spell", 22 })
    assert(grip(3).icon.texture == "spell-icon-11")
    wow.pad.lt = true
    wow.tick(0.1)
    assert(grip(3).icon.texture == "spell-icon-22")
end

tests["setup: swap, drag off, and the grid shows icons"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    drop(2, 1, { "spell", 1, "spell", 100 })
    assert(setupSlot(2, 1).icon.texture == "spell-icon-100")
    drop(2, 1, { "macro", 3 })
    assert(wow.cursor[4] == 100, "old spell back on the cursor")
    wow.cursor = nil
    local slot = setupSlot(2, 1)
    slot.scripts.OnDragStart(slot)
    assert(wow.cursor[1] == "macro" and wow.cursor[2] == 3)
    assert(DeckHandCharDB.slots[2][1] == nil)
    assert(grip(2):GetAttribute("dh-type1") == nil)
end

tests["grip slots can't change in combat"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    wow.combat = true
    drop(1, 1, { "spell", 1, "spell", 100 })
    assert(DeckHandCharDB.slots[1][1] == nil)
    assert(wow.cursor ~= nil, "cursor kept")
end

tests["turning grips off removes bindings, after combat if needed"] = function()
    boot(DEFAULT_CVARS)
    wow.combat = true
    DeckHand.Grips:SetEnabled(false)
    assert(wow.bindings.F6 ~= nil)
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    assert(wow.bindings.F6 == nil)
    assert(not grip(1):IsShown())
end

tests["grip slots are restored at login"] = function()
    boot(DEFAULT_CVARS, nil, { slots = { [4] = { [3] = { kind = "spell", id = 77 } } } })
    assert(grip(4):GetAttribute("dh-type3") == "spell" and grip(4):GetAttribute("dh-value3") == 77)
    wow.pad.rt = true
    casts = {}
    press(4)
    assert(casts[1] == "spell:77")
end

tests["grips attach to the crossbar, left and right of it"] = function()
    boot(DEFAULT_CVARS)
    assert(grip(1):GetParent() == UIParent, "no crossbar yet: UIParent")
    local bar = CreateFrame("Frame", "GamepadMainActionBarFrame", UIParent)
    bar.PageUnit = CreateFrame("Frame", nil, bar)
    wow.fire("ADDON_LOADED", "Blizzard_GamepadActionBars")
    for g = 1, 4 do assert(grip(g):GetParent() == bar, "grip " .. g .. " on the crossbar") end
    local p = grip(1).points[1]            -- L4: left of the button area's centre
    assert(p[1] == "CENTER" and p[2] == bar.PageUnit and p[3] == "CENTER", tostring(p[1]))
    assert(p[4] == -(162 + 12), tostring(p[4]))
    local q = grip(2).points[1]            -- R4: right of it
    assert(q[4] == 162 + 12, tostring(q[4]))
    assert(grip(1).points[1][5] > grip(3).points[1][5], "L4 above L5")
end

tests["grips use the crossbar's square art"] = function()
    boot(DEFAULT_CVARS)
    assert(grip(1).shadow.atlas == "gamepad-actionbar-squareslot-dropshadow")
    assert(grip(1).border.atlas == "gamepad-actionbar-squareslot-border-normal")
    assert(grip(1).empty:IsShown(), "empty slot art when nothing is set")
end

local function tap(frame) frame.scripts.OnClick(frame, "LeftButton") end
local function spellButton(i) return _G["DeckHandGripSetupSpell" .. i] end

tests["setup lists castable spells only"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    local spells = DeckHand.GripSetup.spells
    assert(#spells == 44, "2 general + Frostbolt (one entry) + flyout portal + 40 class, got " .. #spells)
    for _, sp in ipairs(spells) do
        assert(sp.id ~= 2 and sp.id ~= 900 and sp.id ~= 901, "skipped passive/hidden/off-spec")
    end
    assert(spellButton(1).icon.texture == "icon-1")
end

tests["tap a slot, then tap a spell"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    tap(setupSlot(2, 3))                         -- R4 with RT
    tap(spellButton(2))                          -- Hearth (id 3)
    assert(DeckHandCharDB.slots[2][3].id == 3)
    assert(grip(2):GetAttribute("dh-type3") == "spell" and grip(2):GetAttribute("dh-value3") == 3)
    local sel = DeckHand.GripSetup.selected
    assert(sel[1] == 2 and sel[2] == 3, "stays on the slot just set")
end

tests["clear the selected slot"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    tap(setupSlot(1, 1))
    tap(spellButton(1))
    tap(setupSlot(1, 1))
    DeckHand.GripSetup:ClearSelected()
    assert(DeckHandCharDB.slots[1][1] == nil)
end

tests["spell list pages"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    DeckHand.GripSetup:SetPage(2)
    assert(spellButton(1).spell.id == 127, "page 2 starts at the 31st spell")
    DeckHand.GripSetup:SetPage(9)
    assert(DeckHand.GripSetup.page == 2, "clamped to the last page")
    assert(not spellButton(15):IsShown(), "only 14 spells on page 2")
end

tests["tapping a spell in combat changes nothing"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    wow.combat = true
    tap(spellButton(1))
    assert(DeckHandCharDB.slots[1][1] == nil)
end

tests["the tester shows what a grip press did"] = function()
    boot(DEFAULT_CVARS)
    slash("show")
    DeckHand.GripSetup:SetShown(true)
    tap(setupSlot(1, 2))
    tap(spellButton(5))                          -- Class Spell 1 (id 101)
    wow.pad.lt = true
    grip(1).hooks.PostClick(grip(1), "LeftButton", true)
    assert(tester().press.text == "L4 (LT): Class Spell 1", tester().press.text)
    wow.pad.lt = false
    grip(1).hooks.PostClick(grip(1), "LeftButton", true)
    assert(tester().press.text == "L4: empty", tester().press.text)
end

tests["the tester hides while the setup panel is open"] = function()
    boot(DEFAULT_CVARS)
    slash("show")
    assert(tester():IsShown())
    DeckHand.GripSetup:SetShown(true)
    assert(not tester():IsShown())
    DeckHand.GripSetup:SetShown(false)
    assert(tester():IsShown())
end

tests["setup slots use the crossbar's square art and mark the selection"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    assert(setupSlot(1, 1).border.atlas == "gamepad-actionbar-squareslot-border-selected")
    assert(setupSlot(1, 2).border.atlas == "gamepad-actionbar-squareslot-border-normal")
    tap(setupSlot(3, 4))
    assert(setupSlot(3, 4).border.atlas == "gamepad-actionbar-squareslot-border-selected")
    assert(setupSlot(1, 1).border.atlas == "gamepad-actionbar-squareslot-border-normal")
end

tests["the DeckHand window has no gold focus glow"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    local glow = CreateFrame("Frame")
    local f = _G.DeckHandGripSetup
    f.GetFocusFrameGlow = function() return glow end
    glow:Show()
    f:RefreshFocus()                                  -- what StartFocus calls
    assert(not glow:IsShown())
end

tests["the grip tester is off by default, also for existing installs"] = function()
    boot(DEFAULT_CVARS)
    assert(not tester():IsShown())
    boot(DEFAULT_CVARS, { tester = { shown = true } })
    assert(not tester():IsShown(), "turned off once on upgrade")
    boot(DEFAULT_CVARS, { testerOffByDefault = true, tester = { shown = true } })
    assert(tester():IsShown(), "stays on if you turned it on again")
end

tests["the spell list shows each spell once, at its highest rank"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    local frost
    for _, sp in ipairs(DeckHand.GripSetup.spells) do
        if sp.name == "Frostbolt" then
            assert(not frost, "Frostbolt listed once")
            frost = sp
        end
    end
    assert(frost.id == 51 and frost.rank == 2)
end

local function learn(id, name, rank)
    local items = wow.spellbook[1].items
    items[#items + 1] = { id, name, rank = rank }
    wow.fire("SPELLS_CHANGED")
end

tests["grip spells follow new ranks"] = function()
    boot(DEFAULT_CVARS)
    DeckHandCharDB.slots[1] = { [1] = { kind = "spell", id = 51, name = "Frostbolt" } }
    DeckHand.Grips:Refresh()
    learn(52, "Frostbolt", 3)
    assert(DeckHandCharDB.slots[1][1].id == 52, "upgraded to rank 3")
    assert(grip(1):GetAttribute("dh-value1") == 52)
end

tests["a pinned rank stays put (downranking)"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    tap(setupSlot(1, 1))
    DeckHandCharDB.slots[1][1] = nil
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 50, name = "Frostbolt" })
    DeckHand.GripSetup:Select(1, 1)
    DeckHand.GripSetup:TogglePinned()
    assert(DeckHandCharDB.slots[1][1].pinned and DeckHandCharDB.slots[1][1].id == 50)
    learn(52, "Frostbolt", 3)
    assert(DeckHandCharDB.slots[1][1].id == 50, "pinned rank 1 not upgraded")
    DeckHand.GripSetup:TogglePinned()
    assert(DeckHandCharDB.slots[1][1].id == 52, "unpinned: back to highest")
end

tests["new ranks learned in combat apply after combat"] = function()
    boot(DEFAULT_CVARS)
    DeckHandCharDB.slots[2] = { [3] = { kind = "spell", id = 50, name = "Frostbolt" } }
    DeckHand.Grips:Refresh()
    wow.combat = true
    learn(53, "Frostbolt", 4)
    assert(DeckHandCharDB.slots[2][3].id == 50)
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    assert(DeckHandCharDB.slots[2][3].id == 53)
end

tests["the setup panel joins gamepad navigation while open"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    assert(wow.navFrames[DeckHandGripSetup], "registered with FrameControlsManager")
    DeckHand.GripSetup:SetShown(false)
    assert(not wow.navFrames[DeckHandGripSetup], "released on close")
end

tests["grip spells are per character"] = function()
    -- Character A sets L4.
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 3, name = "Hearth" })
    local account, charA = DeckHandDB, DeckHandCharDB
    assert(account.grips.slots == nil, "nothing account-wide")
    -- Character B logs in with the same account data and no character data.
    boot(DEFAULT_CVARS, account, nil)
    assert(DeckHandCharDB.slots[1] == nil or DeckHandCharDB.slots[1][1] == nil, "B starts empty")
    assert(grip(1):GetAttribute("dh-type1") == nil)
    -- Back to A.
    boot(DEFAULT_CVARS, account, charA)
    assert(grip(1):GetAttribute("dh-value1") == 3)
end

tests["account-wide grips from v0.3.3 move to the first character"] = function()
    local old = { grips = { slots = { [2] = { [1] = { kind = "spell", id = 3 } } } } }
    boot(DEFAULT_CVARS, old, nil)
    assert(DeckHandCharDB.slots[2][1].id == 3, "first character gets them")
    assert(DeckHandDB.grips.slots == nil)
    boot(DEFAULT_CVARS, DeckHandDB, nil)
    assert((DeckHandCharDB.slots[2] or {})[1] == nil, "the next character starts empty")
end

local function castEvent(event, spellID)
    local f = DeckHand.CastAnim.eventFrame
    f.scripts.OnEvent(f, event, "player", "cast-guid", spellID)
end

tests["grips play the crossbar's cast animation"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    local anim = grip(1).castAnim
    assert(anim and anim.template == "ActionButtonCastingAnimFrameTemplate")
    wow.cast = { 1000, 3500 }
    castEvent("UNIT_SPELLCAST_START", 51)
    assert(anim:IsShown() and anim.Fill.CastingAnim:IsPlaying())
    assert(anim.Fill.CastingAnim.CastFillTranslation.duration == 2.5)
    assert(anim.Fill.InnerGlowTexture.atlas == "gamepad-actionbar-squareslot-casting")
    assert(anim.Fill.CastingAnim.CastFillTranslation.x == 40, "fills left to right")
    assert(not grip(2).castAnim:IsShown(), "other grips stay still")
    castEvent("UNIT_SPELLCAST_STOP", 51)
    assert(anim.EndBurst:IsShown() and anim.EndBurst.FinishCastAnim:IsPlaying(), "finishing burst")
end

tests["cast animation follows other ranks of the same spell"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(2, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    wow.cast = { 0, 1000 }
    castEvent("UNIT_SPELLCAST_START", 50)       -- rank 1 cast from elsewhere
    assert(grip(2).castAnim:IsShown())
end

tests["channels drain from the right; interrupts stop without a burst"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(3, 1, { kind = "spell", id = 3, name = "Hearth" })
    local anim = grip(3).castAnim
    wow.cast = { 0, 4000, channel = true }
    castEvent("UNIT_SPELLCAST_CHANNEL_START", 3)
    assert(anim.Fill.InnerGlowTexture.atlas == "gamepad-actionbar-squareslot-channel")
    assert(anim.Fill.CastingAnim.CastFillTranslation.x == -40)
    castEvent("UNIT_SPELLCAST_INTERRUPTED", 3)
    assert(not anim:IsShown())
    castEvent("UNIT_SPELLCAST_CHANNEL_STOP", 3)
    assert(not anim.EndBurst:IsShown(), "no burst after an interrupt")
end

tests["secret cast times fall back to the spell's cast time"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    UnitCastingInfo = function() error("secret value") end
    castEvent("UNIT_SPELLCAST_START", 51)
    assert(grip(1).castAnim.Fill.CastingAnim.CastFillTranslation.duration == 1.5)
end

local function findSpell(name)
    for i = 1, 30 do
        local b = spellButton(i)
        if b and b.spell and b.spell.name == name then return b end
    end
end
local function rankButton(rank)
    for i = 1, 16 do
        local b = _G["DeckHandGripRankPickerButton" .. i]
        if b and b:IsShown() and b.rankText.text == rank then return b end
    end
end

tests["spells with several ranks pop out their ranks, highest first"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    tap(setupSlot(1, 1))
    tap(findSpell("Frostbolt"))
    assert(DeckHandGripRankPicker:IsShown(), "flyout open")
    assert(DeckHandGripRankPickerButton1.rankText.text == 2 and DeckHandGripRankPickerButton2.rankText.text == 1)
    assert(DeckHandCharDB.slots[1][1] == nil, "nothing assigned yet")
    -- each rank has a tooltip saying which rank it is
    DeckHandGripRankPickerButton2.scripts.OnEnter(DeckHandGripRankPickerButton2)
    assert(wow.tooltip.spell == 50 and wow.tooltip.lines[1]:find("Rank 1 - pinned", 1, true))
    tap(rankButton(1))
    local a = DeckHandCharDB.slots[1][1]
    assert(a.id == 50 and a.pinned and a.rank == 1, "rank 1, pinned")
    assert(not DeckHandGripRankPicker:IsShown(), "flyout closes")
    assert(DeckHandGripSetup.selectedText.text:find("Rank 1) - pinned", 1, true), DeckHandGripSetup.selectedText.text)
    -- a pinned lower rank survives learning a new rank
    local items = wow.spellbook[1].items
    items[#items + 1] = { 52, "Frostbolt", rank = 3 }
    wow.fire("SPELLS_CHANGED")
    assert(DeckHandCharDB.slots[1][1].id == 50)
end

tests["the rank row takes gamepad focus, and gives it back"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    tap(findSpell("Frostbolt"))
    assert(wow.navFrames[DeckHandGripRankPicker] == "popup", "row is a gamepad popup")
    tap(rankButton(1))
    assert(wow.navFrames[DeckHandGripRankPicker] == nil, "focus handed back")
    assert(wow.navFrames[DeckHandGripSetup], "setup still navigable")
end

tests["tapping the spell again closes its ranks"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    tap(findSpell("Frostbolt"))
    tap(findSpell("Frostbolt"))
    assert(not DeckHandGripRankPicker:IsShown())
end

tests["picking the highest rank follows new ranks"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    tap(setupSlot(2, 1))
    tap(findSpell("Frostbolt"))
    DeckHandGripRankPickerButton1.scripts.OnEnter(DeckHandGripRankPickerButton1)
    assert(wow.tooltip.lines[1]:find("follows new ranks", 1, true))
    tap(rankButton(2))
    local a = DeckHandCharDB.slots[2][1]
    assert(a.id == 51 and not a.pinned)
end

tests["ranks use each spellbook slot's own spell, even when overridden"] = function()
    -- A lower rank's spellID can point at another rank; actionID is its own.
    wow.reset()
    boot(DEFAULT_CVARS)
    wow.spellbook[1].items[1].override = 51  -- Frostbolt rank 1 reports rank 2
    DeckHand.GripSetup:SetShown(true)
    tap(setupSlot(1, 2))
    DeckHand.GripSetup.spells = DeckHand.GripSetup:CollectSpells()
    DeckHand.GripSetup:Refresh()
    tap(findSpell("Frostbolt"))
    tap(rankButton(1))
    assert(DeckHandCharDB.slots[1][2].id == 50, tostring(DeckHandCharDB.slots[1][2].id))
end

tests["ranks are numbered in spellbook order when their text isn't loaded"] = function()
    boot(DEFAULT_CVARS)
    wow.ranksUnloaded = true
    wow.spellText = false
    local spells = DeckHand.GripSetup:CollectSpells()
    for _, sp in ipairs(spells) do
        if sp.name == "Frostbolt" then
            assert(#sp.ranks == 2 and sp.ranks[1].id == 50 and sp.ranks[2].rank == 2 and sp.id == 51)
        end
    end
    wow.ranksUnloaded = nil
end

tests["single-rank spells assign straight away"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    tap(setupSlot(3, 1))
    tap(findSpell("Hearth"))
    assert(DeckHandCharDB.slots[3][1].id == 3)
    assert(not (DeckHandGripRankPicker and DeckHandGripRankPicker:IsShown()))
end

tests["known flyout spells are listed, unknown ones aren't"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    assert(findSpell("Portal: Home"), "known portal listed")
    assert(not findSpell("Portal: Far"), "unknown portal hidden")
    assert(not findSpell("Portals"), "the flyout itself isn't a spell")
end

tests["grip badges follow the crossbar's button prompts option"] = function()
    boot(DEFAULT_CVARS)
    assert(grip(1).badge.text.text == "L4" and grip(4).badge.text.text == "R5")
    assert(grip(1).badge:IsShown(), "shown by default")
    local bar = CreateFrame("Frame", "GamepadMainActionBarFrame", UIParent)
    bar.showButtonIcons = false
    wow.tick(0.1)
    assert(not grip(1).badge:IsShown(), "hidden with prompts off")
    bar.showButtonIcons = true
    wow.tick(0.1)
    assert(grip(1).badge:IsShown(), "back on")
end

tests["blocked actions are reported with the function name"] = function()
    boot(DEFAULT_CVARS)
    wow.combat = true
    wow.fire("ADDON_ACTION_FORBIDDEN", "DeckHand", "SomeProtectedThing()")
    wow.fire("ADDON_ACTION_BLOCKED", "OtherAddon", "Nope()")
    assert(#DeckHandDB.blocked == 1)
    assert(DeckHandDB.blocked[1].func == "SomeProtectedThing()" and DeckHandDB.blocked[1].combat)
    assert(wow.output[#wow.output]:find("SomeProtectedThing", 1, true))
end

tests["cast animation is anchored to itself, not the secure grip button"] = function()
    boot(DEFAULT_CVARS)
    local anim = grip(1).castAnim
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    wow.cast = { 0, 1000 }
    local f = DeckHand.CastAnim.eventFrame
    f.scripts.OnEvent(f, "UNIT_SPELLCAST_START", "player", "g", 51)
    local regions = { anim.Fill.InnerGlowTexture, anim.Fill.CastFill, anim.Fill.FillMask, anim.EndBurst.EndMask }
    for _, region in ipairs(regions) do
        for _, pt in ipairs(region.points) do
            assert(pt[2] ~= grip(1), "anchored to the protected grip button")
        end
    end
end

tests["the cast animation finishes with DeckHand's own handlers"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    local anim = grip(1).castAnim
    wow.cast = { 0, 1000 }
    local f = DeckHand.CastAnim.eventFrame
    f.scripts.OnEvent(f, "UNIT_SPELLCAST_START", "player", "g", 51)
    anim.Fill.CastingAnim:Finish()          -- the fill runs out on its own
    assert(anim.EndBurst:IsShown() and anim.EndBurst.FinishCastAnim:IsPlaying())
    anim.EndBurst.FinishCastAnim:Finish()   -- Blizzard's would call grip:StopSpellCastAnim()
    assert(not anim:IsShown(), "hidden after the burst")
end

tests["grips show a tooltip for the layer you hold"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 3, name = "Hearth" })
    DeckHand.Grips:SetAction(1, 3, { kind = "spell", id = 51, name = "Frostbolt" })
    grip(1).hooks.OnEnter(grip(1))
    assert(wow.tooltip.shown and wow.tooltip.spell == 3)
    wow.pad.rt = true
    wow.tick(0.1)
    assert(wow.tooltip.spell == 51, "follows RT while hovered")
    grip(1).hooks.OnLeave(grip(1))
    assert(not wow.tooltip.shown)
end

tests["the cast animation stays with the layer it was cast from"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    DeckHand.Grips:SetAction(1, 2, { kind = "spell", id = 3, name = "Hearth" })
    wow.cast = { 0, 1000 }
    local f = DeckHand.CastAnim.eventFrame
    f.scripts.OnEvent(f, "UNIT_SPELLCAST_START", "player", "g", 51)
    local anim = grip(1).castAnim
    assert(anim:IsShown() and anim.alpha == 1)
    wow.pad.lt = true; wow.tick(0.1)
    assert(anim.alpha == 0, "hidden while L4 shows the LT spell")
    wow.pad.lt = false; wow.tick(0.1)
    assert(anim.alpha == 1, "back when you let go")
end

tests["grips show the cooldown of the layer you hold"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 3, name = "Hearth" })
    DeckHand.Grips:SetAction(1, 3, { kind = "spell", id = 51, name = "Frostbolt" })
    local hearthCD = { "duration-object" }
    wow.cooldowns[3] = hearthCD
    wow.fire("SPELL_UPDATE_COOLDOWN")
    assert(grip(1).cooldown.cd == hearthCD, "swipe from the duration object")
    wow.pad.rt = true
    wow.tick(0.1)
    assert(grip(1).cooldown.cd == nil, "Frostbolt on RT isn't cooling down")
    wow.pad.rt = false
    wow.tick(0.1)
    assert(grip(1).cooldown.cd == hearthCD, "back to Hearth")
end

tests["macro slots follow their macro when indexes shift"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    wow.macros[5] = "Burst"
    drop(1, 1, { "macro", 5 })
    assert(DeckHandCharDB.slots[1][1].name == "Burst")
    -- a macro was deleted before it: "Burst" moves to index 4
    wow.macros[5], wow.macros[4] = "Other", "Burst"
    wow.fire("UPDATE_MACROS")
    assert(DeckHandCharDB.slots[1][1].id == 4)
    assert(grip(1):GetAttribute("dh-value1") == 4)
end

tests["missing rank text never downgrades a spell"] = function()
    boot(DEFAULT_CVARS)
    DeckHandCharDB.slots[1] = { [1] = { kind = "spell", id = 51, name = "Frostbolt" } }
    wow.ranksUnloaded = true
    wow.fire("SPELLS_CHANGED")
    assert(DeckHandCharDB.slots[1][1].id == 51, "stays on rank 2")
    wow.ranksUnloaded = nil
end

tests["grip setup closes when combat starts, and won't open in combat"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    wow.fire("PLAYER_REGEN_DISABLED")
    assert(not DeckHand.GripSetup:IsShown())
    assert(not wow.navFrames[DeckHandGripSetup], "gamepad focus handed back")
    wow.combat = true
    DeckHand.GripSetup:SetShown(true)
    assert(not DeckHand.GripSetup:IsShown())
end

tests["logging in during combat builds the grips after combat"] = function()
    boot(DEFAULT_CVARS, nil, nil, true)
    assert(DeckHand.Grips.buttons == nil, "nothing secure built in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    assert(DeckHand.Grips.buttons and grip(1), "built after combat")
end

local function chooseCategory(which)
    -- open Blizzard's dropdown the way the menu would: run its generator
    local radios = {}
    local root = { CreateRadio = function(_, label, isSel, setSel, data)
        radios[data] = { label = label, isSel = isSel, setSel = setSel }
    end }
    DeckHandGripSetupCategory.menuGen(DeckHandGripSetupCategory, root)
    assert(radios.spell and radios.macro and radios.item, "three categories")
    radios[which].setSel(which)
    assert(radios[which].isSel(which))
end

tests["the dropdown switches the list to macros and bag items"] = function()
    boot(DEFAULT_CVARS)
    wow.macros[2] = "Burst"
    DeckHand.GripSetup:SetShown(true)
    tap(setupSlot(1, 2))
    chooseCategory("macro")
    assert(spellButton(2).spell.kind == "macro" and spellButton(2).spell.name == "Burst")
    tap(spellButton(2))
    local a = DeckHandCharDB.slots[1][2]
    assert(a.kind == "macro" and a.id == 2 and a.name == "Burst")
    assert(not DeckHandGripSetup.pin:IsShown(), "no rank pinning for macros")
    chooseCategory("item")
    local names = {}
    for i = 1, 3 do local b = spellButton(i); if b:IsShown() then names[#names + 1] = b.spell.id end end
    assert(#names == 2, "only usable items (" .. #names .. ")")
    chooseCategory("spell")
    assert(spellButton(1).spell.kind == nil and spellButton(1).spell.ranks, "spells again")
end

tests["a bound potion stays when you run out, showing 0 and dimmed"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    tap(setupSlot(2, 1))
    chooseCategory("item")
    local potion
    for i = 1, 3 do if spellButton(i).spell and spellButton(i).spell.id == 118 then potion = spellButton(i) end end
    tap(potion)
    assert(grip(2).count.text == "3")
    assert(grip(2).icon.vertex[1] == 1)
    wow.itemCounts[118] = 0
    wow.bags[0][1] = nil
    wow.fire("BAG_UPDATE_DELAYED")
    assert(DeckHandCharDB.slots[2][1].id == 118, "still bound")
    assert(grip(2):GetAttribute("dh-value1") == "item:118")
    assert(grip(2).count.text == "0", "shows 0")
    assert(grip(2).icon.vertex[1] == 0.4, "dimmed")
    assert(grip(2).icon:IsShown(), "icon stays")
    assert(DeckHand.Grips.IconFor(DeckHandCharDB.slots[2][1]) == "bag-icon-118", "saved icon when uncached")
    -- tooltip for the item
    grip(2).hooks.OnEnter(grip(2))
    assert(wow.tooltip.item == 118)
end

tests["spells you lack the mana for turn blue"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    wow.oom = 51
    wow.fire("SPELL_UPDATE_USABLE")
    local v = grip(1).icon.vertex
    assert(v[1] == 0.5 and v[3] == 1)
    wow.oom = nil
end

tests["macro tooltips show the macro text"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "macro", id = 3, name = "macro3" })
    grip(1).hooks.OnEnter(grip(1))
    assert(wow.tooltip.text == "macro3" and wow.tooltip.lines[1] == "/cast macro3")
end

tests["grip badges brighten in range and grey out of range, like the crossbar's"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    local badge = grip(1).badge
    assert(badge.text.color[1] == 0.55 and badge.rim.desaturated, "no target: greyed")
    wow.range = { [51] = true }
    wow.fire("PLAYER_TARGET_CHANGED")
    assert(badge.text.color[1] == 1 and not badge.rim.desaturated, "in range: bright")
    wow.range[51] = false
    wow.tick(0.25)
    assert(badge.text.color[1] == 0.55, "out of range: greyed (picked up by the poll)")
    wow.range = nil
end

-- --------------------------------------------------------------------------
-- Macro model
-- --------------------------------------------------------------------------

local function MM() return DeckHand.MacroModel end

tests["macros: an unedited macro is written back exactly"] = function()
    boot(DEFAULT_CVARS)
    local body = table.concat({
        "#showtooltip Frostbolt",
        "/cast [@mouseover,harm,nodead][]  Frostbolt(Rank 6);Fireball",
        "/castsequence reset=target/combat Immolate, Corruption, Shadow Bolt",
        "/run print('hi; there')",
        "/weirdcommand [nonsense",
        "/use 13",
    }, "\n")
    assert(MM().Serialize(MM().Parse(body)) == body)
end

tests["macros: lines become commands, options, condition sets"] = function()
    boot(DEFAULT_CVARS)
    local m = MM().Parse("/cast [@mouseover,harm,nodead][] Frostbolt(Rank 6); Fireball")
    local line = m.lines[1]
    assert(line.cmd == "/cast" and #line.options == 2)
    local o = line.options[1]
    assert(#o.sets == 2 and o.sets[1].unit == "mouseover" and #o.sets[2].conds == 0)
    assert(o.sets[1].conds[1] == "harm" and o.sets[1].conds[2] == "nodead")
    assert(o.arg == "Frostbolt(Rank 6)" and line.options[2].arg == "Fireball")
    local seq = MM().Parse("/castsequence reset=5 A, B").lines[1].options[1]
    assert(seq.reset == "5" and seq.list[1] == "A" and seq.list[2] == "B")
    assert(MM().Parse("/foo bar").lines[1].raw == "/foo bar", "unknown command stays raw")
    assert(MM().Parse("/cast [harm Fireball").lines[1].raw, "broken brackets stay raw")
    local t = MM().Parse("/cast [target=focus] Polymorph").lines[1]
    assert(t.options[1].sets[1].unit == "focus" and t.options[1].sets[1].style == "target=")
end

tests["macros: on/if can be removed, leaving a plain line"] = function()
    boot(DEFAULT_CVARS)
    local line = MM().Parse("/cast [@focus,harm] Polymorph").lines[1]
    line.dirty = true
    local set = line.options[1].sets[1]
    set.unit = nil
    MM().SetCondition(set, "harm", nil)
    assert(MM().SerializeLine(line) == "/cast [] Polymorph")
    table.remove(line.options[1].sets, 1)
    assert(MM().SerializeLine(line) == "/cast Polymorph")
end

tests["macros: conditions can be required, ruled out or given a value"] = function()
    boot(DEFAULT_CVARS)
    local set = { conds = {} }
    MM().SetCondition(set, "combat", "no")
    MM().SetCondition(set, "mod", "yes", "shift")
    assert(table.concat(set.conds, ",") == "nocombat,mod:shift")
    assert(MM().GetCondition(set, "combat") == "no")
    local state, value = MM().GetCondition(set, "mod")
    assert(state == "yes" and value == "shift")
    MM().SetCondition(set, "combat", nil)
    assert(table.concat(set.conds, ",") == "mod:shift")
    local out = { conds = { "outdoors" } }
    assert(MM().GetCondition(out, "outdoors") == "yes" and MM().GetCondition(out, "doors") == nil)
end

tests["macros: changing the command keeps what fits"] = function()
    boot(DEFAULT_CVARS)
    local line = MM().Parse("/cast [harm] Fireball").lines[1]
    MM().SetCommand(line, "/castsequence")
    assert(line.options[1].list[1] == "Fireball" and line.options[1].sets[1].conds[1] == "harm")
    MM().SetCommand(line, "/say")
    assert(line.text == "" and MM().SerializeLine(line) == "/say")
end

-- --------------------------------------------------------------------------
-- Macro editor
-- --------------------------------------------------------------------------

local function E() return DeckHand.MacroEditor end
local function openMacros()
    DeckHand.GripSetup:SetShown(true)
    tap(_G.DeckHandGripSetupTab2)
    assert(_G.DeckHandMacroPane:IsShown() and not _G.DeckHandGripsPane:IsShown(), "Macros tab shown")
end

tests["macro editor: build a macro with pickers and save it"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    tap(_G.DeckHandMacroAddLine)
    tap(_G.DeckHandMacroPick)                         -- spell picker
    local frost
    for i = 1, 24 do
        local b = _G["DeckHandPickerEntry" .. i]
        if b and b.entry and b.entry.name == "Frostbolt" then frost = b end
    end
    tap(frost)                                        -- ranks pop out
    tap(_G.DeckHandGripRankPickerButton2)             -- rank 1
    E():SetUnit("mouseover")
    E():SetCondition("harm", "yes")
    E():SetCondition("dead", "no")
    E():AddSet()                                      -- [] fallback
    local body = E():Body()
    assert(body == "#showtooltip\n/cast [@mouseover,harm,nodead][] Frostbolt(Rank 1)", body)
    assert(E().state.name == "Frostbolt", "named after the spell")
    tap(_G.DeckHandMacroSave)
    assert(wow.created and wow.created.body == body and wow.created.perChar)
    assert(wow.created.name == "Frostbolt")
end

tests["macro editor: open an existing macro, rename and save"] = function()
    boot(DEFAULT_CVARS)
    wow.macroData[3] = { "Heal", 555, "#showtooltip\n/cast [@mouseover,help][] Lesser Heal" }
    openMacros()
    E():LoadMacro(3)
    assert(#E().state.macro.lines == 1 and E().state.line == 1)
    E():SetName("Heal MO")
    E():SetCondition("dead", "no")
    tap(_G.DeckHandMacroSave)
    assert(wow.edited.index == 3 and wow.edited.name == "Heal MO")
    assert(wow.edited.body == "#showtooltip\n/cast [@mouseover,help,nodead][] Lesser Heal", wow.edited.body)
    E():SetShowArg("Lesser Heal")
    assert(E():Body():sub(1, 25) == "#showtooltip Lesser Heal\n")
end

tests["macro editor: free text, raw lines and line order"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    E():SetShowTooltip(false)
    tap(_G.DeckHandMacroAddLine)
    E():SetCommand("/say")
    E():SetArg("Sheep incoming!", true)
    tap(_G.DeckHandMacroAddLine)
    E():SetCommand("raw")
    E():SetArg("/run SetCVar('Sound_EnableSFX', 0)", true)
    E():MoveLine(-1)
    assert(E():Body() == "/run SetCVar('Sound_EnableSFX', 0)\n/say Sheep incoming!", E():Body())
end

tests["macro editor: too long macros can't be saved"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    tap(_G.DeckHandMacroAddLine)
    E():SetCommand("raw")
    E():SetArg("/run " .. string.rep("x", 260), true)
    wow.created = nil
    assert(E():Save() == false and wow.created == nil)
end

tests["macro editor: put on a grip"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    tap(_G.DeckHandMacroAddLine)
    E():SetArg("Fireball")
    E():PutOnGrip()
    assert(_G.DeckHandGripsPane:IsShown(), "back on the Grips tab")
    assert(DeckHandGripSetup.title.text:find("Fireball", 1, true))
    tap(setupSlot(3, 2))
    local a = DeckHandCharDB.slots[3][2]
    assert(a and a.kind == "macro" and a.id == wow.created.index and a.name == "Fireball")
end

tests["macro editor: icon picker"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    tap(_G.DeckHandMacroIconButton)
    tap(_G.DeckHandMacroIcon2)
    assert(E().state.icon == "icon-1", tostring(E().state.icon))   -- first spellbook icon after "?"
end

tests["macro editor: moving to a full character list keeps the macro"] = function()
    boot(DEFAULT_CVARS)
    wow.macroData[4] = { "Nuke", 1, "/cast Fireball" }
    wow.numMacros[2] = 30                              -- character macros full
    openMacros()
    E():LoadMacro(4)
    E().state.perChar = true
    wow.deleted = nil
    assert(E():Save() == false and wow.deleted == nil, "not deleted when there's no room")
end

tests["macro editor: follows the open macro when indexes shift"] = function()
    boot(DEFAULT_CVARS)
    wow.macroData[4] = { "Nuke", 1, "/cast Fireball" }
    openMacros()
    E():LoadMacro(4)
    wow.macroData[4], wow.macroData[5] = { "Another", 1, "/sit" }, { "Nuke", 1, "/cast Fireball" }
    wow.fire("UPDATE_MACROS")
    assert(E().state.index == 5)
    wow.macroData[5] = { "Other", 1, "/sit" }
    wow.fire("UPDATE_MACROS")
    assert(E().state.index == nil, "deleted elsewhere: saves as a new macro")
end

tests["macro editor: long macros, typed units, chat warning"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    for _ = 1, 10 do tap(_G.DeckHandMacroAddLine) end
    E():SelectLine(1)
    for _ = 1, 9 do tap(_G.DeckHandMacroLineNext) end
    assert(E().state.line == 10 and _G.DeckHandMacroLine8.index == 10, "line 10 reachable and visible")
    E():SetConditionText("@focus, harm")
    local set = E().state.macro.lines[10].options[1].sets[1]
    assert(set.unit == "focus" and set.conds[1] == "harm" and #set.conds == 1)
    E():SetCommand("raw")
    E():SetArg("cast Fireball", true)
    assert(_G.DeckHandMacroPane.count.text:find("said in chat", 1, true))
end

tests["a grip whose macro was deleted stays bound but does nothing"] = function()
    boot(DEFAULT_CVARS)
    wow.macroData[6] = { "Burst", 77, "/cast Fireball" }
    DeckHand.Grips:SetAction(1, 1, { kind = "macro", id = 6, name = "Burst", icon = 77 })
    assert(grip(1):GetAttribute("dh-type1") == "macro")
    wow.macroData[6] = { "Something", 1, "/sit" }
    wow.fire("UPDATE_MACROS")
    local a = DeckHandCharDB.slots[1][1]
    assert(a.missing and a.name == "Burst", "still bound")
    assert(grip(1):GetAttribute("dh-type1") == nil, "doesn't fire another macro")
    assert(grip(1).icon.vertex[1] == 0.4, "dimmed")
    wow.macroData[7] = { "Burst", 77, "/cast Fireball" }
    wow.fire("UPDATE_MACROS")
    assert(not DeckHandCharDB.slots[1][1].missing and grip(1):GetAttribute("dh-value1") == 7, "back when recreated")
end

tests["closing the window drops a pending macro placement"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    tap(_G.DeckHandMacroAddLine)
    E():SetArg("Fireball")
    E():PutOnGrip()
    DeckHand.GripSetup:SetShown(false)
    assert(DeckHand.GripSetup.pending == nil)
end

tests["no Blizzard dropdown menus (they taint the crossbar in gamepad mode)"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    tap(_G.DeckHandMacroPick)
    for _, f in ipairs(wow.frames) do
        assert(f.kind ~= "DropdownButton", "a Blizzard DropdownButton was created")
    end
end

tests["choosers open as gamepad popups with submenus"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    tap(_G.DeckHandMacroAddLine)
    tap(_G.DeckHandMacroCommand)                       -- open the command list
    local list = _G.DeckHandChoiceList
    assert(list:IsShown() and wow.navFrames[list] == "popup", "list takes gamepad focus")
    assert(_G.DeckHandChoiceRow1.item.text == "Cast and use")
    tap(_G.DeckHandChoiceRow2)                         -- "Targeting" submenu
    assert(_G.DeckHandChoiceRow1.item.kind == "back")
    local focus
    for i = 2, 14 do
        local r = _G["DeckHandChoiceRow" .. i]
        if r.item and r.item.data == "/focus" then focus = r end
    end
    tap(focus)
    assert(not list:IsShown() and wow.navFrames[list] == nil, "closes and hands focus back")
    assert(E().state.macro.lines[1].cmd == "/focus")
    assert(_G.DeckHandMacroCommand.Text.text:find("Focus", 1, true))
    -- conditions stay open while you toggle them
    E():SetCommand("/cast")
    tap(_G.DeckHandMacroConditions)
    tap(_G.DeckHandChoiceRow1)                         -- Enemy (harm)
    tap(_G.DeckHandChoiceRow3)                         -- Back, Doesn't matter, Yes
    assert(list:IsShown(), "still open")
    assert(E().state.macro.lines[1].options[1].sets[1].conds[1] == "harm")
    list.SmartNavigationCloseHandler(list)             -- B
    assert(not list:IsShown())
end

tests["the settings page and /dh macros open the macro editor"] = function()
    boot(DEFAULT_CVARS)
    slash("macros")
    assert(_G.DeckHandMacroPane:IsShown() and DeckHand.GripSetup:IsShown())
end

tests["macro editor: choices and sets are lists; empty choices are left out"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    E():SetShowTooltip(false)
    tap(_G.DeckHandMacroAddLine)
    E():SetArg("Fireball")
    E():AddOption()                                     -- empty choice: not written
    E():AddOption()
    assert(E():Body() == "/cast Fireball", E():Body())
    assert(_G.DeckHandMacroChoice.Text.text == "Choice 3 of 3")
    E():SetCondition("harm", "yes")
    E():SetArg("Frostbolt")
    assert(E():Body() == "/cast Fireball; [harm] Frostbolt", E():Body())
    -- the choice list: one row per choice plus add/remove
    tap(_G.DeckHandMacroChoice)
    assert(_G.DeckHandChoiceRow1.item.text == "Choice 1: Fireball")
    assert(_G.DeckHandChoiceRow2.item.text == "Choice 2: (empty)")
    tap(_G.DeckHandChoiceRow2)
    assert(E().state.option == 2)
    tap(_G.DeckHandMacroChoice)
    tap(_G.DeckHandChoiceRow5)                          -- "Remove this choice"
    assert(#E().state.macro.lines[1].options == 2 and E():Body() == "/cast Fireball; [harm] Frostbolt")
    -- the set list
    E().state.option = 2
    tap(_G.DeckHandMacroSet)
    assert(_G.DeckHandChoiceRow1.item.text == "Set 1: [harm]")
    tap(_G.DeckHandChoiceRow2)                          -- "Add a condition set"
    assert(E():Body() == "/cast Fireball; [harm][] Frostbolt", E():Body())
    assert(_G.DeckHandMacroSet.Text.text == "Set 2 of 2 (otherwise)")
end

tests["B closes lists and pop-ups through the navigation close handler"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    tap(_G.DeckHandGripSetupCategory)
    local list = _G.DeckHandChoiceList
    assert(list:IsShown() and list.SmartNavigationCloseHandler(list) == true and not list:IsShown())
    assert(_G.DeckHandChoiceListClose == nil, "no close button for the D-pad to land on")
end

tests["macro length counts letters, not bytes"] = function()
    boot(DEFAULT_CVARS)
    assert(DeckHand.MacroModel.Length("/say Hjælp på vej") == 17)
    openMacros()
    E():SetShowTooltip(false)
    tap(_G.DeckHandMacroAddLine)
    E():SetCommand("/say")
    E():SetArg(string.rep("æ", 240), true)            -- 245 letters, 485 bytes
    assert(E():Save() == true, "fits: the limit is letters")
end

tests["icons chosen by name are saved by name"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    E():OpenIconPicker()
    local named
    for _ = 1, 5 do
        for i = 1, 40 do
            local b = _G["DeckHandMacroIcon" .. i]
            if b and b:IsShown() and b.iconID == "INV_Misc_Bag_08" then named = b end
        end
        if named then break end
        E():IconPage(1)
    end
    assert(named and named.icon.texture == "Interface\\Icons\\INV_Misc_Bag_08", "shown from Interface\\Icons")
    tap(named)
    tap(_G.DeckHandMacroAddLine)
    E():SetArg("Fireball")
    tap(_G.DeckHandMacroSave)
    assert(wow.created.icon == "INV_Misc_Bag_08", tostring(wow.created.icon))
end

tests["a macro the game refuses to save is reported, not an error"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    tap(_G.DeckHandMacroAddLine)
    E():SetArg("Fireball")
    local real = _G.CreateMacro
    _G.CreateMacro = function() error("Too many macros") end
    assert(E():Save() == false)
    assert(wow.output[#wow.output]:find("didn't save", 1, true))
    _G.CreateMacro = real
end

tests["the DeckHand window is one gamepad window, released on close"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripSetup:SetShown(true)
    tap(_G.DeckHandGripSetupTab2)
    assert(wow.navFrames[DeckHandGripSetup] and wow.navFocus == DeckHandGripSetup)
    DeckHand.GripSetup:SetShown(false)
    assert(not wow.navFrames[DeckHandGripSetup])
end

tests["the poll idles while the grips are off, and range needs a target"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 3, name = "Hearth" })
    DeckHand.Grips:SetAction(1, 2, { kind = "spell", id = 51, name = "Frostbolt" })
    DeckHand.Grips:SetEnabled(false)
    wow.pad.lt = true
    wow.tick(0.1)
    assert(grip(1).icon.texture == "spell-icon-3", "no updates while off")
    DeckHand.Grips:SetEnabled(true)
    wow.pad.lt = false
    assert(DeckHand.Grips:InRange({ kind = "spell", id = 51 }) == nil, "no target: nothing to check")
end

tests["macros: stance/form, values and existing spellings"] = function()
    boot(DEFAULT_CVARS)
    local m = DeckHand.MacroModel
    local set = { conds = { "nostance:1", "form" } }
    local i, name, negated, values = m.FindCondition(set, "stance")
    assert(i == 1 and name == "stance" and negated and values[1] == "1")
    m.SetConditionParts(set, "stance", "no", { "1", "2" })
    assert(set.conds[1] == "nostance:1/2", set.conds[1])
    local legacy = { conds = { "form:1" } }
    m.SetConditionParts(legacy, "stance", "no", { "1" })
    assert(legacy.conds[1] == "noform:1", "keeps the macro's own spelling")
    assert(m.FindCondition({ conds = { "btn:2" } }, "button"), "btn is button")
    assert(m.FindCondition({ conds = { "modifier:alt" } }, "mod"), "modifier is mod")
end

tests["macro editor: change a condition instead of adding another"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    tap(_G.DeckHandMacroAddLine)
    E():SetConditionText("nostance:1")
    local set = E().state.macro.lines[1].options[1].sets[1]
    -- the Stance / form entry shows and changes the existing one
    tap(_G.DeckHandMacroConditions)
    local stance
    for i = 1, 14 do
        local r = _G["DeckHandChoiceRow" .. i]
        if r.item and r.item.text and r.item.text:find("Stance", 1, true) then stance = r end
    end
    assert(stance.item.text == "Stance / form: No (1)", stance.item.text)
    tap(stance)
    local yes, two
    for i = 1, 14 do
        local r = _G["DeckHandChoiceRow" .. i]
        if r.item and r.item.text == "Yes" then yes = r end
        if r.item and r.item.text == "2" then two = r end
    end
    tap(yes)
    assert(#set.conds == 1 and set.conds[1] == "stance:1", table.concat(set.conds, ","))
    tap(two)
    assert(set.conds[1] == "stance:1/2", set.conds[1])
    assert(_G.DeckHandChoiceList:IsShown(), "stays open while ticking")
end

tests["macro editor: text boxes follow the line, not the last thing typed"] = function()
    boot(DEFAULT_CVARS)
    openMacros()
    tap(_G.DeckHandMacroAddLine)
    local box = _G.DeckHandMacroConditionText
    box:SetFocus()
    box:SetText("harm")
    box.scripts.OnTextChanged(box, true)
    tap(_G.DeckHandMacroAddLine)                       -- a new line: empty box
    assert(box.text == "" and not box:HasFocus(), box.text)
    E():SelectLine(1)
    assert(box.text == "harm")
end

tests["grips look pressed while held, using the crossbar's border swap"] = function()
    boot(DEFAULT_CVARS)
    local b = grip(1)
    assert(b:GetNormalTexture().atlas == "gamepad-actionbar-squareslot-border-normal")
    assert(b:GetPushedTexture().atlas == "gamepad-actionbar-squareslot-border-pressed")
    assert(b:GetPushedTexture().layer == "OVERLAY", "drawn above the icon, where the border is")
    b.hooks.PreClick(b, "LeftButton", true)          -- grip pressed
    assert(b:GetButtonState() == "PUSHED")
    b.hooks.PreClick(b, "LeftButton", false)         -- released
    assert(b:GetButtonState() == "NORMAL")
    b.hooks.PreClick(b, "LeftButton", true)
    b:Hide()                                          -- crossbar hidden mid-press
    assert(b:GetButtonState() == "NORMAL", "never stuck pressed")
end

tests["grips follow spell overrides, like Stealth turning into its cancel"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 1784, name = "Stealth" })
    assert(grip(1):GetAttribute("dh-value1") == 1784)
    wow.overrides[1784] = 1785                         -- stealthed: the game overrides it
    wow.fire("UPDATE_SHAPESHIFT_FORM")
    assert(grip(1):GetAttribute("dh-value1") == 1785, "pressing it again casts the override")
    assert(grip(1).icon.texture == "spell-icon-1785", "shows the override's icon")
    wow.overrides[1784] = nil
    wow.combat = true
    wow.fire("UNIT_AURA", "player")
    assert(grip(1):GetAttribute("dh-value1") == 1785, "can't change in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    assert(grip(1):GetAttribute("dh-value1") == 1784, "follows once combat ends")
end

tests["pressing Stealth again while stealthed cancels it"] = function()
    boot(DEFAULT_CVARS)
    casts = {}
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 1784, name = "Stealth" })
    DeckHand.Grips:SetAction(2, 1, { kind = "spell", id = 5171, name = "Slice and Dice" })
    wow.auras[5171] = true                              -- already up before stealth
    wow.fire("UNIT_AURA", "player")
    press(1)
    assert(casts[1] == "spell:1784", casts[1])
    wow.stealthed, wow.auras[1784] = true, true         -- Stealth went up
    wow.fire("UPDATE_STEALTH")
    press(1)
    press(2)
    assert(casts[2] == "cancelaura:Stealth", casts[2])
    assert(casts[3] == "spell:5171", "other buffs aren't cancelled: " .. casts[3])
    wow.stealthed, wow.auras[1784] = false, nil
    wow.fire("UPDATE_STEALTH")
    press(1)
    assert(casts[4] == "spell:1784", "casts again once out of stealth")
    wow.combat = true                                   -- remembered, works in combat too
    wow.stealthed = true
    press(1)
    assert(casts[5] == "cancelaura:Stealth")
end

tests["a pinned rank isn't overridden into another rank"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 50, name = "Frostbolt", pinned = true })
    wow.overrides[50] = 51                              -- the game points rank 1 at rank 2
    wow.fire("UPDATE_SHAPESHIFT_FORM")
    assert(grip(1):GetAttribute("dh-value1") == 50)
end

tests["grips show active, equipped, proc glow and charges like action buttons"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    DeckHand.Grips:SetAction(2, 1, { kind = "item", id = 6948, name = "Hearthstone" })
    wow.current[51], wow.procs[51], wow.charges[51] = true, true, { currentCharges = 2, maxCharges = 3 }
    wow.equipped[6948] = true
    wow.fire("ACTIONBAR_UPDATE_STATE")
    assert(grip(1).checked:IsShown(), "active")
    assert(grip(1).procGlow:IsShown() and grip(1).procGlow.ProcStartAnim:IsPlaying(), "proc glow")
    assert(grip(1).count.text == "2", "charges")
    assert(grip(2).equipped:IsShown(), "equipped")
    wow.current[51], wow.procs[51] = nil, nil
    wow.fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 51)
    assert(not grip(1).checked:IsShown() and not grip(1).procGlow:IsShown())
end

tests["/dh setup toggles the grid"] = function()
    boot(DEFAULT_CVARS)
    slash("setup")
    assert(DeckHandGripSetup:IsShown())
    slash("setup")
    assert(not DeckHandGripSetup:IsShown())
end

-- Settings page ---------------------------------------------------------------

local function setting(name)
    local s = wow.settings["DECKHAND_" .. name]
    assert(s, "missing setting DECKHAND_" .. name)
    return s
end

tests["settings page is registered under AddOns"] = function()
    boot(DEFAULT_CVARS)
    assert(wow.addonCategory and wow.addonCategory.name == "DeckHand")
    for _, name in ipairs({ "GRIPS_ENABLED", "GRIPS_SETUP", "GRIPS_GAP", "GRIPS_HEIGHT",
                            "GRIPS_SCALE", "TESTER_SHOWN", "TESTER_LOCKED" }) do
        assert(setting(name).kind, name .. " has no control")
    end
    assert(#wow.buttons == 1)
    assert(wow.addonCategories[2].name == "DeckHand Macros", "its own entry, no [+] to expand")
    assert(setting("MACROS_SHOWN").kind == "checkbox")
end

tests["grip setup and the macro editor open on their own tabs"] = function()
    boot(DEFAULT_CVARS)
    setting("MACROS_SHOWN").set(true)
    assert(_G.DeckHandMacroPane:IsShown() and setting("MACROS_SHOWN").get() == true)
    assert(setting("GRIPS_SETUP").get() == false)
    setting("MACROS_SHOWN").set(false)
    setting("GRIPS_SETUP").set(true)
    assert(_G.DeckHandGripsPane:IsShown() and not _G.DeckHandMacroPane:IsShown(), "grips, not macros")
end

tests["settings control the grips"] = function()
    boot(DEFAULT_CVARS)
    setting("GRIPS_ENABLED").set(false)
    assert(wow.bindings.F6 == nil and setting("GRIPS_ENABLED").get() == false)
    setting("GRIPS_SETUP").set(true)
    assert(setting("GRIPS_SETUP").get() == true)
    setting("GRIPS_GAP").set(40)
    assert(DeckHandDB.grips.gap == 40)
    assert(setting("GRIPS_SCALE").options.formatter(120) == "120%")
    setting("GRIPS_SCALE").set(120)
    assert(DeckHandDB.grips.scale == 1.2 and setting("GRIPS_SCALE").get() == 120)
end

tests["settings control the tester"] = function()
    boot(DEFAULT_CVARS)
    setting("TESTER_SHOWN").set(false)
    assert(not tester():IsShown() and setting("TESTER_SHOWN").get() == false)
    setting("TESTER_LOCKED").set(true)
    assert(tester().mouse == false)
    DeckHandDB.tester.point = { "LEFT", "UIParent", "LEFT", 1, 2 }
    wow.buttons[1].click()
    assert(DeckHandDB.tester.point[1] == "TOP")
end

tests["/dh opens the settings page, but not in combat"] = function()
    boot(DEFAULT_CVARS)
    slash("")
    assert(wow.opened == 42)
    wow.opened = nil
    wow.combat = true
    slash("")
    assert(wow.opened == nil)
end

-- ---------------------------------------------------------------------------

local names = {}
for name in pairs(tests) do names[#names + 1] = name end
table.sort(names)

local failed = 0
for _, name in ipairs(names) do
    local ok, err = pcall(tests[name])
    if ok then
        io.write("ok   ", name, "\n")
    else
        failed = failed + 1
        io.write("FAIL ", name, "\n     ", tostring(err), "\n")
    end
end

io.write(string.format("\n%d passed, %d failed\n", #names - failed, failed))
os.exit(failed == 0 and 0 or 1)
