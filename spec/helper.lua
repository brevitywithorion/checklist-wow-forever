-- Loads Checklist files into a fresh namespace (no UI unless asked).
local M = {}
local ROOT = "Checklist/"

function M.load(files, setup)
    local ns = {}
    if setup then setup(ns) end
    for _, f in ipairs(files) do
        local chunk = assert(loadfile(ROOT .. f))
        chunk("Checklist", ns)
    end
    return ns
end

-- Probe stub: tables of quest/item/rep/skills you can tweak per test.
function M.probe(state)
    state = state or {}
    state.quests = state.quests or {}
    state.items = state.items or {}
    state.reps = state.reps or {}
    state.skills = state.skills or {}
    return {
        QuestDone = function(id) return state.quests[id] == true end,
        ItemCount = function(id) return state.items[id] or 0 end,
        HasItem = function(id) return (state.items[id] or 0) > 0 end,
        Rep = function(id, name) local r = state.reps[id or name] if r then return r[1], r[2], r[3] end end,
        Skills = function() return state.skills end,
        InGuild = function() return state.guild == true end,
        Saved = function(name) return state.saved and state.saved[name] or false, 3600 end,
        Money = function() return state.money or 0 end,
        Honor = function() return state.honor or 0 end,
        SecondsUntilWeekly = function() return state.untilWeekly or 3 * 86400 end,
        SecondsUntilDaily = function() return state.untilDaily or 3600 end,
        SpellCD = function() return 0 end, ItemCD = function() return 0 end,
        KnowsSpell = function() return false end,
    }, state
end

return M
