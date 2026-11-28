-- DeckHand: slash commands (/deckhand or /dh). Everything here is also on
-- the settings page, so the keyboard is never required.

local _, DH = ...

local function showStatus()
    local G = DH.GripBars
    DH:Print("v%s", DH.version)
    for b, info in ipairs(G.BARS) do
        local bar = DH.db.gripBars.bars[b]
        local filled = 0
        if bar then
            for i = 1, G.NUM_SLOTS do
                if bar.slots[i] then filled = filled + 1 end
            end
        end
        DH:Print("  %s bar (%s): %s, %d/%d slots", info.grip, info.mods,
            (bar == nil or bar.enabled) and "on" or "off", filled, G.NUM_SLOTS)
    end
end

local function showHelp()
    DH:Print("commands:")
    print("  /dh - open DeckHand settings (also under Options > AddOns)")
    print("  /dh setup - show or hide all grip bars to set them up")
    print("  /dh status - show grip bar setup")
    print("  /dh show | hide - toggle the modifier indicator")
    print("  /dh lock | unlock - lock or move the indicator")
    print("  /dh reset - move the indicator back to default")
end

local function refreshOptions()
    if DH.Options and DH.Options.category then DH.Options.Refresh() end
end

local commands = {}

commands.status = showStatus
commands.help = showHelp

commands.options = function()
    if not DH.Options:Open() then
        DH:Print("open Options > AddOns > DeckHand (not available in combat)")
    end
end
commands.config = commands.options

commands.setup = function()
    local G = DH.GripBars
    if G:SetSetupShown(not G:IsSetupShown()) then
        DH:Print(G:IsSetupShown()
            and "grip bars shown: drag spells onto them, then /dh setup again to play"
            or "grip bars hidden until you hold a grip")
        refreshOptions()
    end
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
