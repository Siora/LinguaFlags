-- Standalone smoke test using mocked WoW APIs; run from the repository root.
local events, hooks = {}, {}

-- Minimal frame stub for event registration, not a full UI emulator.
function CreateFrame()
    return {
        RegisterEvent = function() end,
        SetScript = function(_, key, value)
            events[key] = value
        end,
    }
end

function hooksecurefunc(object, key, callback)
    local original = object[key]
    object[key] = function(...)
        local result = original(...)
        callback(...)
        return result
    end
end

function GetLocale()
    return "deDE"
end

function GetBuildInfo()
    return "1.60.1", "71139", "", 16001
end

function UnitGUID()
    return "Player-123-456"
end

function GetPlayerInfoByGUID()
    return "Warrior", "WARRIOR", "Undead", "Scourge", 2, "Secret Name", "EU", 60
end

function issecretvalue(value)
    return value == "RESTRICTED"
end

function InCombatLockdown()
    return false
end

SlashCmdList = {}
C_AccountServices = {
    GetPreferredPlaySettings = function()
        return 1, 4
    end,
}
C_LFGList = {
    GetAvailableLanguageSearchFilter = function()
        return { deDE = true, enUS = true }
    end,
    Search = function(_, _, _, filter)
        hooks.filter = filter
    end,
    GetSearchResults = function()
        return 2, { 1, 2 }
    end,
    GetSearchResultInfo = function(id)
        return {
            leaderName = id == 1 and "Secret Name" or "Other Name",
            numMembers = 1,
            locale = "deDE",
            comment = "Private message",
        }
    end,
    GetSearchResultLeaderInfo = function()
        return { name = "Secret Name", level = 60 }
    end,
    GetSearchResultPlayerInfo = function()
        return { name = "Other Name", className = "Warrior" }
    end,
}
C_ClubFinder = {
    ReturnMatchingGuildList = function()
        return { { name = "Private Guild", localeSet = true, recruitmentLocale = 3 } }
    end,
}

-- Exercise explicit commands and simulated asynchronous LFG responses.
assert(loadfile("LinguaFlagsDebug/Debug.lua"))("LinguaFlagsDebug")
events.OnEvent(nil, "ADDON_LOADED", "LinguaFlagsDebug")

local command = SlashCmdList.LINGUAFLAGSDEBUG
command("own")
command("target")
command("search deDE 1")
assert(hooks.filter.deDE)
events.OnEvent(nil, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
command("search enUS 1")
assert(hooks.filter.enUS)
events.OnEvent(nil, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
command("guild")

local output = table.concat(LinguaFlagsDebugDB.lines, "\n")
for _, expected in ipairs({
    "Own client: deDE",
    "locale=deDE",
    "Overlap deDE/enUS: 2",
    "recruitmentLocale=3",
}) do
    assert(output:find(expected, 1, true), "Missing: " .. expected)
end

-- Raw player data must not be persisted in the report.
for _, privateValue in ipairs({
    "Secret Name",
    "Other Name",
    "Player-123-456",
    "Private message",
    "Private Guild",
}) do
    assert(not output:find(privateValue, 1, true), "Unexpected raw data: " .. privateValue)
end

command("clear")
assert(#LinguaFlagsDebugDB.lines == 0)
print("PASS: smoke")
