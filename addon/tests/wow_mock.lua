-- Minimal stand-in for the WoW client API, enough to load Boilerdeck outside
-- the game and drive it with events. Not a full emulator: it only covers
-- what Boilerdeck calls.

local M = {}

M.cvars = {}
M.setCVarCalls = {}
M.frames = {}
M.output = {}
M.combat = false
M.mods = { shift = false, ctrl = false, alt = false }

local function noop() end

local function newRegion(kind)
    local r = { kind = kind, scripts = {}, events = {}, shown = true, points = {}, attributes = {} }
    local methods = {}

    function methods:SetScript(name, fn) self.scripts[name] = fn end
    function methods:GetScript(name) return self.scripts[name] end
    function methods:RegisterEvent(e) self.events[e] = true end
    function methods:RegisterUnitEvent(e) self.events[e] = true end
    function methods:GetWidth() return self.width or 40 end
    function methods:GetFrameLevel() return self.level or 1 end
    function methods:SetFrameLevel(l) self.level = l end
    function methods:GetHeight() return self.height or 40 end
    function methods:UnregisterEvent(e) self.events[e] = nil end
    local function fire(self, name)
        local hooks = rawget(self, "hooks")
        if self.scripts[name] then self.scripts[name](self) end
        if hooks and hooks[name] then hooks[name](self) end
    end
    function methods:Show()
        local was = self.shown
        self.shown = true
        if not was then fire(self, "OnShow") end
    end
    function methods:Hide()
        local was = self.shown
        self.shown = false
        if was then fire(self, "OnHide") end
    end
    function methods:SetShown(v)
        if v then self:Show() else self:Hide() end
    end
    function methods:IsShown() return self.shown end
    function methods:IsVisible()
        local f = self
        while f do
            if not f.shown then return false end
            f = rawget(f, "parent")
        end
        return true
    end
    function methods:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function methods:ClearAllPoints() self.points = {} end
    function methods:GetPoint(i)
        local p = self.points[i or 1]
        if not p then return nil end
        return p[1], p[2], p[3], p[4], p[5]
    end
    function methods:SetScale(s) self.scale = s end
    function methods:EnableKeyboard(v) self.keyboard = v end

    function methods:SetPropagateKeyboardInput(v)
        assert(not M.combat, "SetPropagateKeyboardInput in combat")
        self.propagate = v
    end
    function methods:EnableMouse(v) self.mouse = v end
    function methods:SetText(t) self.text = t end
    function methods:GetText() return self.text or "" end
    function methods:OverrideText(t) self.text = t end
    function methods:SetChecked(v) self.checked = v and true or false end
    function methods:GetChecked() return self.checked end
    function methods:SetID(i) self.id = i end
    function methods:SetButtonState(state) self.buttonState = state end
    function methods:GetButtonState() return self.buttonState or "NORMAL" end
    function methods:SetNormalAtlas(a)
        self.normalTex = rawget(self, "normalTex") or self:CreateTexture()
        self.normalTex.atlas = a
    end
    function methods:SetPushedAtlas(a)
        self.pushedTex = rawget(self, "pushedTex") or self:CreateTexture()
        self.pushedTex.atlas = a
    end
    function methods:GetNormalTexture() return rawget(self, "normalTex") end
    function methods:GetPushedTexture() return rawget(self, "pushedTex") end
    function methods:SetDrawLayer(layer) self.layer = layer end
    function methods:SetFocus() self.focused = true end
    function methods:ClearFocus() self.focused = false end
    function methods:HasFocus() return self.focused == true end
    function methods:GetID() return self.id end
    function methods:SetupMenu(fn) self.menuGen = fn end
    function methods:SetVertexColor(red, green, blue) self.vertex = { red, green, blue } end
    function methods:SetDesaturated(d) self.desaturated = d end
    function methods:SetTextColor(red, green, blue, alpha) self.color = { red, green, blue, alpha } end
    function methods:CreateFontString()
        return newRegion("FontString")
    end
    function methods:CreateTexture()
        return newRegion("Texture")
    end
    function methods:CreateMaskTexture()
        return newRegion("MaskTexture")
    end
    function methods:SetAtlas(a) self.atlas = a end
    function methods:HookScript(name, fn)
        local hooks = rawget(self, "hooks") or {}
        self.hooks = hooks
        hooks[name] = fn
    end
    function methods:SetParent(p) self.parent = p end
    function methods:GetParent() return self.parent end
    function methods:SetTexture(t) self.texture = t end
    function methods:SetAlpha(a) self.alpha = a end
    function methods:SetCooldownFromDurationObject(d) self.cd = d end
    function methods:SetCooldown(start, duration) self.cd = { start, duration } end
    function methods:Clear() self.cd = nil end
    function methods:GetName() return self.name end
    function methods:SetAttribute(k, v)
        self.attributes = self.attributes or {}
        self.attributes[k] = v
    end
    function methods:GetAttribute(k)
        return self.attributes and self.attributes[k]
    end

    return setmetatable(r, {
        -- Unknown methods (Capitalised) are no-ops; unknown fields are nil,
        -- as on real frames.
        __index = function(_, key)
            if methods[key] then return methods[key] end
            if type(key) == "string" and key:match("^%u") then return noop end
            return nil
        end,
    })
