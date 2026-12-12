-- Headless tests for Boilerdeck. Run from the repo root:
--   lua addon/tests/run.lua
-- Uses Lua 5.1, the same version WoW embeds.

package.path = "addon/tests/?.lua;" .. package.path
local wow = require("wow_mock")

local ADDON_DIR = "addon/Boilerdeck/"

local function tocFiles()
    local files = {}
    for line in io.lines(ADDON_DIR .. "Boilerdeck.toc") do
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
    _G.Boilerdeck = nil
    _G.GamepadMainActionBarFrame = nil
    _G.SLASH_BOILERDECK1, _G.SLASH_BOILERDECK2 = nil, nil
    local ns = {}
    for _, file in ipairs(tocFiles()) do
        local chunk = assert(loadfile(ADDON_DIR .. file))
        chunk("Boilerdeck", ns)
    end
    wow.fire("ADDON_LOADED", "Boilerdeck")
    wow.fire("PLAYER_LOGIN")
    return ns
end

local function slash(msg)
    _G.SlashCmdList.BOILERDECK(msg)
end

local DEFAULT_CVARS = {}

local function tester() return _G.BoilerdeckGripTester end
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

local function grip(g) return _G["BoilerdeckGrip" .. g] end
local function setupSlot(g, layer)
    return _G[string.format("BoilerdeckGripSetupSlot%d_%d", g, layer)]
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
    assert(wow.bindings.F6 == "BoilerdeckGrip1" and wow.bindings.F7 == "BoilerdeckGrip2")
    assert(wow.bindings.F8 == "BoilerdeckGrip3" and wow.bindings.F9 == "BoilerdeckGrip4")
    assert(grip(1).template == "SecureActionButtonTemplate")
    assert(grip(1):GetAttribute("dh-lt") == 7 and grip(1):GetAttribute("dh-rt") == 8)
end

