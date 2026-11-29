std = "lua51"
max_line_length = 120
self = false  -- methods often ignore self

files["addon/DeckHand"] = {
    globals = {
        "DeckHand",
        "DeckHandDB",
        "DeckHandCharDB",
        "SLASH_DECKHAND1",
        "SLASH_DECKHAND2",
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
        "C_Container",
        "PanelTemplates_SetNumTabs",
        "PanelTemplates_SetTab",
        "IconDataProviderMixin",
        "IconDataProviderExtraType",
        "CreateAndInitFromMixin",
        "MenuResponse",
        "CreateMacro",
        "EditMacro",
        "DeleteMacro",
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
    },
}

files["addon/tests"] = {
    globals = { "DeckHand", "DeckHandDB", "DeckHandCharDB", "UnitCastingInfo", "SLASH_DECKHAND1", "SLASH_DECKHAND2", "SlashCmdList", "_G" },
    read_globals = { "DeckHandGripTester", "DeckHandGripSetup", "DeckHandGripRankPicker", "DeckHandGripRankPickerButton1", "DeckHandGripRankPickerButton2", "DeckHandGripSetupCategory", "C_GamePad", "UIParent", "CreateFrame" },
}