end

function M.install(env)
    env.UIParent = newRegion("Frame")
    M.tooltip = { lines = {} }
    env.GameTooltip = {
        SetOwner = function(_, owner) M.tooltip = { owner = owner, lines = {} } end,
        SetSpellByID = function(_, id) M.tooltip.spell = id end,
        SetItemByID = function(_, id) M.tooltip.item = id end,
        SetText = function(_, t) M.tooltip.text = t end,
        AddLine = function(_, t) table.insert(M.tooltip.lines, t) end,
        Show = function() M.tooltip.shown = true end,
        Hide = function() M.tooltip.shown = false end,
        IsOwned = function(_, f) return M.tooltip.shown and M.tooltip.owner == f end,
    }

    local function animGroup()
        local g = { playing = false, scripts = {} }
        function g:SetScript(name, fn) self.scripts[name] = fn end
        function g:Finish()
            self.playing = false
            if self.scripts.OnFinished then self.scripts.OnFinished(self) end
        end
        function g:Play() self.playing = true end
        function g:Stop() self.playing = false end
        function g:IsPlaying() return self.playing end
        return g
    end

    env.CreateFrame = function(kind, name, parent, template)
        local f = newRegion(kind)
        f.name = name
        f.parent = parent
        f.template = template
        if template == "ActionButtonCastingAnimFrameTemplate" then
            f.Fill = newRegion("Frame")
            f.Fill.InnerGlowTexture = newRegion("Texture")
            f.Fill.CastFill = newRegion("Texture")
            f.Fill.FillMask = newRegion("MaskTexture")
            f.Fill.CastingAnim = animGroup()
            f.Fill.CastingAnim.CastFillTranslation = {
                SetDuration = function(t, d) t.duration = d end,
                SetOffset = function(t, x, y) t.x, t.y = x, y end,
            }
            f.EndBurst = newRegion("Frame")
            f.EndBurst.GlowRing = newRegion("Texture")
            f.EndBurst.EndMask = newRegion("MaskTexture")
            f.EndBurst.FinishCastAnim = animGroup()
        elseif template == "ActionButtonSpellAlertTemplate" then
            f.ProcStartAnim = animGroup()
            f.ProcLoop = animGroup()
        end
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

    -- Other add-ons: M.addons[name] = { loaded = true, author = "..." }.
    M.addons, M.disabledAddOns = {}, {}
    env.UnitGUID = function(unit) return unit == "player" and "Player-1-0000ABCD" or nil end
    env.C_AddOns = {
        GetAddOnMetadata = function(name, field)
            if M.addons[name] then return field == "Author" and M.addons[name].author or nil end
            if field == "Version" then return "test" end
        end,
        IsAddOnLoaded = function(name)
            local a = M.addons[name]
            local loaded = a ~= nil and a.loaded == true
            return loaded, loaded
        end,
        DisableAddOn = function(name, character) M.disabledAddOns[#M.disabledAddOns + 1] = { name, character } end,
    }

    -- Settings panel (Blizzard_Settings_Shared), reduced to what Boilerdeck uses.
    M.settings = {}          -- variable -> { name, default, get, set, options, kind }
    M.notified = {}
    M.opened = nil
    M.buttons = {}
    M.subcategories = {}
    M.addonCategory = nil
    M.addonCategories = {}
    local function control(kind)
        return function(_, setting, options, tooltip)
            setting.kind, setting.options, setting.tooltip = kind, options, tooltip
            return {}
        end
    end
    env.Settings = {
        VarType = { Boolean = "boolean", String = "string", Number = "number" },
        RegisterVerticalLayoutCategory = function(name)
            return { name = name, GetID = function() return name == "Boilerdeck" and 42 or name end }
        end,
        RegisterAddOnCategory = function(cat)
            M.addonCategory = M.addonCategory or cat
            M.addonCategories[#M.addonCategories + 1] = cat
        end,
        RegisterVerticalLayoutSubcategory = function(parent, name)
            local sub = { name = name, parent = parent, GetID = function() return name end }
            M.subcategories[#M.subcategories + 1] = sub
            return sub
        end,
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

    -- Secure bars: state drivers and override bindings
    M.stateDrivers = {}      -- frame name -> visibility rule
    M.bindings = {}          -- key -> button name (override bindings)
    env.RegisterStateDriver = function(frame, state, rule)
        assert(not M.combat, "RegisterStateDriver in combat")
        if state == "visibility" then M.stateDrivers[frame:GetName()] = rule end
    end
    env.UnregisterStateDriver = function(frame) M.stateDrivers[frame:GetName()] = nil end
    env.SecureHandlerWrapScript = function(frame, script, header, pre)
        assert(header, "header required")
        -- The same checks Blizzard's BuildRestrictedClosure makes: any of
        -- these and the snippet never runs in game.
        assert(not pre:match("function"), "snippet contains the word 'function'")
        assert(not pre:match("[{}]"), "snippet contains a curly brace")
        assert(loadstring("return function (self, ...) " .. pre .. "\nend"), "snippet doesn't compile")
        frame.wrapped = rawget(frame, "wrapped") or {}
        frame.wrapped[script] = pre
    end
    env.SetOverrideBindingClick = function(_, _, key, buttonName)
        assert(not M.combat, "SetOverrideBindingClick in combat")
        M.bindings[key] = buttonName
    end
    env.ClearOverrideBindings = function()
        assert(not M.combat, "ClearOverrideBindings in combat")
        M.bindings = {}
    end

    -- Cursor, spells, items, macros
    M.cursor = nil           -- { kind, a, b, c } as GetCursorInfo returns
    env.GetCursorInfo = function()
        if M.cursor then return unpack(M.cursor) end
    end
    env.ClearCursor = function() M.cursor = nil end
    env.Enum = {
        SpellBookSpellBank = { Player = 0, Pet = 1 },
        SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2, PetAction = 3, Flyout = 4 },
        BagIndex = { Backpack = 0, ReagentBag = 5 },
    }
    -- A spellbook: line 1 = General (3 spells, one passive), line 2 = class
    -- (40 spells, for paging), line 3 hidden, line 4 off-spec.
    M.spellbook = {
        { name = "General", items = { { 1, "Auto Attack" }, { 2, "Passive Thing", passive = true }, { 3, "Hearth" },
            { 50, "Frostbolt", rank = 1 }, { 51, "Frostbolt", rank = 2 }, { 9, "Portals", flyout = true } } },
        { name = "Class", items = {} },
        { name = "Hidden", shouldHide = true, items = { { 900, "Hidden Spell" } } },
        { name = "OffSpec", offSpecID = 5, items = { { 901, "Off Spell" } } },
    }
    for i = 1, 40 do
        M.spellbook[2].items[i] = { 100 + i, "Class Spell " .. i }
    end
    env.C_SpellBook = {
        GetNumSpellBookSkillLines = function() return #M.spellbook end,
        GetSpellBookSkillLineInfo = function(line)
            local offset = 0
            for l = 1, line - 1 do offset = offset + #M.spellbook[l].items end
            local L = M.spellbook[line]
            return { name = L.name, itemIndexOffset = offset, numSpellBookItems = #L.items,
                     shouldHide = L.shouldHide or false, offSpecID = L.offSpecID }
        end,
        GetSpellBookItemInfo = function(index)
            for _, L in ipairs(M.spellbook) do
                if index <= #L.items then
                    local it = L.items[index]
                    return { actionID = it[1], spellID = it.override or it[1],
                             itemType = it.flyout and 4 or 1, name = it[2],
                             subName = (it.rank and not M.ranksUnloaded) and ("Rank " .. it.rank) or "",
                             iconID = "icon-" .. it[1], isPassive = it.passive or false, isOffSpec = false }
                end
                index = index - #L.items
            end
        end,
    }
    M.flyouts = {
        [9] = { { spellID = 701, name = "Portal: Home", isKnown = true },
                { spellID = 702, name = "Portal: Far", isKnown = false } },
    }
    env.C_Flyout = {
        GetFlyoutInfo = function(id)
            local f = M.flyouts[id]
            return f and { name = "Flyout", description = "", numSlots = #f, isKnown = true }
        end,
        GetFlyoutSlotInfo = function(id, slot)
            local s = M.flyouts[id][slot]
            return { spellID = s.spellID, overrideSpellID = 0, isKnown = s.isKnown, name = s.name }
        end,
    }
    -- Overrides (M.overrides[base] = override), active spells, procs, charges.
    M.overrides, M.current, M.procs, M.charges, M.equipped = {}, {}, {}, {}, {}
    M.auras, M.stealthed = {}, false
    env.IsStealthed = function() return M.stealthed end
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    env.C_UnitAuras = {
        GetPlayerAuraBySpellID = function(id) return M.auras[id] and { spellId = id } or nil end,
    }
    env.C_SpellActivationOverlay = { IsSpellOverlayed = function(id) return M.procs[id] or false end }
    env.C_Spell = {
        GetOverrideSpell = function(id) return M.overrides[id] or id end,
        IsCurrentSpell = function(id) return M.current[id] or false end,
        IsAutoRepeatSpell = function() return false end,
        GetSpellCharges = function(id) return M.charges[id] end,
        GetSpellName = function(id)
            for _, L in ipairs(M.spellbook) do
                for _, it in ipairs(L.items) do
                    if it[1] == id then return it[2] end
                end
            end
            return "Spell " .. id
        end,
        GetSpellSubtext = function(id)
            for _, L in ipairs(M.spellbook) do
                for _, it in ipairs(L.items) do
                    if it[1] == id and it.rank then return "Rank " .. it.rank end
                end
            end
            return ""
        end,
        GetSpellTexture = function(id) return "spell-icon-" .. id end,
        GetSpellInfo = function(id) return { spellID = id, castTime = 1500 } end,
        GetSpellCooldownDuration = function(id) return M.cooldowns[id] end,
        GetSpellCooldown = function() return nil end,
        IsSpellUsable = function(id) return not M.oom, M.oom == id end,
        IsSpellInRange = function(id) return M.range and M.range[id] end,
        PickupSpell = function(id) M.cursor = { "spell", 1, "spell", id } end,
    }
    -- Bags: M.bags[bag][slot] = itemID; M.itemCounts[id] = n;
    -- items listed in M.useItems have an on-use spell.
    M.bags = { [0] = { 118, 6948, 2589 } }
    M.itemCounts = { [118] = 3, [6948] = 1, [2589] = 20 }
    M.useItems = { [118] = true, [6948] = true }
    M.consumable = { [118] = true }
    env.C_Container = {
        GetContainerNumSlots = function(bag) return M.bags[bag] and #M.bags[bag] or 0 end,
        GetContainerItemID = function(bag, slot) return M.bags[bag] and M.bags[bag][slot] end,
        GetContainerItemInfo = function(bag, slot)
            local id = M.bags[bag] and M.bags[bag][slot]
            return id and { itemID = id, iconFileID = "bag-icon-" .. id, itemName = "Item " .. id }
        end,
    }
    env.C_Item = {
        GetItemIconByID = function(id) if M.itemCounts[id] ~= 0 then return "item-icon-" .. id end end,
        GetItemNameByID = function(id) return "Item " .. id end,
        PickupItem = function(id) M.cursor = { "item", id } end,
        GetItemSpell = function(id) if M.useItems[id] then return "Use", 1 end end,
        IsConsumableItem = function(id) return M.consumable[id] or false end,
        GetItemCount = function(id) return M.itemCounts[id] or 0 end,
        IsItemInRange = function(id) return M.range and M.range[id] end,
        IsCurrentItem = function() return false end,
        IsEquippedItem = function(id) return M.equipped[id] or false end,
        IsUsableItem = function(id) return (M.itemCounts[id] or 0) > 0, false end,
    }
    -- Macros: index -> name (M.macros overrides the default "macroN");
    -- M.macroData[i] = { name, icon, body } for macros made in tests.
    M.macros = {}
    M.macroData = {}
    M.numMacros = { 10, 5 }
    env.GetMacroInfo = function(i)
        local d = M.macroData[i]
        if d then return d[1], d[2], d[3] end
        local name = M.macros[i] or ("macro" .. i)
        return name, "macro-icon-" .. i, "/cast " .. name
    end
    env.GetNumMacros = function() return M.numMacros[1], M.numMacros[2] end
    env.CreateMacro = function(name, icon, body, perChar)
        assert(not M.combat, "CreateMacro in combat")
        local index
        if perChar then
            M.numMacros[2] = M.numMacros[2] + 1
            index = 120 + M.numMacros[2]
        else
            M.numMacros[1] = M.numMacros[1] + 1
            index = M.numMacros[1]
        end
        M.macroData[index] = { name, icon, body }
        M.created = { index = index, name = name, icon = icon, body = body, perChar = perChar }
        return index
    end
    env.EditMacro = function(index, name, icon, body)
        assert(not M.combat, "EditMacro in combat")
        M.macroData[index] = { name, icon, body }
        M.edited = { index = index, name = name, icon = icon, body = body }
        return index
    end
    env.DeleteMacro = function(index) M.macroData[index] = nil; M.deleted = index end
    env.PanelTemplates_SetNumTabs = function(f, n) f.numTabs = n end
    env.PanelTemplates_SetTab = function(f, id) f.selectedTab = id end
    env.MenuResponse = { Open = 1, Refresh = 2, Close = 3, CloseAll = 4 }
    env.IconDataProviderExtraType = { Spellbook = 1 }
    env.IconDataProviderMixin = {
        GetNumIcons = function() return 50 end,
        GetIconByIndex = function(_, i) return i == 1 and 134400 or (1000 + i) end,
    }
    env.GetMacroIcons = function(t)
        t[#t + 1] = "INV_Misc_Bag_08"
        t[#t + 1] = 135000
    end
    env.Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
    M.timers = {}
    env.C_Timer = { After = function(delay, fn)
        if delay <= 1 then fn() else table.insert(M.timers, fn) end
    end }
    env.PickupMacro = function(i) M.cursor = { "macro", i } end

    -- Gamepad state: triggers are mapped buttons 7 and 8 (0-based 6 and 7)
    M.pad = { lt = false, rt = false }
    M.cooldowns = {}
    env.C_GamePad = {
        ButtonBindingToIndex = function(binding)
            return ({ PADLTRIGGER = 6, PADRTRIGGER = 7 })[binding]
        end,
        GetDeviceMappedState = function()
            local buttons = {}
            for i = 1, 16 do buttons[i] = false end
            buttons[7], buttons[8] = M.pad.lt, M.pad.rt
            return { buttons = buttons }
        end,
    }

    -- Forever's gamepad window navigation
    M.navFrames = {}
    env.GamepadMode = {
        FrameControlsManager = {
            FrameShown = function(_, frame, _, focus)
                M.navFrames[frame] = true
                if focus ~= false then M.navFocus = frame end
            end,
            FrameHidden = function(_, frame) M.navFrames[frame] = nil end,
            HandlePopupShown = function(_, frame) M.navFrames[frame] = "popup" end,
            HandlePopupHide = function(_, frame) M.navFrames[frame] = nil end,
        },
    }

    -- Casting: M.cast = { startMs, endMs } or nil
    M.cast = nil
    env.UnitCastingInfo = function()
        if M.cast and not M.cast.channel then return "x", "x", 0, M.cast[1], M.cast[2] end
    end
    env.UnitChannelInfo = function()
        if M.cast and M.cast.channel then return "x", "x", 0, M.cast[1], M.cast[2] end
    end

    env.InCombatLockdown = function() return M.combat end
    -- A target exists while a test sets ranges (or M.target).
    env.UnitExists = function(unit) return unit == "target" and (M.range ~= nil or M.target) and true or false end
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
