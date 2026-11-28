-- DeckHand: core setup, saved settings and the event hub.

local ADDON_NAME, DH = ...
_G.DeckHand = DH

DH.version = (C_AddOns and C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")) or "dev"

local DEFAULTS = {
    blocked = {},         -- last few blocked actions (see Blocked.lua)
    grips = {
        enabled = true,
        gap = 12,         -- distance from the crossbar's buttons
        height = 0,       -- up/down from the crossbar's middle
        scale = 1,
    },
    tester = {
        shown = false,
        locked = false,
        point = { "TOP", "UIParent", "TOP", 0, -140 },
    },
}

-- Saved per character: what's on the grips (spells differ per class).
local CHAR_DEFAULTS = {
    slots = {},           -- [grip][layer] = { kind = "spell"|"item"|"macro", id = n }
}

local function copyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            copyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

function DH:Print(msg, ...)
    print("|cff4fc3f7DeckHand|r: " .. string.format(msg, ...))
end

-- Simple module registry: each module may define OnLoad / OnLogin.
DH.modules = {}
function DH:RegisterModule(name, module)
    self.modules[name] = module
    return module
end

local frame = CreateFrame("Frame")
DH.eventFrame = frame
DH.handlers = {}

function DH:On(event, fn)
    if not self.handlers[event] then
        self.handlers[event] = {}
        frame:RegisterEvent(event)
    end
    table.insert(self.handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
    local list = DH.handlers[event]
    if list then
        for i = 1, #list do list[i](event, ...) end
    end
end)

DH:On("ADDON_LOADED", function(_, name)
    if name ~= ADDON_NAME then return end
    DeckHandDB = DeckHandDB or {}
    -- Data from earlier versions (modifier CVars, grip bars, indicator).
    DeckHandDB.modifiers, DeckHandDB.manageModifiers = nil, nil
    DeckHandDB.gripBars, DeckHandDB.indicator = nil, nil
    -- The grip tester is a setup aid; from v0.3.2 it's off unless turned on.
    if DeckHandDB.tester and not DeckHandDB.testerOffByDefault then
        DeckHandDB.tester.shown = false
    end
    DeckHandDB.testerOffByDefault = true
    -- v0.3.0's tester default sat on top of the crossbar; move it if unchanged.
    local t = DeckHandDB.tester
    if t and t.point and t.point[1] == "CENTER" and t.point[4] == 0 and t.point[5] == -180 then
        t.point = nil
    end
    -- Grip spells used to be account-wide; give them to the first character
    -- that logs in with this version, and start everyone else empty.
    DeckHandCharDB = DeckHandCharDB or {}
    local old = DeckHandDB.grips and DeckHandDB.grips.slots
    if old and next(old) and DeckHandCharDB.slots == nil then
        DeckHandCharDB.slots = old
    end
    if DeckHandDB.grips then DeckHandDB.grips.slots = nil end

    copyDefaults(DEFAULTS, DeckHandDB)
    copyDefaults(CHAR_DEFAULTS, DeckHandCharDB)
    DH.db = DeckHandDB
    DH.charDB = DeckHandCharDB
    for _, module in pairs(DH.modules) do
        if module.OnLoad then module:OnLoad() end
    end
end)

DH:On("PLAYER_LOGIN", function()
    for _, module in pairs(DH.modules) do
        if module.OnLogin then module:OnLogin() end
    end
end)
