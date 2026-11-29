-- DeckHand: slash commands (/deckhand or /dh). Everything here is also on
-- the settings page, so the keyboard is never required.

local _, DH = ...

local function showHelp()
    DH:Print("commands:")
    print("  /dh - open DeckHand settings (also under Options > AddOns)")
    print("  /dh setup - show or hide the DeckHand window")
    print("  /dh macros - open the macro editor")
    print("  /dh show | hide - toggle the grip tester")
    print("  /dh lock | unlock - lock or move the grip tester")
    print("  /dh reset - move the grip tester back to default")
end

local function refreshOptions()
    if DH.Options and DH.Options.category then DH.Options.Refresh() end
end

local function setTester(field, value, message)
    DH.db.tester[field] = value
    DH.GripTester:ApplySettings()
    refreshOptions()
    if message then DH:Print(message) end
end

local commands = {}

commands.help = showHelp

commands.options = function()
    if not DH.Options:Open() then
        DH:Print("open Options > AddOns > DeckHand (not available in combat)")
    end
end
commands.config = commands.options

commands.setup = function()
    DH.GripSetup:SetShown(not DH.GripSetup:IsShown())
    refreshOptions()
end

commands.macros = function() DH.GripSetup:ShowTab(2) end
commands.macro = commands.macros

commands.show = function() setTester("shown", true) end
commands.hide = function() setTester("shown", false) end
commands.lock = function() setTester("locked", true, "grip tester locked") end
commands.unlock = function() setTester("locked", false, "grip tester unlocked, drag it where you want it") end

commands.reset = function()
    DH.GripTester:ResetPosition()
    DH:Print("grip tester position reset")
end

SLASH_DECKHAND1 = "/deckhand"
SLASH_DECKHAND2 = "/dh"
SlashCmdList.DECKHAND = function(msg)
    local cmd = (msg or ""):match("^%s*(%S*)")
    cmd = (cmd or ""):lower()
    if cmd == "" then cmd = "options" end
    local fn = commands[cmd]
    if fn then
        fn()
    else
        showHelp()
    end
end
