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
local function boot(cvars, savedDB)
    wow.reset()
    for k, v in pairs(cvars or {}) do wow.cvars[k] = v end
    wow.install(_G)
    _G.DeckHandDB = savedDB
    _G.DeckHand = nil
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

local function bar(b) return _G["DeckHandGripBar" .. b] end
local function button(b, i) return _G[string.format("DeckHandGrip%dButton%d", b, i)] end

-- Simulate a click going through the secure template: PreClick, the
-- secure action (recorded as a "cast" of whatever type/spell is set),
-- then PostClick.
local casts
local function click(btn)
    if btn.scripts.PreClick then btn.scripts.PreClick(btn, "LeftButton", true) end
    local t = btn:GetAttribute("type")
    if t then casts[#casts + 1] = t .. ":" .. tostring(btn:GetAttribute(t)) end
    if btn.scripts.PostClick then btn.scripts.PostClick(btn, "LeftButton", true) end
end

local tests = {}

tests["four grip bars, hidden until their grip is held"] = function()
    boot(DEFAULT_CVARS)
    for b = 1, 4 do assert(bar(b), "bar " .. b) end
    assert(wow.stateDrivers.DeckHandGripBar1 == "[mod:shift,nomod:ctrl,nomod:alt] show; hide",
        wow.stateDrivers.DeckHandGripBar1)
    assert(wow.stateDrivers.DeckHandGripBar4:find("mod:shift,mod:ctrl", 1, true))
end

tests["D-pad and face buttons are bound per grip, crossbar layout"] = function()
    boot(DEFAULT_CVARS)
    local n = 0
    for _ in pairs(wow.bindings) do n = n + 1 end
    assert(n == 32, "expected 32 bindings, got " .. n)
    assert(wow.bindings["SHIFT-PADDLEFT"] == "DeckHandGrip1Button1")
    assert(wow.bindings["SHIFT-PAD1"] == "DeckHandGrip1Button8", "A = bottom of right diamond")
    assert(wow.bindings["CTRL-PAD4"] == "DeckHandGrip2Button6", "Y = top of right diamond")
    assert(wow.bindings["ALT-PADDUP"] == "DeckHandGrip3Button2")
    assert(wow.bindings["CTRL-SHIFT-PAD2"] == "DeckHandGrip4Button7")
end

tests["old v0.1 modifier settings are removed and no CVars written"] = function()
    boot(DEFAULT_CVARS, { modifiers = { Shift = "NONE" }, manageModifiers = true })
    assert(DeckHandDB.modifiers == nil and DeckHandDB.manageModifiers == nil)
    assert(#wow.setCVarCalls == 0)
end

tests["drop a spell on a slot while setting up"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripBars:SetSetupShown(true)
    assert(wow.stateDrivers.DeckHandGripBar2 == "show")
    wow.cursor = { "spell", 12, "spell", 133 }
    local btn = button(1, 8)
    btn.scripts.OnReceiveDrag(btn)
    assert(btn:GetAttribute("type") == "spell" and btn:GetAttribute("spell") == 133)
    assert(btn.icon.texture == "spell-icon-133")
    assert(wow.cursor == nil, "cursor cleared")
    assert(DeckHandDB.gripBars.bars[1].slots[8].id == 133)
end

tests["click while carrying places instead of casting"] = function()
    boot(DEFAULT_CVARS)
    casts = {}
    DeckHand.GripBars:SetSetupShown(true)
    wow.cursor = { "item", 6948 }
    local btn = button(2, 1)
    click(btn)
    assert(#casts == 0, "should not cast while placing")
    assert(btn:GetAttribute("type") == "item" and btn:GetAttribute("item") == "item:6948")
    click(btn)
    assert(casts[1] == "item:item:6948", "second click uses it")
end

tests["dropping on a filled slot swaps"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripBars:SetSetupShown(true)
    local btn = button(1, 1)
    wow.cursor = { "spell", 1, "spell", 100 }
    btn.scripts.OnReceiveDrag(btn)
    wow.cursor = { "macro", 3 }
    btn.scripts.OnReceiveDrag(btn)
    assert(btn:GetAttribute("type") == "macro" and btn:GetAttribute("macro") == 3)
    assert(wow.cursor[1] == "spell" and wow.cursor[4] == 100, "old spell on cursor")
end

tests["dragging a spell off clears the slot"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripBars:SetSetupShown(true)
    local btn = button(3, 5)
    wow.cursor = { "spell", 1, "spell", 55 }
    btn.scripts.OnReceiveDrag(btn)
    btn.scripts.OnDragStart(btn)
    assert(btn:GetAttribute("type") == nil)
    assert(DeckHandDB.gripBars.bars[3].slots[5] == nil)
    assert(wow.cursor[4] == 55)
end

tests["nothing changes outside setup mode"] = function()
    boot(DEFAULT_CVARS)
    local btn = button(1, 1)
    wow.cursor = { "spell", 1, "spell", 100 }
    btn.scripts.OnReceiveDrag(btn)
    btn.scripts.OnDragStart(btn)
    assert(btn:GetAttribute("type") == nil)
    assert(wow.cursor ~= nil, "cursor untouched")
end

tests["slots are restored at login"] = function()
    boot(DEFAULT_CVARS, { gripBars = { bars = {
        [2] = { enabled = true, slots = { [4] = { kind = "spell", id = 77 } } },
    } } })
    assert(button(2, 4):GetAttribute("spell") == 77)
    assert(button(2, 4).icon.texture == "spell-icon-77")
    assert(DeckHandDB.gripBars.setup == false, "never starts in setup mode")
end

tests["a disabled bar has no bindings and stays hidden"] = function()
    boot(DEFAULT_CVARS)
    DeckHand.GripBars:SetBarEnabled(2, false)
    assert(wow.stateDrivers.DeckHandGripBar2 == "hide")
    assert(wow.bindings["CTRL-PAD1"] == nil)
    assert(wow.bindings["SHIFT-PAD1"] ~= nil)
end

tests["changes in combat wait until combat ends"] = function()
    boot(DEFAULT_CVARS)
    wow.combat = true
    assert(DeckHand.GripBars:SetSetupShown(true) == false, "setup refused in combat")
    DeckHand.GripBars:SetBarEnabled(1, false)   -- would assert in the mock if applied now
    assert(wow.bindings["SHIFT-PAD1"] ~= nil)
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    assert(wow.bindings["SHIFT-PAD1"] == nil)
end

tests["indicator lights up held modifiers"] = function()
    boot(DEFAULT_CVARS)
    local f = _G.DeckHandIndicator
    assert(f and f:IsShown())
    wow.mods.shift = true
    wow.tick(0.1)
    assert(f.slots[1].color[4] == 1, "shift lit")
    assert(f.slots[2].color[4] < 1, "ctrl dim")
    wow.mods.shift = false
    wow.fire("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
    assert(f.slots[1].color[4] < 1)
end

tests["help and status print without errors"] = function()
    boot(DEFAULT_CVARS)
    slash("help")
    slash("status")
    slash("whatever")
    assert(#wow.output > 5)
end

tests["/dh setup toggles setup mode"] = function()
    boot(DEFAULT_CVARS)
    slash("setup")
    assert(DeckHand.GripBars:IsSetupShown())
    slash("setup")
    assert(not DeckHand.GripBars:IsSetupShown())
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
    for _, name in ipairs({ "SETUP", "BAR1", "BAR2", "BAR3", "BAR4", "BAR_SCALE",
                            "BAR_HEIGHT", "INDICATOR_SHOWN", "INDICATOR_LOCKED" }) do
        assert(setting(name).kind, name .. " has no control")
    end
end

tests["settings control the grip bars"] = function()
    boot(DEFAULT_CVARS)
    setting("SETUP").set(true)
    assert(setting("SETUP").get() == true)
    assert(wow.stateDrivers.DeckHandGripBar1 == "show")
    setting("BAR3").set(false)
    assert(setting("BAR3").get() == false)
    assert(wow.bindings["ALT-PAD1"] == nil)
    setting("BAR_HEIGHT").set(300)
    assert(DeckHandDB.gripBars.position[5] == 300)
    setting("BAR_SCALE").set(1.2)
    assert(setting("BAR_SCALE").options.formatter(1.2) == "120%")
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
