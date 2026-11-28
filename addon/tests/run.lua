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

local DEFAULT_CVARS = {
    GamePadEmulateShift = "PADLTRIGGER",
    GamePadEmulateCtrl = "PADRTRIGGER",
    GamePadEmulateAlt = "none",
}

-- ---------------------------------------------------------------------------

local tests = {}

tests["first install adopts current settings and changes nothing"] = function()
    boot(DEFAULT_CVARS)
    local m = DeckHandDB.modifiers
    assert(m.Shift == "PADLTRIGGER", m.Shift)
    assert(m.Ctrl == "PADRTRIGGER", m.Ctrl)
    assert(m.Alt == "NONE", "Alt should be normalized to NONE, got " .. tostring(m.Alt))
    assert(#wow.setCVarCalls == 0, "no CVar should be written on first install")
end

tests["grips preset frees the triggers"] = function()
    boot(DEFAULT_CVARS)
    slash("preset grips")
    assert(wow.cvars.GamePadEmulateShift == "NONE")
    assert(wow.cvars.GamePadEmulateCtrl == "NONE")
    -- Alt was already "none"; DeckHand treats that as NONE and skips the write.
    assert(wow.cvars.GamePadEmulateAlt:upper() == "NONE")
end

tests["blizzard preset"] = function()
    boot(DEFAULT_CVARS)
    slash("preset blizzard")
    assert(wow.cvars.GamePadEmulateCtrl == "PADLSHOULDER")
end

tests["unknown preset changes nothing"] = function()
    boot(DEFAULT_CVARS)
    slash("preset banana")
    assert(#wow.setCVarCalls == 0)
end

tests["changes wait until combat ends"] = function()
    boot(DEFAULT_CVARS)
    wow.combat = true
    slash("preset grips")
    assert(wow.cvars.GamePadEmulateShift == "PADLTRIGGER", "must not change in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    assert(wow.cvars.GamePadEmulateShift == "NONE", "should apply after combat")
end

tests["set one modifier"] = function()
    boot(DEFAULT_CVARS)
    slash("set alt padrshoulder")
    assert(wow.cvars.GamePadEmulateAlt == "PADRSHOULDER")
    assert(DeckHandDB.modifiers.Alt == "PADRSHOULDER")
end

tests["set rejects bad input"] = function()
    boot(DEFAULT_CVARS)
    slash("set alt BANANA")
    slash("set nope PAD1")
    slash("set alt")
    assert(#wow.setCVarCalls == 0)
end

tests["saved settings are re-applied at login"] = function()
    local saved = { modifiers = { Shift = "NONE", Ctrl = "NONE", Alt = "NONE" } }
    boot(DEFAULT_CVARS, saved)
    assert(wow.cvars.GamePadEmulateShift == "NONE")
    assert(wow.cvars.GamePadEmulateCtrl == "NONE")
end

tests["manage off leaves CVars alone"] = function()
    local saved = {
        manageModifiers = false,
        modifiers = { Shift = "NONE", Ctrl = "NONE", Alt = "NONE" },
    }
    boot(DEFAULT_CVARS, saved)
    assert(#wow.setCVarCalls == 0)
end

tests["indicator lights up held modifiers"] = function()
    boot(DEFAULT_CVARS)
    local f = _G.DeckHandIndicator
    assert(f, "indicator frame should exist")
    assert(f:IsShown())
    wow.mods.shift = true
    wow.tick(0.1)
    local shift, ctrl = f.slots[1].color, f.slots[2].color
    assert(shift[1] > 0.3 and shift[4] == 1, "shift should be lit")
    assert(ctrl[4] < 1, "ctrl should be dim")
    wow.mods.shift = false
    wow.fire("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
    assert(f.slots[1].color[4] < 1, "shift should go dim on release")
end

tests["indicator hide, lock and scale"] = function()
    boot(DEFAULT_CVARS)
    slash("hide")
    assert(not _G.DeckHandIndicator:IsShown())
    slash("show")
    assert(_G.DeckHandIndicator:IsShown())
    slash("lock")
    assert(_G.DeckHandIndicator.mouse == false)
    slash("scale 1.5")
    assert(_G.DeckHandIndicator.scale == 1.5)
    slash("scale 9")
    assert(_G.DeckHandIndicator.scale == 1.5, "out of range scale ignored")
end

tests["help and status print without errors"] = function()
    boot(DEFAULT_CVARS)
    slash("")
    slash("status")
    slash("whatever")
    assert(#wow.output > 5)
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
