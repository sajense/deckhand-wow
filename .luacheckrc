std = "lua51"
max_line_length = 120
self = false  -- methods often ignore self

files["addon/DeckHand"] = {
    globals = {
        "DeckHand",
        "DeckHandDB",
        "SLASH_DECKHAND1",
        "SLASH_DECKHAND2",
        "SlashCmdList",
    },
    read_globals = {
        "C_AddOns",
        "C_CVar",
        "CreateFrame",
        "CreateSettingsButtonInitializer",
        "InCombatLockdown",
        "IsAltKeyDown",
        "IsControlKeyDown",
        "IsShiftKeyDown",
        "MinimalSliderWithSteppersMixin",
        "Settings",
        "SettingsPanel",
        "UIParent",
    },
}

files["addon/tests"] = {
    globals = { "DeckHand", "DeckHandDB", "SLASH_DECKHAND1", "SLASH_DECKHAND2", "SlashCmdList", "_G" },
    read_globals = { "DeckHandIndicator" },
}
