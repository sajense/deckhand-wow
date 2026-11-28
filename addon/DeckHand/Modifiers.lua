-- DeckHand: gamepad modifier management.
--
-- WoW never sees the Steam Deck back grips (L4/L5/R4/R5). The trick is to map
-- them to keyboard Shift/Ctrl/Alt in Steam Input. WoW applies real keyboard
-- modifiers to gamepad buttons too, so they stack with any gamepad buttons
-- set to emulate modifiers (e.g. L2/R2). This module keeps those emulation
-- CVars the way you want them, and re-applies them at every login.

local _, DH = ...
local M = DH:RegisterModule("Modifiers", {})
DH.Modifiers = M

M.KEYS = { "Shift", "Ctrl", "Alt" }
M.CVARS = {
    Shift = "GamePadEmulateShift",
    Ctrl  = "GamePadEmulateCtrl",
    Alt   = "GamePadEmulateAlt",
}

M.PRESETS = {
    -- L2/R2 stay modifiers; grips add Alt and combos on top.
    triggers = { Shift = "PADLTRIGGER", Ctrl = "PADRTRIGGER", Alt = "NONE" },
    -- Grips do all modifiers; L2/R2 become normal bindable buttons.
    grips    = { Shift = "NONE", Ctrl = "NONE", Alt = "NONE" },
    -- WoW's own defaults.
    blizzard = { Shift = "PADLTRIGGER", Ctrl = "PADLSHOULDER", Alt = "NONE" },
}

M.PRESET_HELP = {
    triggers = "L2 = Shift, R2 = Ctrl, grips add Alt and combos",
    grips    = "grips only, L2/R2 freed for normal bindings",
    blizzard = "WoW defaults (LT = Shift, LB = Ctrl)",
}

local VALID_BUTTONS = {
    NONE = true,
    PAD1 = true, PAD2 = true, PAD3 = true, PAD4 = true, PAD5 = true, PAD6 = true,
    PADDUP = true, PADDDOWN = true, PADDLEFT = true, PADDRIGHT = true,
    PADLSHOULDER = true, PADRSHOULDER = true,
    PADLTRIGGER = true, PADRTRIGGER = true,
    PADLSTICK = true, PADRSTICK = true,
    PADBACK = true, PADFORWARD = true, PADSOCIAL = true, PADSYSTEM = true,
    PADPADDLE1 = true, PADPADDLE2 = true, PADPADDLE3 = true, PADPADDLE4 = true,
}

local function normalize(value)
    if value == nil or value == "" then return "NONE" end
    return string.upper(tostring(value))
end

function M:IsValidButton(button)
    return VALID_BUTTONS[normalize(button)] == true
end

function M:GetCurrent(key)
    return normalize(C_CVar.GetCVar(self.CVARS[key]))
end

function M:Snapshot()
    local t = {}
    for _, key in ipairs(self.KEYS) do t[key] = self:GetCurrent(key) end
    return t
end

local pending = false

function M:Apply()
    local db = DH.db
    if not db.manageModifiers or not db.modifiers then return end
    if InCombatLockdown() then
        pending = true
        return
    end
    pending = false
    for _, key in ipairs(self.KEYS) do
        local wanted = normalize(db.modifiers[key])
        if self:GetCurrent(key) ~= wanted then
            C_CVar.SetCVar(self.CVARS[key], wanted)
        end
    end
end

function M:Set(key, button)
    button = normalize(button)
    DH.db.modifiers[key] = button
    self:Apply()
    return button
end

function M:ApplyPreset(name)
    local preset = self.PRESETS[name]
    if not preset then return false end
    for _, key in ipairs(self.KEYS) do
        DH.db.modifiers[key] = preset[key]
    end
    DH.db.manageModifiers = true
    self:Apply()
    return true
end

function M:OnLogin()
    -- First run: adopt whatever the player already uses, so installing
    -- DeckHand changes nothing until they pick a preset. Done at login
    -- rather than ADDON_LOADED so account-synced CVars are in place.
    if not DH.db.modifiers then
        DH.db.modifiers = self:Snapshot()
    end
    self:Apply()
end

DH:On("PLAYER_REGEN_ENABLED", function()
    if pending then M:Apply() end
end)
