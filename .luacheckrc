std = "lua51"
max_line_length = 120
self = false  -- methods often ignore self

files["addon/Boilerdeck"] = {
    globals = {
        "Boilerdeck",
        "DeckHandDB",
        "DeckHandCharDB",
        "SLASH_BOILERDECK1",
        "SLASH_BOILERDECK2",
        "SlashCmdList",
    },
    read_globals = {
        "C_AddOns",
        "C_Flyout",
        "GameTooltip",
        "GetMacroSpell",
        "issecretvalue",
        "C_GamePad",
        "C_Item",
        "C_Spell",
        "C_SpellBook",
        "ClearCursor",
        "ClearOverrideBindings",
        "CreateFrame",
        "CreateSettingsButtonInitializer",
        "ButtonFrameTemplate_HidePortrait",
        "Enum",
        "GamepadMode", -- dh:forever-only
        "GetCursorInfo",
        "GetMacroInfo",
        "GetNumMacros",
        "C_Timer",
        "C_SpellActivationOverlay",
        "C_UnitAuras",
        "IsStealthed",
        "wipe",
        "UnitExists",
        "C_Container",
        "Constants",
        "InCombatLockdown",
        "MinimalSliderWithSteppersMixin",
        "PickupMacro",
        "SecureHandlerWrapScript",
        "SetOverrideBindingClick",
        "Settings",
        "SettingsPanel",
        "UIParent",
        "UnitCastingInfo",
        "UnitChannelInfo",
        "UnitGUID",
    },
}

files["addon/tests"] = {
    globals = { "Boilerdeck", "DeckHandDB", "DeckHandCharDB", "UnitCastingInfo", "SLASH_BOILERDECK1", "SLASH_BOILERDECK2", "SlashCmdList", "_G" },
    read_globals = { "BoilerdeckGripTester", "BoilerdeckGripSetup", "BoilerdeckGripRankPicker", "BoilerdeckGripRankPickerButton1", "BoilerdeckGripRankPickerButton2", "BoilerdeckGripSetupCategory", "C_GamePad", "UIParent", "CreateFrame",
        "IsStealthed", "UnitGUID" },
}