tests["the triggers pick the layer when a grip is pressed"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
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
    Boilerdeck.GripSetup:SetShown(true)
    drop(3, 1, { "spell", 1, "spell", 11 })
    drop(3, 2, { "spell", 1, "spell", 22 })
    assert(grip(3).icon.texture == "spell-icon-11")
    wow.pad.lt = true
    wow.tick(0.1)
    assert(grip(3).icon.texture == "spell-icon-22")
end

tests["setup: swap, drag off, and the grid shows icons"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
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
    Boilerdeck.GripSetup:SetShown(true)
    wow.combat = true
    drop(1, 1, { "spell", 1, "spell", 100 })
    assert(DeckHandCharDB.slots[1][1] == nil)
    assert(wow.cursor ~= nil, "cursor kept")
end

tests["turning grips off removes bindings, after combat if needed"] = function()
    boot(DEFAULT_CVARS)
    wow.combat = true
    Boilerdeck.Grips:SetEnabled(false)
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
local function spellButton(i) return _G["BoilerdeckGripSetupSpell" .. i] end

tests["setup lists castable spells only"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    local spells = Boilerdeck.GripSetup.spells
    assert(#spells == 44, "2 general + Frostbolt (one entry) + flyout portal + 40 class, got " .. #spells)
    for _, sp in ipairs(spells) do
        assert(sp.id ~= 2 and sp.id ~= 900 and sp.id ~= 901, "skipped passive/hidden/off-spec")
    end
    assert(spellButton(1).icon.texture == "icon-1")
end

tests["tap a slot, then tap a spell"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    tap(setupSlot(2, 3))                         -- R4 with RT
    tap(spellButton(2))                          -- Hearth (id 3)
    assert(DeckHandCharDB.slots[2][3].id == 3)
    assert(grip(2):GetAttribute("dh-type3") == "spell" and grip(2):GetAttribute("dh-value3") == 3)
    local sel = Boilerdeck.GripSetup.selected
    assert(sel[1] == 2 and sel[2] == 3, "stays on the slot just set")
end

tests["clear the selected slot"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    tap(setupSlot(1, 1))
    tap(spellButton(1))
    tap(setupSlot(1, 1))
    Boilerdeck.GripSetup:ClearSelected()
    assert(DeckHandCharDB.slots[1][1] == nil)
end

tests["spell list pages"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    Boilerdeck.GripSetup:SetPage(2)
    assert(spellButton(1).spell.id == 127, "page 2 starts at the 31st spell")
    Boilerdeck.GripSetup:SetPage(9)
    assert(Boilerdeck.GripSetup.page == 2, "clamped to the last page")
    assert(not spellButton(15):IsShown(), "only 14 spells on page 2")
end

tests["tapping a spell in combat changes nothing"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    wow.combat = true
    tap(spellButton(1))
    assert(DeckHandCharDB.slots[1][1] == nil)
end

tests["the tester shows what a grip press did"] = function()
    boot(DEFAULT_CVARS)
    slash("show")
    Boilerdeck.GripSetup:SetShown(true)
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
    Boilerdeck.GripSetup:SetShown(true)
    assert(not tester():IsShown())
    Boilerdeck.GripSetup:SetShown(false)
    assert(tester():IsShown())
end

tests["setup slots use the crossbar's square art and mark the selection"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    assert(setupSlot(1, 1).border.atlas == "gamepad-actionbar-squareslot-border-selected")
    assert(setupSlot(1, 2).border.atlas == "gamepad-actionbar-squareslot-border-normal")
    tap(setupSlot(3, 4))
    assert(setupSlot(3, 4).border.atlas == "gamepad-actionbar-squareslot-border-selected")
    assert(setupSlot(1, 1).border.atlas == "gamepad-actionbar-squareslot-border-normal")
end

tests["the Boilerdeck window has no gold focus glow"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    local glow = CreateFrame("Frame")
    local f = _G.BoilerdeckGripSetup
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
    Boilerdeck.GripSetup:SetShown(true)
    local frost
    for _, sp in ipairs(Boilerdeck.GripSetup.spells) do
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
    Boilerdeck.Grips:Refresh()
    learn(52, "Frostbolt", 3)
    assert(DeckHandCharDB.slots[1][1].id == 52, "upgraded to rank 3")
    assert(grip(1):GetAttribute("dh-value1") == 52)
end

tests["a pinned rank stays put (downranking)"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    tap(setupSlot(1, 1))
    DeckHandCharDB.slots[1][1] = nil
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 50, name = "Frostbolt" })
    Boilerdeck.GripSetup:Select(1, 1)
    Boilerdeck.GripSetup:TogglePinned()
    assert(DeckHandCharDB.slots[1][1].pinned and DeckHandCharDB.slots[1][1].id == 50)
    learn(52, "Frostbolt", 3)
    assert(DeckHandCharDB.slots[1][1].id == 50, "pinned rank 1 not upgraded")
    Boilerdeck.GripSetup:TogglePinned()
    assert(DeckHandCharDB.slots[1][1].id == 52, "unpinned: back to highest")
end

tests["new ranks learned in combat apply after combat"] = function()
    boot(DEFAULT_CVARS)
    DeckHandCharDB.slots[2] = { [3] = { kind = "spell", id = 50, name = "Frostbolt" } }
    Boilerdeck.Grips:Refresh()
    wow.combat = true
    learn(53, "Frostbolt", 4)
    assert(DeckHandCharDB.slots[2][3].id == 50)
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    assert(DeckHandCharDB.slots[2][3].id == 53)
end

tests["the setup panel joins gamepad navigation while open"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    assert(wow.navFrames[BoilerdeckGripSetup], "registered with FrameControlsManager")
    Boilerdeck.GripSetup:SetShown(false)
    assert(not wow.navFrames[BoilerdeckGripSetup], "released on close")
end

tests["grip spells are per character"] = function()
    -- Character A sets L4.
    boot(DEFAULT_CVARS)
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 3, name = "Hearth" })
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
    local f = Boilerdeck.CastAnim.eventFrame
    f.scripts.OnEvent(f, event, "player", "cast-guid", spellID)
end

tests["grips play the crossbar's cast animation"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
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
    Boilerdeck.Grips:SetAction(2, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    wow.cast = { 0, 1000 }
    castEvent("UNIT_SPELLCAST_START", 50)       -- rank 1 cast from elsewhere
    assert(grip(2).castAnim:IsShown())
end

tests["channels drain from the right; interrupts stop without a burst"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.Grips:SetAction(3, 1, { kind = "spell", id = 3, name = "Hearth" })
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
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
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
        local b = _G["BoilerdeckGripRankPickerButton" .. i]
        if b and b:IsShown() and b.rankText.text == rank then return b end
    end
end

tests["spells with several ranks pop out their ranks, highest first"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    tap(setupSlot(1, 1))
    tap(findSpell("Frostbolt"))
    assert(BoilerdeckGripRankPicker:IsShown(), "flyout open")
    assert(BoilerdeckGripRankPickerButton1.rankText.text == 2 and BoilerdeckGripRankPickerButton2.rankText.text == 1)
    assert(DeckHandCharDB.slots[1][1] == nil, "nothing assigned yet")
    -- each rank has a tooltip saying which rank it is
    BoilerdeckGripRankPickerButton2.scripts.OnEnter(BoilerdeckGripRankPickerButton2)
    assert(wow.tooltip.spell == 50 and wow.tooltip.lines[1]:find("Rank 1 - pinned", 1, true))
    tap(rankButton(1))
    local a = DeckHandCharDB.slots[1][1]
    assert(a.id == 50 and a.pinned and a.rank == 1, "rank 1, pinned")
    assert(not BoilerdeckGripRankPicker:IsShown(), "flyout closes")
    local selected = BoilerdeckGripSetup.selectedText.text
    assert(selected:find("Rank 1) - pinned", 1, true), selected)
    -- a pinned lower rank survives learning a new rank
    local items = wow.spellbook[1].items
    items[#items + 1] = { 52, "Frostbolt", rank = 3 }
    wow.fire("SPELLS_CHANGED")
    assert(DeckHandCharDB.slots[1][1].id == 50)
end

tests["the rank row takes gamepad focus, and gives it back"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    tap(findSpell("Frostbolt"))
    assert(wow.navFrames[BoilerdeckGripRankPicker] == "popup", "row is a gamepad popup")
    tap(rankButton(1))
    assert(wow.navFrames[BoilerdeckGripRankPicker] == nil, "focus handed back")
    assert(wow.navFrames[BoilerdeckGripSetup], "setup still navigable")
end

tests["tapping the spell again closes its ranks"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    tap(findSpell("Frostbolt"))
    tap(findSpell("Frostbolt"))
    assert(not BoilerdeckGripRankPicker:IsShown())
end

tests["picking the highest rank follows new ranks"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    tap(setupSlot(2, 1))
    tap(findSpell("Frostbolt"))
    BoilerdeckGripRankPickerButton1.scripts.OnEnter(BoilerdeckGripRankPickerButton1)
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
    Boilerdeck.GripSetup:SetShown(true)
    tap(setupSlot(1, 2))
    Boilerdeck.GripSetup.spells = Boilerdeck.GripSetup:CollectSpells()
    Boilerdeck.GripSetup:Refresh()
    tap(findSpell("Frostbolt"))
    tap(rankButton(1))
    assert(DeckHandCharDB.slots[1][2].id == 50, tostring(DeckHandCharDB.slots[1][2].id))
end

tests["ranks are numbered in spellbook order when their text isn't loaded"] = function()
    boot(DEFAULT_CVARS)
    wow.ranksUnloaded = true
    wow.spellText = false
    local spells = Boilerdeck.GripSetup:CollectSpells()
    for _, sp in ipairs(spells) do
        if sp.name == "Frostbolt" then
            assert(#sp.ranks == 2 and sp.ranks[1].id == 50 and sp.ranks[2].rank == 2 and sp.id == 51)
        end
    end
    wow.ranksUnloaded = nil
end

tests["single-rank spells assign straight away"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    tap(setupSlot(3, 1))
    tap(findSpell("Hearth"))
    assert(DeckHandCharDB.slots[3][1].id == 3)
    assert(not (BoilerdeckGripRankPicker and BoilerdeckGripRankPicker:IsShown()))
end

tests["known flyout spells are listed, unknown ones aren't"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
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
    wow.fire("ADDON_ACTION_FORBIDDEN", "Boilerdeck", "SomeProtectedThing()")
    wow.fire("ADDON_ACTION_BLOCKED", "OtherAddon", "Nope()")
    assert(#DeckHandDB.blocked == 1)
    assert(DeckHandDB.blocked[1].func == "SomeProtectedThing()" and DeckHandDB.blocked[1].combat)
    assert(wow.output[#wow.output]:find("SomeProtectedThing", 1, true))
end

tests["cast animation is anchored to itself, not the secure grip button"] = function()
    boot(DEFAULT_CVARS)
    local anim = grip(1).castAnim
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    wow.cast = { 0, 1000 }
    local f = Boilerdeck.CastAnim.eventFrame
    f.scripts.OnEvent(f, "UNIT_SPELLCAST_START", "player", "g", 51)
    local regions = { anim.Fill.InnerGlowTexture, anim.Fill.CastFill, anim.Fill.FillMask, anim.EndBurst.EndMask }
    for _, region in ipairs(regions) do
        for _, pt in ipairs(region.points) do
            assert(pt[2] ~= grip(1), "anchored to the protected grip button")
        end
    end
end

tests["the cast animation finishes with Boilerdeck's own handlers"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    local anim = grip(1).castAnim
    wow.cast = { 0, 1000 }
    local f = Boilerdeck.CastAnim.eventFrame
    f.scripts.OnEvent(f, "UNIT_SPELLCAST_START", "player", "g", 51)
    anim.Fill.CastingAnim:Finish()          -- the fill runs out on its own
    assert(anim.EndBurst:IsShown() and anim.EndBurst.FinishCastAnim:IsPlaying())
    anim.EndBurst.FinishCastAnim:Finish()   -- Blizzard's would call grip:StopSpellCastAnim()
    assert(not anim:IsShown(), "hidden after the burst")
end

tests["grips show a tooltip for the layer you hold"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 3, name = "Hearth" })
    Boilerdeck.Grips:SetAction(1, 3, { kind = "spell", id = 51, name = "Frostbolt" })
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
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    Boilerdeck.Grips:SetAction(1, 2, { kind = "spell", id = 3, name = "Hearth" })
    wow.cast = { 0, 1000 }
    local f = Boilerdeck.CastAnim.eventFrame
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
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 3, name = "Hearth" })
    Boilerdeck.Grips:SetAction(1, 3, { kind = "spell", id = 51, name = "Frostbolt" })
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
    Boilerdeck.GripSetup:SetShown(true)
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
    Boilerdeck.GripSetup:SetShown(true)
    wow.fire("PLAYER_REGEN_DISABLED")
    assert(not Boilerdeck.GripSetup:IsShown())
    assert(not wow.navFrames[BoilerdeckGripSetup], "gamepad focus handed back")
    wow.combat = true
    Boilerdeck.GripSetup:SetShown(true)
    assert(not Boilerdeck.GripSetup:IsShown())
end

tests["logging in during combat builds the grips after combat"] = function()
    boot(DEFAULT_CVARS, nil, nil, true)
    assert(Boilerdeck.Grips.buttons == nil, "nothing secure built in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    assert(Boilerdeck.Grips.buttons and grip(1), "built after combat")
end

local function chooseCategory(which)
    -- open Blizzard's dropdown the way the menu would: run its generator
    local radios = {}
    local root = { CreateRadio = function(_, label, isSel, setSel, data)
        radios[data] = { label = label, isSel = isSel, setSel = setSel }
    end }
    BoilerdeckGripSetupCategory.menuGen(BoilerdeckGripSetupCategory, root)
    assert(radios.spell and radios.macro and radios.item, "three categories")
    radios[which].setSel(which)
    assert(radios[which].isSel(which))
end

tests["the dropdown switches the list to macros and bag items"] = function()
    boot(DEFAULT_CVARS)
    wow.macros[2] = "Burst"
    Boilerdeck.GripSetup:SetShown(true)
    tap(setupSlot(1, 2))
    chooseCategory("macro")
    assert(spellButton(2).spell.kind == "macro" and spellButton(2).spell.name == "Burst")
    tap(spellButton(2))
    local a = DeckHandCharDB.slots[1][2]
    assert(a.kind == "macro" and a.id == 2 and a.name == "Burst")
    assert(not BoilerdeckGripSetup.pin:IsShown(), "no rank pinning for macros")
    chooseCategory("item")
    local names = {}
    for i = 1, 3 do local b = spellButton(i); if b:IsShown() then names[#names + 1] = b.spell.id end end
    assert(#names == 2, "only usable items (" .. #names .. ")")
    chooseCategory("spell")
    assert(spellButton(1).spell.kind == nil and spellButton(1).spell.ranks, "spells again")
end

tests["a bound potion stays when you run out, showing 0 and dimmed"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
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
    assert(Boilerdeck.Grips.IconFor(DeckHandCharDB.slots[2][1]) == "bag-icon-118", "saved icon when uncached")
    -- tooltip for the item
    grip(2).hooks.OnEnter(grip(2))
    assert(wow.tooltip.item == 118)
end

tests["spells you lack the mana for turn blue"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    wow.oom = 51
    wow.fire("SPELL_UPDATE_USABLE")
    local v = grip(1).icon.vertex
    assert(v[1] == 0.5 and v[3] == 1)
    wow.oom = nil
end

tests["macro tooltips show the macro text"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.Grips:SetAction(1, 1, { kind = "macro", id = 3, name = "macro3" })
    grip(1).hooks.OnEnter(grip(1))
    assert(wow.tooltip.text == "macro3" and wow.tooltip.lines[1] == "/cast macro3")
end

tests["grip badges brighten in range and grey out of range, like the crossbar's"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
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
-- Macros on grips
-- --------------------------------------------------------------------------

tests["a grip whose macro was deleted stays bound but does nothing"] = function()
    boot(DEFAULT_CVARS)
    wow.macroData[6] = { "Burst", 77, "/cast Fireball" }
    Boilerdeck.Grips:SetAction(1, 1, { kind = "macro", id = 6, name = "Burst", icon = 77 })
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

tests["no Blizzard dropdown menus (they taint the crossbar in gamepad mode)"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    tap(_G.BoilerdeckGripSetupCategory)
    for _, f in ipairs(wow.frames) do
        assert(f.kind ~= "DropdownButton", "a Blizzard DropdownButton was created")
    end
end

tests["B closes lists and pop-ups through the navigation close handler"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    tap(_G.BoilerdeckGripSetupCategory)
    local list = _G.BoilerdeckChoiceList
    assert(list:IsShown() and wow.navFrames[list] == "popup", "the list takes gamepad focus")
    assert(list.SmartNavigationCloseHandler(list) == true and not list:IsShown())
    assert(wow.navFrames[list] == nil, "and hands it back")
    assert(_G.BoilerdeckChoiceListClose == nil, "no close button for the D-pad to land on")
end

tests["the Boilerdeck window is one gamepad window, released on close"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    assert(wow.navFrames[BoilerdeckGripSetup] and wow.navFocus == BoilerdeckGripSetup)
    Boilerdeck.GripSetup:SetShown(false)
    assert(not wow.navFrames[BoilerdeckGripSetup])
end

tests["the poll idles while the grips are off, and range needs a target"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 3, name = "Hearth" })
    Boilerdeck.Grips:SetAction(1, 2, { kind = "spell", id = 51, name = "Frostbolt" })
    Boilerdeck.Grips:SetEnabled(false)
    wow.pad.lt = true
    wow.tick(0.1)
    assert(grip(1).icon.texture == "spell-icon-3", "no updates while off")
    Boilerdeck.Grips:SetEnabled(true)
    wow.pad.lt = false
    assert(Boilerdeck.Grips:InRange({ kind = "spell", id = 51 }) == nil, "no target: nothing to check")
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
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 1784, name = "Stealth" })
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
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 1784, name = "Stealth" })
    Boilerdeck.Grips:SetAction(2, 1, { kind = "spell", id = 5171, name = "Slice and Dice" })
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

tests["learning a stealth spell doesn't redo the key bindings mid-press"] = function()
    boot(DEFAULT_CVARS)
    casts = {}
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 1784, name = "Stealth" })
    wow.fire("UNIT_AURA", "player")
    local bindings = wow.bindings
    wow.stealthed, wow.auras[1784] = true, true
    wow.fire("UPDATE_STEALTH")
    assert(wow.bindings == bindings, "bindings left alone while the grip is held")
    press(1)
    assert(casts[1] == "cancelaura:Stealth", casts[1])
end

tests["a stealth spell keeps cancelling after a new rank or a pin"] = function()
    boot(DEFAULT_CVARS)
    casts = {}
    DeckHandCharDB.slots[1] = { [1] = { kind = "spell", id = 51, name = "Frostbolt", stealth = true } }
    Boilerdeck.Grips:Refresh()
    learn(52, "Frostbolt", 3)                           -- stands in for Stealth (Rank 2)
    assert(DeckHandCharDB.slots[1][1].id == 52 and DeckHandCharDB.slots[1][1].stealth, "kept on upgrade")
    Boilerdeck.GripSetup:SetShown(true)
    tap(setupSlot(1, 1))
    Boilerdeck.GripSetup:TogglePinned()
    assert(DeckHandCharDB.slots[1][1].pinned and DeckHandCharDB.slots[1][1].stealth, "kept on pin")
    wow.stealthed = true
    press(1)
    assert(casts[1] == "cancelaura:Frostbolt", casts[1])
end

tests["a pinned rank isn't overridden into another rank"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 50, name = "Frostbolt", pinned = true })
    wow.overrides[50] = 51                              -- the game points rank 1 at rank 2
    wow.fire("UPDATE_SHAPESHIFT_FORM")
    assert(grip(1):GetAttribute("dh-value1") == 50)
end

tests["grips show active, equipped, proc glow and charges like action buttons"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.Grips:SetAction(1, 1, { kind = "spell", id = 51, name = "Frostbolt" })
    Boilerdeck.Grips:SetAction(2, 1, { kind = "item", id = 6948, name = "Hearthstone" })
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

tests["the macro editor has moved to Knotwork"] = function()
    boot(DEFAULT_CVARS)
    Boilerdeck.GripSetup:SetShown(true)
    assert(Boilerdeck.MacroEditor == nil and Boilerdeck.MacroModel == nil)
    assert(_G.BoilerdeckGripSetupTab1 == nil and _G.BoilerdeckGripSetupTab2 == nil, "no tabs")
    assert(_G.BoilerdeckGripsPane:IsShown())
    slash("macros")                                     -- not a command any more: shows help
    assert(wow.output[#wow.output]:find("/bd reset", 1, true))
end

-- The rename (DeckHand -> Boilerdeck) -------------------------------------------

-- addons: other add-ons at file load; later: ones that load after Boilerdeck.
local function bootWith(addons, later)
    wow.reset()
    wow.install(_G)
    for name, a in pairs(addons) do wow.addons[name] = a end
    _G.DeckHandDB, _G.DeckHandCharDB, _G.Boilerdeck = nil, nil, nil
    _G.SLASH_BOILERDECK1, _G.SLASH_BOILERDECK2, _G.SlashCmdList.BOILERDECK = nil, nil, nil
    for g = 1, 4 do _G["BoilerdeckGrip" .. g] = nil end
    _G.BoilerdeckGripHeader = nil
    local ns = {}
    for _, file in ipairs(tocFiles()) do
        assert(loadfile(ADDON_DIR .. file))("Boilerdeck", ns)
    end
    wow.fire("ADDON_LOADED", "Boilerdeck")
    for name, a in pairs(later or {}) do wow.addons[name] = a end
    wow.fire("PLAYER_LOGIN")
    return ns
end

local OLD = { loaded = true, author = "sajense" }

tests["with the old DeckHand folder loading after it, Boilerdeck steps aside"] = function()
    local ns = bootWith({}, { DeckHand = OLD })        -- B loads before D
    assert(ns.dormant, "dormant")
    assert(_G.BoilerdeckGrip1 == nil and _G.BoilerdeckGripHeader == nil, "no second set of grips")
    assert(wow.disabledAddOns[1][1] == "DeckHand" and wow.disabledAddOns[1][2] == UnitGUID("player"),
        "old folder turned off for this character, so the others can still hand over")
    assert(wow.output[#wow.output]:find("/reload", 1, true))
    _G.SlashCmdList.BOILERDECK("setup")                  -- /bd just repeats the handover note
    assert(wow.output[#wow.output]:find("/reload", 1, true))
    wow.fire("BAG_UPDATE_DELAYED")                      -- events are ignored while dormant
end

tests["with the old DeckHand folder loaded first, Boilerdeck steps aside"] = function()
    local ns = bootWith({ DeckHand = OLD })
    assert(ns.dormant and _G.BoilerdeckGrip1 == nil and #wow.disabledAddOns == 1)
end

tests["the card battler Deckhand is left alone"] = function()
    local ns = bootWith({}, { DeckHand = { loaded = true, author = "Spungus" } })
    assert(not ns.dormant and #wow.disabledAddOns == 0)
    assert(_G.BoilerdeckGrip1 and _G.SlashCmdList.BOILERDECK)
end

tests["/bd setup toggles the grid"] = function()
    boot(DEFAULT_CVARS)
    slash("setup")
    assert(BoilerdeckGripSetup:IsShown())
    slash("setup")
    assert(not BoilerdeckGripSetup:IsShown())
end

-- Settings page ---------------------------------------------------------------

local function setting(name)
    local s = wow.settings["BOILERDECK_" .. name]
    assert(s, "missing setting BOILERDECK_" .. name)
    return s
end

tests["settings page is registered under AddOns"] = function()
    boot(DEFAULT_CVARS)
    assert(wow.addonCategory and wow.addonCategory.name == "Boilerdeck")
    for _, name in ipairs({ "GRIPS_ENABLED", "GRIPS_SETUP", "GRIPS_GAP", "GRIPS_HEIGHT",
                            "GRIPS_SCALE", "TESTER_SHOWN", "TESTER_LOCKED" }) do
        assert(setting(name).kind, name .. " has no control")
    end
    assert(#wow.buttons == 1)
    assert(#wow.addonCategories == 1, "the macro editor moved to Knotwork")
    assert(wow.settings.BOILERDECK_MACROS_SHOWN == nil)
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

tests["/bd opens the settings page, but not in combat"] = function()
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
