-- DeckHand: slash commands (/deckhand or /dh).

local _, DH = ...

local function showStatus()
    local M = DH.Modifiers
    DH:Print("v%s", DH.version)
    for _, key in ipairs(M.KEYS) do
        local saved = DH.db.modifiers and DH.db.modifiers[key] or "?"
        local live = M:GetCurrent(key)
        local note = (saved ~= live) and string.format(" (live: %s)", live) or ""
        DH:Print("  %s = %s%s", key, saved, note)
    end
    DH:Print("  Managing modifiers: %s", DH.db.manageModifiers and "on" or "off")
end

local function refreshOptions()
    if DH.Options and DH.Options.category then DH.Options.Refresh() end
end

local function showHelp()
    DH:Print("commands:")
    print("  /dh - open DeckHand settings (also under Options > AddOns)")
    print("  /dh status - show current modifier setup")
    print("  /dh preset <name> - apply a preset:")
    for _, name in ipairs({ "triggers", "grips", "blizzard" }) do
        print(string.format("      %s - %s", name, DH.Modifiers.PRESET_HELP[name]))
    end
    print("  /dh set <shift|ctrl|alt> <button|none> - e.g. /dh set alt PADRSHOULDER")
    print("  /dh manage <on|off> - let DeckHand re-apply modifiers at login")
    print("  /dh show | hide - toggle the modifier indicator")
    print("  /dh lock | unlock - lock or move the indicator")
    print("  /dh scale <0.5-2> - indicator size")
    print("  /dh reset - move the indicator back to default")
end

local KEY_ALIASES = { shift = "Shift", ctrl = "Ctrl", control = "Ctrl", alt = "Alt" }

local commands = {}

commands.status = showStatus
commands.help = showHelp

commands.options = function()
    if not DH.Options:Open() then
        DH:Print("settings page not available, use /dh help")
    end
end
commands.config = commands.options

commands.preset = function(name)
    name = name and name:lower()
    if DH.Modifiers:ApplyPreset(name) then
        DH:Print("preset '%s' applied: %s", name, DH.Modifiers.PRESET_HELP[name])
        refreshOptions()
    else
        DH:Print("unknown preset. Try: triggers, grips, blizzard")
    end
end

commands.set = function(args)
    local which, button = (args or ""):match("^(%S+)%s+(%S+)$")
    local key = which and KEY_ALIASES[which:lower()]
    if not key then
        DH:Print("usage: /dh set <shift|ctrl|alt> <button|none>")
        return
    end
    if not DH.Modifiers:IsValidButton(button) then
        DH:Print("unknown button '%s'. Examples: PADLTRIGGER, PADRSHOULDER, NONE", button)
        return
    end
    DH.db.manageModifiers = true
    local applied = DH.Modifiers:Set(key, button)
    DH:Print("%s = %s", key, applied)
    refreshOptions()
end

commands.manage = function(arg)
    arg = arg and arg:lower()
    if arg == "on" then
        DH.db.manageModifiers = true
        DH.Modifiers:Apply()
    elseif arg == "off" then
        DH.db.manageModifiers = false
    else
        DH:Print("usage: /dh manage <on|off>")
        return
    end
    DH:Print("managing modifiers: %s", arg)
    refreshOptions()
end

commands.show = function()
    DH.db.indicator.shown = true
    DH.Indicator:ApplySettings()
end

commands.hide = function()
    DH.db.indicator.shown = false
    DH.Indicator:ApplySettings()
end

commands.lock = function()
    DH.db.indicator.locked = true
    DH.Indicator:ApplySettings()
    DH:Print("indicator locked")
end

commands.unlock = function()
    DH.db.indicator.locked = false
    DH.Indicator:ApplySettings()
    DH:Print("indicator unlocked, drag it where you want it")
end

commands.scale = function(arg)
    local n = tonumber(arg)
    if not n or n < 0.5 or n > 2 then
        DH:Print("usage: /dh scale <0.5-2>")
        return
    end
    DH.db.indicator.scale = n
    DH.Indicator:ApplySettings()
end

commands.reset = function()
    DH.Indicator:ResetPosition()
    DH:Print("indicator position reset")
end

SLASH_DECKHAND1 = "/deckhand"
SLASH_DECKHAND2 = "/dh"
SlashCmdList.DECKHAND = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "" then cmd = "options" end
    local fn = commands[cmd]
    if fn then
        fn(rest ~= "" and rest or nil)
    else
        showHelp()
    end
end
