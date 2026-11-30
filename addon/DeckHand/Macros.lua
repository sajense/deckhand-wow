-- DeckHand: macro editor (the Macros tab of the DeckHand window).
--
-- Build and edit macros without a keyboard: every part of a macro line is
-- a picker (command, unit, conditions, spell or item with its rank), and
-- every picker also has a text box for anything the pickers don't cover,
-- so nothing ever needs the default macro window. Text boxes work with the
-- Steam on-screen keyboard (Steam + X). Built from Blizzard's own widgets:
-- dropdowns, buttons, check boxes, input boxes and the slot art used by
-- the gamepad crossbar.

local _, DH = ...
local E = DH:RegisterModule("MacroEditor", {})
DH.MacroEditor = E
local MM = DH.MacroModel

local QUESTION_MARK = 134400
local LINES_SHOWN = 8
local ICON_COLS, ICON_ROWS = 8, 5

E.state = nil   -- { macro, index, name, icon, perChar, line, option, set, dirty }

-- --------------------------------------------------------------------------
-- Widgets
-- --------------------------------------------------------------------------

local function button(parent, text, width, onClick, name)
    local b = CreateFrame("Button", name, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- Looks like Blizzard's dropdown; see Choice.lua for why it isn't one.
local function dropdown(parent, name, width, generator)
    return DH.Choice.Create(parent, name, width, generator)
end

local function editbox(parent, name, width, onChanged, maxLetters)
    local e = CreateFrame("EditBox", name, parent, "InputBoxTemplate")
    e:SetSize(width, 20)
    e:SetAutoFocus(false)
    if maxLetters then e:SetMaxLetters(maxLetters) end
    e:SetScript("OnTextChanged", function(box, userInput)
        if userInput then onChanged(box:GetText()) end
    end)
    e:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
    e:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    -- Gamepad: A on the box gives it focus for the Steam keyboard.
    e.OnSmartNavClick = function(box)
        box:SetFocus()
        return true
    end
    return e
end

local function label(parent, text, template)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormalSmall")
    fs:SetText(text)
    return fs
end

-- --------------------------------------------------------------------------
-- State helpers
-- --------------------------------------------------------------------------

local function st() return E.state end

local function curLine()
    local s = st()
    return s and s.macro.lines[s.line]
end

local function curOption()
    local line = curLine()
    return line and line.options and line.options[st().option]
end

local function curSet()
    local option = curOption()
    return option and option.sets[st().set]
end

local function lineInfo(line)
    return line and line.cmd and MM.CommandInfo(line.cmd)
end

-- Something changed: mark the line as edited and redraw.
local function touched(lineToo)
    local s = st()
    s.dirty = true
    if lineToo ~= false then
        local line = curLine()
        if line then line.dirty = true end
    end
    E:Refresh()
end

function E:NewMacro()
    self.state = {
        macro = { lines = {}, show = { kind = "#showtooltip", arg = "", dirty = true } },
        name = "", nameAuto = true, icon = QUESTION_MARK, perChar = true,
        line = 0, option = 1, set = 1, dirty = false,
    }
    self:Refresh()
end

function E:LoadMacro(index)
    local name, icon, body = GetMacroInfo(index)
    if not name then return end
    local macro = MM.Parse(body or "")
    self.state = {
        macro = macro, index = index, name = name, savedName = name, icon = icon or QUESTION_MARK,
        perChar = index > Constants.MacroConsts.MAX_ACCOUNT_MACROS,
        line = #macro.lines > 0 and 1 or 0, option = 1, set = 1, dirty = false,
    }
    self:Refresh()
end

function E:SelectLine(i)
    local s = st()
    s.line, s.option, s.set = i, 1, 1
    self:Refresh()
end

function E:StepLine(delta)
    local s = st()
    local n = #s.macro.lines
    if n == 0 then return end
    s.line = math.max(1, math.min(n, s.line + delta))
    s.option, s.set = 1, 1
    self:Refresh()
end

function E:AddLine()
    local s = st()
    table.insert(s.macro.lines, s.line + 1, MM.NewLine("/cast"))
    s.line, s.option, s.set = s.line + 1, 1, 1
    touched()
end

function E:RemoveLine()
    local s = st()
    if s.line < 1 then return end
    table.remove(s.macro.lines, s.line)
    s.line = math.min(s.line, #s.macro.lines)
    s.option, s.set = 1, 1
    touched(false)
end

function E:MoveLine(delta)
    local s = st()
    local to = s.line + delta
    if s.line < 1 or to < 1 or to > #s.macro.lines then return end
    local lines = s.macro.lines
    lines[s.line], lines[to] = lines[to], lines[s.line]
    s.line = to
    touched(false)
end

function E:SetCommand(cmd)
    local line = curLine()
    if not line then return end
    if cmd == "raw" then
        line.raw = line.raw or MM.SerializeLine(line, true)
        line.dirty = true
    else
        MM.SetCommand(line, cmd)
    end
    st().option, st().set = 1, 1
    touched()
end

-- Options ("; ...") and condition sets ("[...][...]").
function E:AddOption()
    local line, info = curLine(), lineInfo(curLine())
    if not line or not line.options then return end
    table.insert(line.options, MM.NewOption(info.kind))
    st().option, st().set = #line.options, 1
    touched()
end

function E:RemoveOption()
    local line = curLine()
    if not line or not line.options or #line.options < 2 then return end
    table.remove(line.options, st().option)
    st().option, st().set = math.min(st().option, #line.options), 1
    touched()
end

function E:StepOption(delta)
    local line = curLine()
    if not line or not line.options then return end
    st().option = math.max(1, math.min(#line.options, st().option + delta))
    st().set = 1
    self:Refresh()
end

function E:AddSet()
    local option = curOption()
    if not option then return end
    option.sets[#option.sets + 1] = { conds = {} }
    st().set = #option.sets
    touched()
end

function E:RemoveSet()
    local option = curOption()
    if not option or #option.sets == 0 then return end
    table.remove(option.sets, st().set)
    st().set = math.max(1, math.min(st().set, #option.sets))
    touched()
end

function E:StepSet(delta)
    local option = curOption()
    if not option then return end
    st().set = math.max(1, math.min(#option.sets, st().set + delta))
    self:Refresh()
end

-- The "on" unit and the conditions live in a condition set; picking either
-- with no set yet makes one ("[@mouseover]").
local function ensureSet()
    local option = curOption()
    if not option then return nil end
    if #option.sets == 0 then
        option.sets[1] = { conds = {} }
        st().set = 1
    end
    return option.sets[st().set]
end

function E:SetUnit(unit)
    local set = (unit and ensureSet()) or curSet()
    if not set then return end
    set.unit = unit
    touched()
end

function E:SetConditionParts(key, state, values)
    local set = ensureSet()
    if not set then return end
    MM.SetConditionParts(set, key, state, values)
    touched()
end

function E:ClearConditions()
    local set = curSet()
    if not set then return end
    set.conds = {}
    touched()
end

function E:SetCondition(key, state, value)
    local set = ensureSet()
    if not set then return end
    MM.SetCondition(set, key, state, value)
    touched()
end

function E:SetConditionText(text)
    local set = ensureSet()
    if not set then return end
    set.conds = {}
    for c in text:gmatch("[^,]+") do
        c = c:gsub("^%s+", ""):gsub("%s+$", "")
        local unit = c:match("^@(.+)$") or c:match("^target%s*=%s*(.+)$")
        if unit then
            set.unit, set.style = unit, c:sub(1, 1) == "@" and "@" or "target="
        elseif c ~= "" then
            set.conds[#set.conds + 1] = c
        end
    end
    st().dirty = true
    curLine().dirty = true
    self:RefreshPreview()
end

-- The argument: a spell/item name, a unit, a list or free text.
function E:SetArg(text, fromBox)
    local line, option = curLine(), curOption()
    if line and line.raw then
        line.raw = text
    elseif line and line.text then
        line.text = text
    elseif option then
        option.arg = text
    else
        return
    end
    st().dirty, line.dirty = true, true
    if not fromBox then self:AutoName(text) end
    if fromBox then self:RefreshPreview() else self:Refresh() end
end

function E:AddToList(name)
    local option = curOption()
    if not option or not option.list then return end
    option.list[#option.list + 1] = name
    self:AutoName(name)
    touched()
end

function E:RemoveFromList()
    local option = curOption()
    if not option or not option.list or #option.list == 0 then return end
    table.remove(option.list)
    touched()
end

function E:SetReset(reset)
    local option = curOption()
    if not option then return end
    option.reset = reset
    touched()
end

-- A new macro is named after the first spell or item put in it, until you
-- name it yourself.
function E:AutoName(text)
    local s = st()
    if not s.nameAuto or s.name ~= "" or not text or text == "" then return end
    s.name = (text:gsub("%(.-%)", ""):gsub("%s+$", "")):sub(1, MM.MAX_NAME)
end

function E:SetName(text)
    local s = st()
    s.name, s.nameAuto, s.dirty = text, false, true
    self:RefreshPreview()
end

function E:SetShowTooltip(on)
    local s = st()
    if on then
        s.macro.show = s.macro.show or { kind = "#showtooltip", arg = "" }
        s.macro.show.dirty = true
    else
        s.macro.show = nil
    end
    s.dirty = true
    self:Refresh()
end

function E:SetShowArg(text)
    local s = st()
    if not s.macro.show then return end
    s.macro.show.arg, s.macro.show.dirty, s.dirty = text, true, true
    self:RefreshPreview()
end

-- --------------------------------------------------------------------------
-- Saving
-- --------------------------------------------------------------------------

function E:Body()
    return MM.Serialize(st().macro)
end

function E:Save()
    local s = st()
    if InCombatLockdown() then
        DH:Print("macros can't be saved in combat")
        return false
    end
    local body = self:Body()
    if MM.Length(body) > MM.MAX_CHARS then
        DH:Print("the macro is %d characters; the limit is %d", MM.Length(body), MM.MAX_CHARS)
        return false
    end
    local name = s.name ~= "" and s.name or "DeckHand"
    local account, character = GetNumMacros()
    local index = s.index
    local wasChar = index and index > Constants.MacroConsts.MAX_ACCOUNT_MACROS
    local moving = index and wasChar ~= s.perChar
    if not index or moving then
        -- Check for room first: moving deletes the old copy.
        local full = s.perChar and character >= Constants.MacroConsts.MAX_CHARACTER_MACROS
            or (not s.perChar and account >= Constants.MacroConsts.MAX_ACCOUNT_MACROS)
        if full then
            DH:Print("no free %s macro slots", s.perChar and "character" or "account")
            return false
        end
    end
    if moving then
        DeleteMacro(index)        -- moving between account and character
        index = nil
    end
    local ok, result
    if index then
        ok, result = pcall(EditMacro, index, name, s.icon, body)
    else
        ok, result = pcall(CreateMacro, name, s.icon, body, s.perChar)
    end
    if not ok or not result then
        DH:Print("the game didn't save the macro%s", ok and "" or (": " .. tostring(result)))
        return false
    end
    index = result
    s.index, s.name, s.savedName, s.dirty = index, name, name, false
    for _, line in ipairs(s.macro.lines) do
        line.original, line.dirty = MM.SerializeLine(line), nil
    end
    DH:Print("macro saved: %s", name)
    self:Refresh()
    return true
end

function E:Delete()
    local s = st()
    if not s.index or InCombatLockdown() then return end
    if not self.confirmDelete then
        self.confirmDelete = true
        self.frame.delete:SetText("Really delete?")
        C_Timer.After(3, function()
            self.confirmDelete = nil
            if self.frame then self.frame.delete:SetText("Delete") end
        end)
        return
    end
    self.confirmDelete = nil
    self.frame.delete:SetText("Delete")
    DeleteMacro(s.index)
    self:NewMacro()
end

-- Save, then go to the Grips tab with the macro ready to place.
function E:PutOnGrip()
    if st().dirty or not st().index then
        if not self:Save() then return end
    end
    local s = st()
    DH.GripSetup:OfferEntry({ kind = "macro", id = s.index, name = s.name, icon = s.icon })
end

-- Macro indexes shift when macros are created, renamed or deleted (they're
-- kept in alphabetical order). Follow the open macro by name; if it's gone,
-- the editor keeps your work as a new macro.
function E:FollowIndex()
    local s = st()
    if not s or not s.index or GetMacroInfo(s.index) == s.savedName then return end
    local numAccount, numChar = GetNumMacros()
    local base = Constants.MacroConsts.MAX_ACCOUNT_MACROS
    local first, last = 1, numAccount
    if s.index > base then first, last = base + 1, base + numChar end
    s.index = nil
    for i = first, last do
        if GetMacroInfo(i) == s.savedName then
            s.index = i
            break
        end
    end
    self:Refresh()
end

DH:On("UPDATE_MACROS", function() E:FollowIndex() end)

-- --------------------------------------------------------------------------
-- Menus
-- --------------------------------------------------------------------------

local function macroMenu(_, root)
    root:CreateButton("New macro", function() E:NewMacro() end)
    local numAccount, numChar = GetNumMacros()
    local base = Constants.MacroConsts.MAX_ACCOUNT_MACROS
    local function add(i)
        local name = GetMacroInfo(i)
        if name then
            root:CreateRadio(name, function(idx) return st() and st().index == idx end,
                function(idx) E:LoadMacro(idx) end, i)
        end
    end
    if numAccount > 0 then root:CreateTitle("Account macros") end
    for i = 1, numAccount do add(i) end
    if numChar > 0 then root:CreateTitle("Character macros") end
    for i = base + 1, base + numChar do add(i) end
end

local function commandMenu(_, root)
    local function isCmd(cmd)
        local line = curLine()
        if not line then return false end
        if cmd == "raw" then return line.raw ~= nil end
        return not line.raw and line.cmd == cmd
    end
    local function setCmd(cmd) E:SetCommand(cmd) end
    for _, group in ipairs(MM.GROUPS) do
        local sub = root:CreateButton(group)
        for _, c in ipairs(MM.COMMANDS) do
            if c.group == group then
                sub:CreateRadio(c.label .. "  " .. c.cmd, isCmd, setCmd, c.cmd)
            end
        end
    end
    root:CreateRadio("Type the line yourself", isCmd, setCmd, "raw")
end

local function unitMenu(_, root)
    local function isUnit(unit)
        local set = curSet()
        return (set and set.unit or false) == unit
    end
    local function setUnit(unit) E:SetUnit(unit or nil) end
    root:CreateRadio("Anyone (no unit)", isUnit, setUnit, false)
    for _, u in ipairs(MM.UNITS) do root:CreateRadio(u.label, isUnit, setUnit, u.unit) end
    local set = curSet()
    if set and set.unit then
        local known = false
        for _, u in ipairs(MM.UNITS) do known = known or u.unit == set.unit end
        if not known then root:CreateRadio(set.unit, isUnit, setUnit, set.unit) end
    end
end

-- One entry per condition, showing its current state; inside: Doesn't
-- matter / Yes / No, then its values to tick (any number), and a note for
-- conditions that take a typed value.
local function conditionSummary(c)
    local set = curSet()
    local index, _, negated, values = nil, nil, nil, nil
    if set then index, _, negated, values = MM.FindCondition(set, c.key) end
    if not index then return nil end
    local text = negated and "No" or "Yes"
    if #values > 0 then text = text .. " (" .. table.concat(values, "/") .. ")" end
    return text
end

local function conditionMenu(_, root)
    local function current(c)
        local set = curSet()
        if not set then return nil, {} end
        local index, _, negated, values = MM.FindCondition(set, c.key)
        if not index then return nil, {} end
        return negated and "no" or "yes", values
    end
    for _, c in ipairs(MM.CONDITIONS) do
        local summary = conditionSummary(c)
        local sub = root:CreateButton(summary and (c.label .. ": " .. summary) or c.label)
        local function isState(state) return ((current(c)) or false) == state end
        local function setState(state)
            local _, values = current(c)
            E:SetConditionParts(c.key, state or nil, values)
            return 2   -- keep the list open (MenuResponse.Refresh)
        end
        sub:CreateRadio("Doesn't matter", isState, setState, false)
        sub:CreateRadio("Yes", isState, setState, "yes")
        sub:CreateRadio("No", isState, setState, "no")
        if c.values then
            sub:CreateTitle("Only for (tick any)")
            for _, v in ipairs(c.values) do
                sub:CreateCheckbox(v, function(value)
                    local _, values = current(c)
                    for _, have in ipairs(values) do if have == value then return true end end
                    return false
                end, function(value)
                    local state, values = current(c)
                    local kept, found = {}, false
                    for _, have in ipairs(values) do
                        if have == value then found = true else kept[#kept + 1] = have end
                    end
                    if not found then kept[#kept + 1] = value end
                    table.sort(kept)
                    E:SetConditionParts(c.key, state or "yes", kept)
                    return 2
                end, v)
            end
        end
        if c.text then
            sub:CreateTitle("Value: type it in the box under If")
        end
    end
    root:CreateButton("Clear all conditions", function() E:ClearConditions() end)
end

-- Choices: the ";"-separated parts of a line. The first whose conditions
-- match is used.
local function choiceMenu(_, root)
    local line, info = curLine(), lineInfo(curLine())
    if not line or not line.options then return end
    local function isChoice(i) return st().option == i end
    local function setChoice(i)
        st().option, st().set = i, 1
        E:Refresh()
    end
    for i, option in ipairs(line.options) do
        local text = MM.DescribeOption(info.kind, option)
        root:CreateRadio(string.format("Choice %d: %s", i, text ~= "" and text or "(empty)"), isChoice, setChoice, i)
    end
    root:CreateButton("Add a choice", function() E:AddOption() end)
    if #line.options > 1 then root:CreateButton("Remove this choice", function() E:RemoveOption() end) end
end

-- Condition sets of the current choice: [...][...], any one matching.
local function setMenu(_, root)
    local option = curOption()
    if not option then return end
    local function isSet(i) return st().set == i end
    local function pickSet(i)
        st().set = i
        E:Refresh()
    end
    for i, set in ipairs(option.sets) do
        local text = (set.unit or #set.conds > 0) and MM.DescribeSet(set) or "[] (otherwise)"
        root:CreateRadio(string.format("Set %d: %s", i, text), isSet, pickSet, i)
    end
    root:CreateButton("Add a condition set", function() E:AddSet() end)
    if #option.sets > 0 then root:CreateButton("Remove this set", function() E:RemoveSet() end) end
end

local RESETS = { "", "target", "combat", "target/combat", "3", "5", "10", "30" }

local function resetMenu(_, root)
    local function isReset(r)
        local option = curOption()
        return option and (option.reset or "") == r
    end
    for _, r in ipairs(RESETS) do
        local text = r == "" and "Never reset" or ("Reset after " .. (tonumber(r) and (r .. " sec") or r))
        root:CreateRadio(text, isReset, function(v) E:SetReset(v ~= "" and v or nil) end, r)
    end
end

-- --------------------------------------------------------------------------
-- Spell / item picker and icon picker (popups over the editor)
-- --------------------------------------------------------------------------

function E:OpenPicker(onPick)
    self.pickTarget = onPick
    DH.GripSetup:ShowPicker(function(entry, rank)
        local name = entry.name
        if entry.kind ~= "item" and rank and entry.ranks and rank ~= entry.ranks[#entry.ranks].rank then
            name = string.format("%s(Rank %d)", entry.name, rank)
        end
        onPick(name, entry)
    end)
end

function E:BuildIconPicker()
    local f = self.frame
    local p = CreateFrame("Frame", "DeckHandMacroIconPicker", f, "DefaultPanelFlatTemplate")
    p:SetSize(ICON_COLS * 38 + 24, ICON_ROWS * 38 + 70)
    p:SetPoint("CENTER", f, "CENTER")
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:EnableMouse(true)
    p:Hide()
    p:SetTitle("Choose an icon")
    p.buttons = {}
    for i = 1, ICON_COLS * ICON_ROWS do
        local col, row = (i - 1) % ICON_COLS, math.floor((i - 1) / ICON_COLS)
        local b = CreateFrame("Button", "DeckHandMacroIcon" .. i, p)
        b:SetSize(34, 34)
        b:SetPoint("TOPLEFT", 12 + col * 38, -30 - row * 38)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b:SetHighlightAtlas("gamepad-actionbar-squareslot-border-selected")
        b:SetScript("OnClick", function(btn)
            local s = st()
            s.icon, s.dirty = btn.iconID, true
            p:Hide()
            E:Refresh()
        end)
        p.buttons[i] = b
    end
    p.prev = button(p, "<", 40, function() E:IconPage(-1) end)
    p.prev:SetPoint("BOTTOMLEFT", 12, 10)
    p.next = button(p, ">", 40, function() E:IconPage(1) end)
    p.next:SetPoint("LEFT", p.prev, "RIGHT", 6, 0)
    p.page = label(p, "", "GameFontHighlightSmall")
    p.page:SetPoint("LEFT", p.next, "RIGHT", 8, 0)
    p.cancel = button(p, "Cancel", 80, function() p:Hide() end)
    p.cancel:SetPoint("BOTTOMRIGHT", -12, 10)
    p.SmartNavigationCloseHandler = function()
        p:Hide()
        return true
    end
    p:HookScript("OnShow", function(frame) DH.GripSetup:GamepadPopup(frame, true) end)
    p:HookScript("OnHide", function(frame) DH.GripSetup:GamepadPopup(frame, false) end)
    f.iconPicker = p
end

function E:OpenIconPicker()
    if not self.frame.iconPicker then self:BuildIconPicker() end
    if not self.icons then self.icons = self:IconList() end
    self.iconPage = 1
    self:IconPage(0)
    self.frame.iconPicker:Show()
end

-- "?" first, then your spells' icons, then every macro icon. Built into
-- DeckHand's own table (Blizzard's shared icon cache is left alone).
-- File IDs show as they are; icon names live in Interface\Icons.
function E.IconTexture(icon)
    if type(icon) == "string" and not icon:find("[/\\]") then return "Interface\\Icons\\" .. icon end
    return icon
end

function E:IconList()
    local list, seen = { QUESTION_MARK }, { [QUESTION_MARK] = true }
    local function add(icon)
        if icon and not seen[icon] then
            seen[icon] = true
            list[#list + 1] = icon
        end
    end
    for _, sp in ipairs(DH.Grips:ScanSpellbook()) do add(sp.icon) end
    local all = {}
    GetMacroIcons(all)
    for _, icon in ipairs(all) do
        add(tonumber(icon) or icon)
    end
    return list
end

function E:IconPage(delta)
    local p, per = self.frame.iconPicker, ICON_COLS * ICON_ROWS
    local total = #self.icons
    local pages = math.max(1, math.ceil(total / per))
    self.iconPage = math.max(1, math.min(pages, self.iconPage + delta))
    for i, b in ipairs(p.buttons) do
        local index = (self.iconPage - 1) * per + i
        local icon = self.icons[index]
        b.iconID = icon
        -- Icon names show from Interface\Icons; they're saved by name, as
        -- CreateMacro/EditMacro don't accept a path.
        b.icon:SetTexture(E.IconTexture(icon))
        b:SetShown(icon ~= nil)
    end
    p.page:SetText(string.format("%d / %d", self.iconPage, pages))
end

-- --------------------------------------------------------------------------
-- Frame
-- --------------------------------------------------------------------------

function E:Build(parent)
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", "DeckHandMacroPane", parent)
    f:SetAllPoints()
    f:Hide()
    self.frame = f

    -- Macro, name, icon, account/character --------------------------------
    f.macroLabel = label(f, "Macro")
    f.macroLabel:SetPoint("TOPLEFT", 16, -38)
    f.macro = dropdown(f, "DeckHandMacroChooser", 200, macroMenu)
    f.macro:SetPoint("LEFT", f.macroLabel, "RIGHT", 8, 0)
    f.macro:SetSelectionText(function()
        if st() and not st().index then return "New macro" end
    end)
    f.delete = button(f, "Delete", 110, function() E:Delete() end, "DeckHandMacroDelete")
    f.delete:SetPoint("LEFT", f.macro, "RIGHT", 8, 0)

    f.icon = CreateFrame("Button", "DeckHandMacroIconButton", f)
    f.icon:SetSize(36, 36)
    f.icon:SetPoint("TOPLEFT", 16, -64)
    f.icon.tex = f.icon:CreateTexture(nil, "ARTWORK")
    f.icon.tex:SetAllPoints()
    f.icon.border = f.icon:CreateTexture(nil, "OVERLAY")
    f.icon.border:SetAtlas("gamepad-actionbar-squareslot-border-normal")
    f.icon.border:SetPoint("CENTER")
    f.icon.border:SetSize(40, 40)
    f.icon:SetScript("OnClick", function() E:OpenIconPicker() end)

    f.nameLabel = label(f, "Name")
    f.nameLabel:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 10, -2)
    f.name = editbox(f, "DeckHandMacroName", 150, function(text) E:SetName(text) end, MM.MAX_NAME)
    f.name:SetPoint("TOPLEFT", f.nameLabel, "BOTTOMLEFT", 4, -2)

    f.scope = dropdown(f, "DeckHandMacroScope", 120, function(_, root)
        local function isScope(v) return st() and st().perChar == v end
        local function setScope(v)
            st().perChar, st().dirty = v, true
            E:Refresh()
        end
        root:CreateRadio("Character", isScope, setScope, true)
        root:CreateRadio("Account", isScope, setScope, false)
    end)
    f.scope:SetPoint("LEFT", f.name, "RIGHT", 10, 0)

    f.show = CreateFrame("CheckButton", "DeckHandMacroShowTooltip", f, "UICheckButtonTemplate")
    f.show:SetSize(24, 24)
    f.show:SetPoint("LEFT", f.scope, "RIGHT", 6, 0)
    f.show:SetScript("OnClick", function(cb) E:SetShowTooltip(cb:GetChecked()) end)
    f.showLabel = label(f, "Show tooltip", "GameFontHighlightSmall")
    f.showLabel:SetPoint("LEFT", f.show, "RIGHT", 0, 0)
    -- Optional spell or item for #showtooltip (empty: the game picks).
    f.showArg = editbox(f, "DeckHandMacroShowArg", 54, function(text) E:SetShowArg(text) end)
    f.showArg:SetPoint("LEFT", f.showLabel, "RIGHT", 8, 0)

    -- Lines ----------------------------------------------------------------
    f.linesLabel = label(f, "Lines")
    f.linesLabel:SetPoint("TOPLEFT", 16, -112)
    -- Previous / next line, for macros longer than the list.
    f.linePrev = button(f, "<", 24, function() E:StepLine(-1) end, "DeckHandMacroLinePrev")
    f.linePrev:SetPoint("TOPRIGHT", f, "TOPLEFT", 216 - 26, -106)
    f.lineNext = button(f, ">", 24, function() E:StepLine(1) end, "DeckHandMacroLineNext")
    f.lineNext:SetPoint("LEFT", f.linePrev, "RIGHT", 2, 0)
    f.lines = {}
    for i = 1, LINES_SHOWN do
        local b = CreateFrame("Button", "DeckHandMacroLine" .. i, f)
        b:SetSize(200, 20)
        b:SetPoint("TOPLEFT", 16, -126 - (i - 1) * 21)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.bg:SetColorTexture(1, 1, 1, 0.06)
        b.sel = b:CreateTexture(nil, "BORDER")
        b.sel:SetAllPoints()
        b.sel:SetColorTexture(1, 0.82, 0, 0.18)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.text:SetPoint("LEFT", 4, 0)
        b.text:SetPoint("RIGHT", -4, 0)
        b.text:SetJustifyH("LEFT")
        b.text:SetWordWrap(false)
        b:SetScript("OnClick", function(btn) E:SelectLine(btn.index) end)
        f.lines[i] = b
    end
    local lineBtnY = -126 - LINES_SHOWN * 21 - 4
    f.addLine = button(f, "Add", 46, function() E:AddLine() end, "DeckHandMacroAddLine")
    f.addLine:SetPoint("TOPLEFT", 16, lineBtnY)
    f.up = button(f, "Up", 40, function() E:MoveLine(-1) end)
    f.up:SetPoint("LEFT", f.addLine, "RIGHT", 4, 0)
    f.down = button(f, "Down", 50, function() E:MoveLine(1) end)
    f.down:SetPoint("LEFT", f.up, "RIGHT", 2, 0)
    f.remove = button(f, "Remove", 62, function() E:RemoveLine() end)
    f.remove:SetPoint("LEFT", f.down, "RIGHT", 2, 0)

    -- Line editor ------------------------------------------------------------
    -- One full-width control per row, labels on the left, so the D-pad
    -- moves straight up and down (it only moves within 45 degrees).
    local x, cx, cw = 232, 292, 208
    local function rowLabel(text, y)
        local fs = label(f, text)
        fs:SetPoint("TOPLEFT", x, y - 6)
        fs:SetWidth(58)
        fs:SetJustifyH("LEFT")
        return fs
    end
    local ROW = { cmd = -112, choice = -140, set = -168, on = -196, cond = -224, condText = -252,
        pick = -278, arg = -306, extra = -332, reset = -358 }

    f.cmdLabel = rowLabel("Command", ROW.cmd)
    f.cmd = dropdown(f, "DeckHandMacroCommand", cw, commandMenu)
    f.cmd:SetPoint("TOPLEFT", cx, ROW.cmd)

    f.choiceLabel = rowLabel("Choice", ROW.choice)
    f.choice = DH.Choice.Create(f, "DeckHandMacroChoice", cw, choiceMenu, { "Choices",
        "A line can try several choices in order, separated by ; in the macro. "
        .. "The first one whose conditions match is used; one without conditions "
        .. "always matches." })
    f.choice:SetPoint("TOPLEFT", cx, ROW.choice)
    f.choice:SetSelectionText(function()
        local line = curLine()
        return line and line.options and string.format("Choice %d of %d", st().option, #line.options)
    end)

    f.setLabel = rowLabel("Set", ROW.set)
    f.set = DH.Choice.Create(f, "DeckHandMacroSet", cw, setMenu, { "Condition sets",
        "Each choice can have condition sets, [ ] in the macro. If any one set "
        .. "matches, the choice is used. An empty set, [ ], always matches, so put "
        .. "it last as the fallback. With no sets the choice always matches." })
    f.set:SetPoint("TOPLEFT", cx, ROW.set)
    f.set:SetSelectionText(function()
        local option = curOption()
        if not option then return nil end
        local n, cur = #option.sets, option.sets[st().set]
        if n == 0 then return "No conditions (always)" end
        local always = cur and not cur.unit and #cur.conds == 0
        return string.format("Set %d of %d%s", st().set, n, always and " (otherwise)" or "")
    end)

    f.onLabel = rowLabel("On", ROW.on)
    f.unit = dropdown(f, "DeckHandMacroUnit", cw, unitMenu)
    f.unit:SetPoint("TOPLEFT", cx, ROW.on)

    f.ifLabel = rowLabel("If", ROW.cond)
    f.conds = dropdown(f, "DeckHandMacroConditions", cw, conditionMenu)
    f.conds:SetPoint("TOPLEFT", cx, ROW.cond)
    f.conds:SetSelectionText(function()
        local set = curSet()
        local n = set and #set.conds or 0
        return n == 0 and "Conditions" or (n == 1 and "1 condition" or (n .. " conditions"))
    end)
    f.condText = editbox(f, "DeckHandMacroConditionText", cw - 6, function(text) E:SetConditionText(text) end)
    f.condText:SetPoint("TOPLEFT", cx + 6, ROW.condText)

    f.argLabel = rowLabel("Spell", ROW.pick)
    f.pick = button(f, "Choose...", cw, function()
        local info = lineInfo(curLine())
        if info and (info.kind == "sequence" or info.kind == "list") then
            E:OpenPicker(function(name) E:AddToList(name) end)
        else
            E:OpenPicker(function(name) E:SetArg(name) end)
        end
    end, "DeckHandMacroPick")
    f.pick:SetPoint("TOPLEFT", cx, ROW.pick)
    f.arg = editbox(f, "DeckHandMacroArg", cw - 6, function(text) E:SetArg(text, true) end)
    f.arg:SetPoint("TOPLEFT", cx + 6, ROW.arg)
    f.listText = label(f, "", "GameFontHighlightSmall")
    f.listText:SetPoint("TOPLEFT", cx, ROW.arg - 2)
    f.listText:SetWidth(cw)
    f.listText:SetJustifyH("LEFT")
    f.listRemove = button(f, "Remove last spell", cw, function() E:RemoveFromList() end, "DeckHandMacroListRemove")
    f.listRemove:SetPoint("TOPLEFT", cx, ROW.extra)
    f.reset = dropdown(f, "DeckHandMacroReset", cw, resetMenu)
    f.reset:SetPoint("TOPLEFT", cx, ROW.reset)

    -- Preview and actions ----------------------------------------------------
    f.preview = CreateFrame("Frame", nil, f, "InsetFrameTemplate")
    f.preview:SetPoint("BOTTOMLEFT", 12, 40)
    f.preview:SetPoint("BOTTOMRIGHT", -12, 40)
    f.preview:SetHeight(66)
    f.previewText = f.preview:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.previewText:SetPoint("TOPLEFT", 6, -6)
    f.previewText:SetPoint("BOTTOMRIGHT", -6, 6)
    f.previewText:SetJustifyH("LEFT")
    f.previewText:SetJustifyV("TOP")
    f.count = label(f, "", "GameFontHighlightSmall")
    f.count:SetPoint("BOTTOMLEFT", f.preview, "TOPLEFT", 4, 3)

    -- Bottom bar like Blizzard's macro window: 22 high, 4 from the corners.
    f.save = button(f, "Save", 80, function() E:Save() end, "DeckHandMacroSave")
    f.save:SetPoint("BOTTOMLEFT", 4, 4)
    f.toGrip = button(f, "Put on a grip", 110, function() E:PutOnGrip() end, "DeckHandMacroToGrip")
    f.toGrip:SetPoint("LEFT", f.save, "RIGHT", 2, 0)

    if not self.state then self:NewMacro() end
    return f
end

-- --------------------------------------------------------------------------
-- Drawing
-- --------------------------------------------------------------------------

function E:RefreshPreview()
    local f = self.frame
    if not f then return end
    local body = self:Body()
    f.previewText:SetText(body ~= "" and body or "|cff808080(empty macro)|r")
    local length = MM.Length(body)
    local over = length > MM.MAX_CHARS
    -- A line that doesn't start with / or # is said in chat when the macro runs.
    local chatty = 0
    for _, text in ipairs(self.state.macro.lines) do
        local t = MM.SerializeLine(text)
        if not t:match("^%s*[/#]") then chatty = chatty + 1 end
    end
    f.count:SetText(string.format("%s%d / %d|r%s", over and "|cffff4040" or "|cffffffff", length, MM.MAX_CHARS,
        chatty > 0 and "  |cffffd100a line without / is said in chat|r" or ""))
    f.save:SetEnabled(not over)
end

function E:Refresh()
    local f, s = self.frame, self.state
    if not f or not s then return end

    f.macro:GenerateMenu()
    f.delete:SetShown(s.index ~= nil)
    f.icon.tex:SetTexture(E.IconTexture(s.icon or QUESTION_MARK))
    if not f.name:HasFocus() then f.name:SetText(s.name or "") end
    f.scope:GenerateMenu()
    f.show:SetChecked(s.macro.show ~= nil)
    f.showArg:SetShown(s.macro.show ~= nil)
    if s.macro.show and not f.showArg:HasFocus() then f.showArg:SetText(s.macro.show.arg or "") end

    -- line list
    local lines = s.macro.lines
    local first = math.max(1, math.min(s.line - LINES_SHOWN + 1, #lines - LINES_SHOWN + 1))
    first = math.max(1, math.min(first, s.line > 0 and s.line or 1))
    for i, b in ipairs(f.lines) do
        local index = first + i - 1
        local line = lines[index]
        b.index = index
        b:SetShown(line ~= nil)
        if line then
            b.text:SetText(index .. "  " .. MM.Describe(line))
            b.sel:SetShown(index == s.line)
        end
    end
    f.linePrev:SetEnabled(s.line > 1)
    f.lineNext:SetEnabled(s.line < #lines)
    f.linePrev:SetShown(#lines > LINES_SHOWN)
    f.lineNext:SetShown(#lines > LINES_SHOWN)
    f.up:SetEnabled(s.line > 1)
    f.down:SetEnabled(s.line > 0 and s.line < #lines)
    f.remove:SetEnabled(s.line > 0)

    -- line editor
    local line = curLine()
    local info = lineInfo(line)
    local hasLine = line ~= nil
    f.cmdLabel:SetShown(hasLine)
    f.cmd:SetShown(hasLine)
    if hasLine then f.cmd:GenerateMenu() end

    local conditional = hasLine and not line.raw and info and info.kind ~= "text"
    local option = conditional and curOption() or nil
    for _, w in ipairs({ f.choiceLabel, f.choice, f.setLabel, f.set,
        f.onLabel, f.unit, f.ifLabel, f.conds, f.condText }) do
        w:SetShown(conditional)
    end
    if conditional then
        f.choice:GenerateMenu()
        f.set:GenerateMenu()
        f.unit:GenerateMenu()
        local set = curSet()
        f.conds:GenerateMenu()
        -- Follow the set being edited: a box still focused from another
        -- line or set lets go and shows this one.
        local key = tostring(line) .. ":" .. s.option .. ":" .. s.set
        if f.condText.bound ~= key then
            f.condText.bound = key
            f.condText:ClearFocus()
        end
        if not f.condText:HasFocus() then
            f.condText:SetText(set and table.concat(set.conds, ",") or "")
        end
    end

    -- argument
    local kind = line and (line.raw and "raw" or (info and info.kind)) or nil
    local listy = kind == "sequence" or kind == "list"
    local picks = kind == "spell" or kind == "item" or listy
    f.argLabel:SetShown(hasLine and kind ~= "none")
    f.argLabel:SetText(({ raw = "Line", text = "Text", unit = "Who", item = "Item", sequence = "Spells",
        list = "Spells" })[kind] or "Spell")
    f.pick:SetShown(picks)
    f.reset:SetShown(kind == "sequence")
    if kind == "sequence" then f.reset:GenerateMenu() end
    f.listText:SetShown(listy)
    f.arg:SetShown(hasLine and not listy and kind ~= "none")
    if listy then
        f.listText:SetText(#option.list > 0 and table.concat(option.list, ", ") or "|cff808080(add spells)|r")
    elseif hasLine then
        local key = tostring(line) .. ":" .. s.option
        if f.arg.bound ~= key then
            f.arg.bound = key
            f.arg:ClearFocus()
        end
        local text = (line.raw or line.text or (option and option.arg)) or ""
        if f.arg:GetText() ~= text then f.arg:SetText(text) end
    end
    f.listRemove:SetShown(listy)

    self:RefreshPreview()
end

function E:SetShown(shown)
    if not self.frame then return end
    self.frame:SetShown(shown)
    if shown then self:Refresh() end
end
