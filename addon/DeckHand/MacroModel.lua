-- DeckHand: macro text <-> editable structure.
--
-- A macro body is turned into lines the editor can show as pickers:
--
--   /cast [@mouseover,harm,nodead][] Frostbolt(Rank 6); Fireball
--   |cmd | | condition set 1      ||2|  argument     |   | option 2
--
-- * A line has a command and one or more options separated by ";".
-- * An option has zero or more condition sets ("[...]", any of which may
--   match; "[]" always matches) and an argument (spell, item, unit...).
-- * A condition set has an optional unit (@mouseover / target=focus) and
--   conditions (harm, nodead, mod:shift, form:1/2, ...).
--
-- Anything the editor can't represent stays a raw line, and lines that
-- aren't edited are written back exactly as they were, so opening and
-- saving a macro never changes what it does.

local _, DH = ...
local M = {}
DH.MacroModel = M

M.MAX_CHARS = 255

-- The limit is in letters (Blizzard's macro box: letters="255"), not bytes,
-- so accented letters and non-Latin names count once.
function M.Length(text)
    local _, n = text:gsub("[^\128-\191]", "")
    return n
end
M.MAX_NAME = 16

-- kind: what the argument is.
--   spell     spell or item name (with "(Rank N)" for a lower rank)
--   item      item name or equipment slot
--   unit      optional unit or name
--   none      no argument
--   sequence  [reset=...] spell, spell, ...
--   list      spell, spell, ... (random)
--   text      free text, no conditions (chat, scripts)
M.COMMANDS = {
    { cmd = "/cast", kind = "spell", group = "Cast and use", label = "Cast" },
    { cmd = "/use", kind = "spell", group = "Cast and use", label = "Use" },
    { cmd = "/castsequence", kind = "sequence", group = "Cast and use", label = "Cast sequence" },
    { cmd = "/castrandom", kind = "list", group = "Cast and use", label = "Cast random" },
    { cmd = "/userandom", kind = "list", group = "Cast and use", label = "Use random" },
    { cmd = "/stopcasting", kind = "none", group = "Cast and use", label = "Stop casting" },
    { cmd = "/cancelaura", kind = "spell", group = "Cast and use", label = "Cancel buff" },
    { cmd = "/cancelform", kind = "none", group = "Cast and use", label = "Cancel form" },
    { cmd = "/stopmacro", kind = "none", group = "Cast and use", label = "Stop macro" },

    { cmd = "/target", kind = "unit", group = "Targeting", label = "Target" },
    { cmd = "/targetenemy", kind = "none", group = "Targeting", label = "Target nearest enemy" },
    { cmd = "/targetfriend", kind = "none", group = "Targeting", label = "Target nearest friend" },
    { cmd = "/targetlasttarget", kind = "none", group = "Targeting", label = "Target last target" },
    { cmd = "/assist", kind = "unit", group = "Targeting", label = "Assist" },
    { cmd = "/focus", kind = "unit", group = "Targeting", label = "Focus" },
    { cmd = "/clearfocus", kind = "none", group = "Targeting", label = "Clear focus" },
    { cmd = "/cleartarget", kind = "none", group = "Targeting", label = "Clear target" },

    { cmd = "/startattack", kind = "unit", group = "Combat", label = "Start attack" },
    { cmd = "/stopattack", kind = "none", group = "Combat", label = "Stop attack" },
    { cmd = "/dismount", kind = "none", group = "Combat", label = "Dismount" },
    { cmd = "/equip", kind = "item", group = "Combat", label = "Equip" },
    { cmd = "/equipslot", kind = "item", group = "Combat", label = "Equip in slot" },

    { cmd = "/petattack", kind = "unit", group = "Pet", label = "Pet attack" },
    { cmd = "/petfollow", kind = "none", group = "Pet", label = "Pet follow" },
    { cmd = "/petstay", kind = "none", group = "Pet", label = "Pet stay" },
    { cmd = "/petpassive", kind = "none", group = "Pet", label = "Pet passive" },
    { cmd = "/petdefensive", kind = "none", group = "Pet", label = "Pet defensive" },
    { cmd = "/petaggressive", kind = "none", group = "Pet", label = "Pet aggressive" },
    { cmd = "/petautocaston", kind = "spell", group = "Pet", label = "Pet autocast on" },
    { cmd = "/petautocastoff", kind = "spell", group = "Pet", label = "Pet autocast off" },

    { cmd = "/say", kind = "text", group = "Chat and other", label = "Say" },
    { cmd = "/yell", kind = "text", group = "Chat and other", label = "Yell" },
    { cmd = "/party", kind = "text", group = "Chat and other", label = "Party" },
    { cmd = "/raid", kind = "text", group = "Chat and other", label = "Raid" },
    { cmd = "/guild", kind = "text", group = "Chat and other", label = "Guild" },
    { cmd = "/emote", kind = "text", group = "Chat and other", label = "Emote" },
    { cmd = "/click", kind = "text", group = "Chat and other", label = "Click a button" },
    { cmd = "/run", kind = "text", group = "Chat and other", label = "Run script" },
}
M.GROUPS = { "Cast and use", "Targeting", "Combat", "Pet", "Chat and other" }

local byCmd = {}
for _, c in ipairs(M.COMMANDS) do byCmd[c.cmd] = c end
-- Common aliases, kept as typed.
for alias, cmd in pairs({ ["/s"] = "/say", ["/y"] = "/yell", ["/p"] = "/party", ["/g"] = "/guild",
    ["/e"] = "/emote", ["/me"] = "/emote", ["/script"] = "/run", ["/tar"] = "/target" }) do
    byCmd[alias] = setmetatable({ alias = true }, { __index = byCmd[cmd] })
end

function M.CommandInfo(cmd)
    return cmd and byCmd[cmd:lower()]
end

-- Units for the "on" picker (any other unit or name is kept as is).
M.UNITS = {
    { unit = "target", label = "Target" },
    { unit = "softenemy", label = "Soft target (enemy)" },
    { unit = "softfriend", label = "Soft target (friend)" },
    { unit = "mouseover", label = "Mouseover" },
    { unit = "focus", label = "Focus" },
    { unit = "player", label = "Yourself" },
    { unit = "pet", label = "Pet" },
    { unit = "targettarget", label = "Target's target" },
    { unit = "focustarget", label = "Focus's target" },
    { unit = "pettarget", label = "Pet's target" },
    { unit = "cursor", label = "Cursor (ground)" },
    { unit = "party1", label = "Party 1" },
    { unit = "party2", label = "Party 2" },
    { unit = "party3", label = "Party 3" },
    { unit = "party4", label = "Party 4" },
}

-- Conditions for the "if" menu. Each can be required ("harm") or ruled out
-- ("noharm"), and some take values ("stance:1/2" = stance 1 or 2).
--   names   the condition's spellings; the first is used for new ones,
--           an existing macro keeps its own (stance / form, mod / modifier)
--   values  pickable values (any number of them)
--   text    takes a typed value (spell, item type...) in the text box
-- Anything else in an existing macro is kept and shown as it is.
M.CONDITIONS = {
    -- About the unit (the "On" unit, or your target)
    { names = { "harm" }, label = "Enemy (harm)" },
    { names = { "help" }, label = "Friendly (help)" },
    { names = { "dead" }, label = "Dead" },
    { names = { "exists" }, label = "Exists" },
    { names = { "party" }, label = "Unit in your party" },
    { names = { "raid" }, label = "Unit in your raid" },
    { names = { "unithasvehicleui" }, label = "Unit has vehicle UI" },
    -- About you
    { names = { "combat" }, label = "In combat" },
    { names = { "stance", "form" }, label = "Stance / form", values = { "0", "1", "2", "3", "4", "5", "6" } },
    { names = { "stealth" }, label = "Stealthed" },
    { names = { "mounted" }, label = "Mounted" },
    { names = { "flying" }, label = "Flying" },
    { names = { "flyable" }, label = "Can fly here" },
    { names = { "advflyable" }, label = "Can skyride here" },
    { names = { "swimming" }, label = "Swimming" },
    { names = { "indoors" }, label = "Indoors" },
    { names = { "outdoors" }, label = "Outdoors" },
    { names = { "resting" }, label = "Resting" },
    { names = { "channeling" }, label = "Channeling", text = true },
    { names = { "group" }, label = "In a group", values = { "party", "raid" } },
    { names = { "pet" }, label = "Have a pet", text = true },
    { names = { "known" }, label = "Spell known", text = true },
    { names = { "equipped", "worn" }, label = "Item type equipped", text = true },
    { names = { "spec" }, label = "Specialization", values = { "1", "2", "3", "4" } },
    { names = { "pvpcombat" }, label = "In PvP combat" },
    { names = { "petbattle" }, label = "In a pet battle" },
    { names = { "canexitvehicle" }, label = "Can exit vehicle" },
    { names = { "house" }, label = "In player housing", values = { "inside", "plot", "editor", "neighborhood" } },
    -- About the interface
    { names = { "mod", "modifier" }, label = "Modifier held",
      values = { "shift", "ctrl", "alt", "lshift", "rshift", "lctrl", "rctrl", "lalt", "ralt" } },
    { names = { "button", "btn" }, label = "Mouse button", values = { "1", "2", "3", "4", "5" } },
    { names = { "actionbar", "bar" }, label = "Action bar page", values = { "1", "2", "3", "4", "5", "6" } },
    { names = { "bonusbar" }, label = "Bonus bar", values = { "1", "2", "3", "4", "5" } },
    { names = { "cursor" }, label = "Something on the cursor" },
    { names = { "extrabar" }, label = "Extra action button shown" },
    { names = { "overridebar" }, label = "Override bar shown" },
    { names = { "possessbar" }, label = "Possess bar shown" },
    { names = { "shapeshift" }, label = "Temporary shapeshift bar" },
    { names = { "vehicleui" }, label = "In a vehicle" },
}

local conditionByName = {}
for _, c in ipairs(M.CONDITIONS) do
    c.key = c.names[1]
    for _, n in ipairs(c.names) do conditionByName[n] = c end
end

function M.ConditionInfo(name) return conditionByName[name] end

-- --------------------------------------------------------------------------
-- Helpers
-- --------------------------------------------------------------------------

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

local function split(s, sep)
    local out = {}
    for part in (s .. sep):gmatch("(.-)" .. sep) do out[#out + 1] = trim(part) end
    return out
end

-- Whitespace-insensitive form, for checking a parse round-trips.
local function norm(s)
    return (trim(s):gsub("%s*([;,%[%]])%s*", "%1"):gsub("%s+", " "):lower())
end

-- --------------------------------------------------------------------------
-- Parsing
-- --------------------------------------------------------------------------

local function parseSet(body)
    local set = { conds = {} }
    if trim(body) == "" then return set end
    for _, item in ipairs(split(body, ",")) do
        local unit = item:match("^@(.+)$")
        local tUnit = item:match("^target%s*=%s*(.+)$")
        if unit or tUnit then
            if set.unit then return nil end
            set.unit = trim(unit or tUnit)
            set.style = unit and "@" or "target="
        elseif item ~= "" then
            set.conds[#set.conds + 1] = item
        else
            return nil
        end
    end
    return set
end

local function parseArg(kind, arg, option)
    if kind == "sequence" then
        local reset, rest = arg:match("^reset=(%S+)%s*(.*)$")
        option.reset = reset
        option.list = (rest or arg) ~= "" and split(rest or arg, ",") or {}
    elseif kind == "list" then
        option.list = arg ~= "" and split(arg, ",") or {}
    else
        option.arg = arg
    end
end

local function parseOption(kind, text)
    local option = { sets = {} }
    local rest = trim(text)
    while rest:sub(1, 1) == "[" do
        local close = rest:find("]", 2, true)
        if not close then return nil end
        local set = parseSet(rest:sub(2, close - 1))
        if not set then return nil end
        option.sets[#option.sets + 1] = set
        rest = trim(rest:sub(close + 1))
    end
    if rest:find("[%[%]]") then return nil end
    parseArg(kind, rest, option)
    return option
end

-- One line of a macro body -> a line table.
function M.ParseLine(text)
    local line = { original = text }
    local cmd, rest = text:match("^%s*(/%S+)%s*(.-)%s*$")
    local info = M.CommandInfo(cmd)
    if not info then
        line.raw = text
        return line
    end
    line.cmd = cmd:lower()
    if info.kind == "text" then
        line.text = rest
        return line
    end
    if info.kind == "none" and rest == "" then
        line.options = { { sets = {}, arg = "" } }
        return line
    end
    line.options = {}
    for _, part in ipairs(split(rest, ";")) do
        local option = parseOption(info.kind, part)
        if not option then
            return { original = text, raw = text }
        end
        line.options[#line.options + 1] = option
    end
    -- Only keep the structure if writing it back means the same thing.
    if norm(M.SerializeLine(line, true)) ~= norm(text) then
        return { original = text, raw = text }
    end
    return line
end

-- A whole macro body.
function M.Parse(body)
    local macro = { lines = {} }
    local lines = split((body or ""):gsub("\r", "") .. "", "\n")
    if #lines == 1 and lines[1] == "" then lines = {} end
    local first = lines[1]
    local show, showArg
    if first then show, showArg = first:match("^%s*(#show%a*)%s*(.-)%s*$") end
    if show and (show:lower() == "#showtooltip" or show:lower() == "#show") then
        macro.show = { kind = show:lower(), arg = showArg, original = first }
        table.remove(lines, 1)
    end
    for _, text in ipairs(lines) do
        if text ~= "" then macro.lines[#macro.lines + 1] = M.ParseLine(text) end
    end
    return macro
end

-- --------------------------------------------------------------------------
-- Writing
-- --------------------------------------------------------------------------

local function serializeSet(set)
    local items = {}
    if set.unit and set.unit ~= "" then
        items[1] = (set.style == "target=" and "target=" or "@") .. set.unit
    end
    for _, c in ipairs(set.conds) do items[#items + 1] = c end
    return "[" .. table.concat(items, ",") .. "]"
end

local function serializeOption(kind, option)
    local sets = {}
    for _, set in ipairs(option.sets) do sets[#sets + 1] = serializeSet(set) end
    local arg
    if kind == "sequence" then
        arg = (option.reset and option.reset ~= "" and ("reset=" .. option.reset .. " ") or "")
            .. table.concat(option.list or {}, ", ")
    elseif kind == "list" then
        arg = table.concat(option.list or {}, ", ")
    else
        arg = option.arg or ""
    end
    arg = trim(arg)
    local head = table.concat(sets)
    if head ~= "" and arg ~= "" then return head .. " " .. arg end
    return head .. arg
end

function M.DescribeOption(kind, option) return serializeOption(kind, option) end
function M.DescribeSet(set) return serializeSet(set) end

local function isEmpty(option)
    return #option.sets == 0 and (option.arg or "") == "" and #(option.list or {}) == 0
end

-- force: build from the structure even if the line wasn't edited.
function M.SerializeLine(line, force)
    if line.raw then return line.raw end
    if line.original and not line.dirty and not force then return line.original end
    local info = M.CommandInfo(line.cmd)
    if info.kind == "text" then
        return line.text ~= "" and (line.cmd .. " " .. line.text) or line.cmd
    end
    local parts = {}
    -- An empty choice (just added, nothing picked yet) is left out.
    for _, option in ipairs(line.options or {}) do
        if not (isEmpty(option) and #line.options > 1) then
            parts[#parts + 1] = serializeOption(info.kind, option)
        end
    end
    local rest = table.concat(parts, "; ")
    return rest ~= "" and (line.cmd .. " " .. rest) or line.cmd
end

function M.Serialize(macro)
    local out = {}
    if macro.show then
        local s = macro.show
        out[1] = (not s.dirty and s.original) or (s.arg ~= "" and (s.kind .. " " .. s.arg) or s.kind)
    end
    for _, line in ipairs(macro.lines) do out[#out + 1] = M.SerializeLine(line) end
    return table.concat(out, "\n")
end

-- --------------------------------------------------------------------------
-- Building blocks for the editor
-- --------------------------------------------------------------------------

function M.NewLine(cmd)
    local info = M.CommandInfo(cmd)
    local line = { cmd = cmd, dirty = true }
    if info.kind == "text" then
        line.text = ""
    else
        line.options = { M.NewOption(info.kind) }
    end
    return line
end

function M.NewOption(kind)
    local option = { sets = {} }
    if kind == "sequence" or kind == "list" then option.list = {} else option.arg = "" end
    return option
end

-- Change a line's command, keeping what still fits.
function M.SetCommand(line, cmd)
    local old = M.CommandInfo(line.cmd)
    local new = M.CommandInfo(cmd)
    line.cmd, line.dirty, line.raw = cmd, true, nil
    if new.kind == "text" then
        line.text = line.text or ""
        line.options = nil
        return
    end
    line.text = nil
    if not line.options or not old or old.kind == "text" then
        line.options = { M.NewOption(new.kind) }
        return
    end
    for _, option in ipairs(line.options) do
        local listy = new.kind == "sequence" or new.kind == "list"
        if listy and not option.list then
            option.list = (option.arg and option.arg ~= "") and { option.arg } or {}
            option.arg = nil
        elseif not listy and option.list then
            option.arg = option.list[1] or ""
            option.list, option.reset = nil, nil
        end
        if new.kind == "none" then option.arg = "" end
    end
end

-- Condition helpers. A condition is found by any of its spellings, with
-- or without "no": returns its index, the spelling used, whether it's
-- negated ("no..."), and its values ("1/2" -> { "1", "2" }).
function M.FindCondition(set, key)
    local c = conditionByName[key] or { names = { key } }
    for i, cond in ipairs(set.conds) do
        local base, value = cond:match("^(%a+):?(.*)$")
        for _, n in ipairs(c.names) do
            local negated = base == "no" .. n
            if base == n or negated then
                local values = {}
                for v in (value or ""):gmatch("[^/]+") do values[#values + 1] = v end
                return i, n, negated, values
            end
        end
    end
end

-- state: "yes", "no" or nil (remove); values: list or nil.
function M.SetConditionParts(set, key, state, values)
    local index, name = M.FindCondition(set, key)
    local text
    if state == "yes" or state == "no" then
        text = (state == "no" and "no" or "") .. (name or key)
        if values and #values > 0 then text = text .. ":" .. table.concat(values, "/") end
    end
    if index and text then
        set.conds[index] = text
    elseif index then
        table.remove(set.conds, index)
    elseif text then
        set.conds[#set.conds + 1] = text
    end
end

-- Older helpers: state ("yes"/"no"/nil) and the value text.
function M.GetCondition(set, key)
    local index, _, negated, values = M.FindCondition(set, key)
    if not index then return nil end
    return negated and "no" or "yes", table.concat(values, "/"), index
end

function M.SetCondition(set, key, state, value)
    local values = {}
    for v in (value or ""):gmatch("[^/]+") do values[#values + 1] = v end
    M.SetConditionParts(set, key, state, values)
end

-- A short, friendly summary of a line for the line list.
function M.Describe(line)
    if line.raw then return line.raw end
    return M.SerializeLine(line, true)
end
