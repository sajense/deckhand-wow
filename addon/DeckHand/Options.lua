-- DeckHand: in-game settings page (Options → AddOns → DeckHand).
-- Uses Blizzard's own settings controls, so it works with gamepad
-- navigation just like the rest of the options menu.

local _, DH = ...
local O = DH:RegisterModule("Options", {})
DH.Options = O

local VAR_PREFIX = "DECKHAND_"
local function var(name) return VAR_PREFIX .. name end

function O.Refresh()
    Settings.NotifyUpdate(var("GRIPS_ENABLED"))
    Settings.NotifyUpdate(var("GRIPS_SETUP"))
    Settings.NotifyUpdate(var("TESTER_SHOWN"))
    Settings.NotifyUpdate(var("TESTER_LOCKED"))
end

local function checkbox(category, key, label, default, get, set, tooltip)
    local setting = Settings.RegisterProxySetting(category, var(key),
        Settings.VarType.Boolean, label, default, get, set)
    Settings.CreateCheckbox(category, setting, tooltip)
    return setting
end

function O:Build()
    if self.category or not Settings or not Settings.RegisterVerticalLayoutCategory then
        return
    end
    local T = DH.GripTester
    local G = DH.Grips
    local category = Settings.RegisterVerticalLayoutCategory("DeckHand")
    self.category = category

    -- Grips -----------------------------------------------------------------

    checkbox(category, "GRIPS_ENABLED", "Use back grips", true,
        function() return DH.db.grips.enabled end,
        function(value) G:SetEnabled(value) end,
        "L4, R4, L5 and R5 cast the spells you put on them. Hold LT, RT or "
        .. "both while pressing a grip for its other layers. Needs DeckHand's "
        .. "Steam Input template (installed from the DeckHand Decky plugin).")

    checkbox(category, "GRIPS_SETUP", "Show grip setup", false,
        function() return DH.GripSetup:IsShown() end,
        function(value) DH.GripSetup:SetShown(value) end,
        "Opens a grid of all 16 grip slots (4 grips x alone/LT/RT/LT+RT). "
        .. "Drag spells, items or macros onto it with the touchscreen or trackpad.")

    local function slider(key, label, default, min, max, step, field, fmt, tooltip)
        local setting = Settings.RegisterProxySetting(category, var(key),
            Settings.VarType.Number, label, default,
            function() return DH.db.grips[field] end,
            function(value)
                DH.db.grips[field] = value
                G:Refresh()
            end)
        local options = Settings.CreateSliderOptions(min, max, step)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, fmt)
        Settings.CreateSlider(category, setting, options, tooltip)
    end
    slider("GRIPS_SPREAD", "Grip distance from crossbar", 300, 150, 600, 10, "spread", nil,
        "How far left and right of the crossbar's centre the grip buttons sit.")
    slider("GRIPS_HEIGHT", "Grip height", 70, 0, 400, 10, "height", nil,
        "How high above the bottom of the crossbar the grip buttons sit.")
    slider("GRIPS_SCALE", "Grip button size", 1, 0.6, 1.6, 0.1, "scale", function(value)
        return string.format("%d%%", math.floor(value * 100 + 0.5))
    end)

    -- Grip tester -------------------------------------------------------------

    checkbox(category, "TESTER_SHOWN", "Show grip tester", true,
        function() return DH.db.tester.shown end,
        function(value)
            DH.db.tester.shown = value
            T:ApplySettings()
        end,
        "Lights up L4, R4, L5 and R5 while held (keys F13-F16 from DeckHand's "
        .. "Steam Input template) and shows the last key WoW received.")

    checkbox(category, "TESTER_LOCKED", "Lock grip tester position", false,
        function() return DH.db.tester.locked end,
        function(value)
            DH.db.tester.locked = value
            T:ApplySettings()
        end,
        "Unlock to drag the tester with the touchscreen or trackpad.")

    local reset = CreateSettingsButtonInitializer("", "Reset tester position",
        function() T:ResetPosition() end,
        "Move the grip tester back to its default spot.", true)
    SettingsPanel:GetLayout(category):AddInitializer(reset)

    Settings.RegisterAddOnCategory(category)
end

function O:Open()
    -- Opening the settings panel from add-on code is restricted in combat.
    if not self.category or InCombatLockdown() then
        return false
    end
    Settings.OpenToCategory(self.category:GetID())
    return true
end

function O:OnLogin()
    self:Build()
end
