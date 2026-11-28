-- Minimal stand-in for the WoW client API, enough to load DeckHand outside
-- the game and drive it with events. Not a full emulator: it only covers
-- what DeckHand calls.

local M = {}

M.cvars = {}
M.setCVarCalls = {}
M.frames = {}
M.output = {}
M.combat = false
M.mods = { shift = false, ctrl = false, alt = false }

local function noop() end

local function newRegion(kind)
    local r = { kind = kind, scripts = {}, events = {}, shown = true, points = {} }
    local methods = {}

    function methods:SetScript(name, fn) self.scripts[name] = fn end
    function methods:GetScript(name) return self.scripts[name] end
    function methods:RegisterEvent(e) self.events[e] = true end
    function methods:UnregisterEvent(e) self.events[e] = nil end
    function methods:Show() self.shown = true end
    function methods:Hide() self.shown = false end
    function methods:SetShown(v) self.shown = not not v end
    function methods:IsShown() return self.shown end
    function methods:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function methods:ClearAllPoints() self.points = {} end
    function methods:GetPoint(i)
        local p = self.points[i or 1]
        if not p then return nil end
        return p[1], p[2], p[3], p[4], p[5]
    end
    function methods:SetScale(s) self.scale = s end
    function methods:EnableMouse(v) self.mouse = v end
    function methods:SetText(t) self.text = t end
    function methods:SetTextColor(red, green, blue, alpha) self.color = { red, green, blue, alpha } end
    function methods:CreateFontString()
        return newRegion("FontString")
    end

    return setmetatable(r, {
        __index = function(_, key)
            return methods[key] or noop
        end,
    })
end

function M.install(env)
    env.UIParent = newRegion("Frame")

    env.CreateFrame = function(kind, name)
        local f = newRegion(kind)
        f.name = name
        M.frames[#M.frames + 1] = f
        if name then env[name] = f end
        return f
    end

    env.C_CVar = {
        GetCVar = function(name) return M.cvars[name] end,
        SetCVar = function(name, value)
            M.cvars[name] = value
            M.setCVarCalls[#M.setCVarCalls + 1] = { name, value }
            return true
        end,
    }

    env.C_AddOns = {
        GetAddOnMetadata = function(_, field)
            if field == "Version" then return "test" end
        end,
    }

    -- Settings panel (Blizzard_Settings_Shared), reduced to what DeckHand uses.
    M.settings = {}          -- variable -> { name, default, get, set, options, kind }
    M.notified = {}
    M.opened = nil
    M.buttons = {}
    M.addonCategory = nil
    local category = { GetID = function() return 42 end }
    local function control(kind)
        return function(_, setting, options, tooltip)
            setting.kind, setting.options, setting.tooltip = kind, options, tooltip
            return {}
        end
    end
    env.Settings = {
        VarType = { Boolean = "boolean", String = "string", Number = "number" },
        RegisterVerticalLayoutCategory = function(name)
            category.name = name
            return category
        end,
        RegisterAddOnCategory = function(cat) M.addonCategory = cat end,
        RegisterProxySetting = function(_, variable, varType, name, default, get, set)
            local s = { variable = variable, varType = varType, name = name,
                        default = default, get = get, set = set }
            M.settings[variable] = s
            return s
        end,
        CreateDropdown = control("dropdown"),
        CreateCheckbox = function(cat, setting, tooltip) return control("checkbox")(cat, setting, nil, tooltip) end,
        CreateSlider = control("slider"),
        CreateControlTextContainer = function()
            local data = {}
            return {
                Add = function(_, value, label) data[#data + 1] = { value = value, label = label } end,
                GetData = function() return data end,
            }
        end,
        CreateSliderOptions = function(minV, maxV, rate)
            return { minValue = minV, maxValue = maxV, rate = rate,
                     SetLabelFormatter = function(self, _, fn) self.formatter = fn end }
        end,
        NotifyUpdate = function(variable) M.notified[#M.notified + 1] = variable end,
        OpenToCategory = function(id) M.opened = id end,
    }
    env.MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
    env.CreateSettingsButtonInitializer = function(_, text, click)
        local b = { text = text, click = click }
        M.buttons[#M.buttons + 1] = b
        return b
    end
    env.SettingsPanel = {
        GetLayout = function() return { AddInitializer = noop } end,
    }

    env.InCombatLockdown = function() return M.combat end
    env.IsShiftKeyDown = function() return M.mods.shift end
    env.IsControlKeyDown = function() return M.mods.ctrl end
    env.IsAltKeyDown = function() return M.mods.alt end

    env.SlashCmdList = {}
    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
        M.output[#M.output + 1] = table.concat(parts, " ")
    end
end

function M.fire(event, ...)
    for _, f in ipairs(M.frames) do
        if f.events[event] and f.scripts.OnEvent then
            f.scripts.OnEvent(f, event, ...)
        end
    end
end

function M.tick(dt)
    for _, f in ipairs(M.frames) do
        if f.shown and f.scripts.OnUpdate then
            f.scripts.OnUpdate(f, dt)
        end
    end
end

function M.reset()
    M.cvars = {}
    M.setCVarCalls = {}
    M.frames = {}
    M.output = {}
    M.combat = false
    M.mods = { shift = false, ctrl = false, alt = false }
end

return M
