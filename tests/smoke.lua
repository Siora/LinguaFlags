-- Standalone smoke test using mocked WoW APIs; run from the repository root.
local events, hooks = {}, {}
local timers = {}
local namesReady = false
local searches = 0

C_Timer = {
    After = function(seconds, callback)
        timers[seconds] = callback
    end,
}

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
function GetAvailableLocaleInfo()
    return { { localeName = "deDE", localeId = 3 } }
end

C_AccountServices = {
    GetPreferredPlaySettings = function()
        return true, 5, 3
    end,
    GetPreferredLocales = function()
        return { 4, 5, 7, 9, 13, 16 },
            { "French", "German", "European Spanish", "English", "Russian", "European Portuguese" }
    end,
}
C_GuildInfo = {
    GetPreferredPlaySettings = function()
        return true, 5, 3, 0, 0, 1
    end,
}
C_LFGList = {
    GetAvailableLanguageSearchFilter = function()
        return { deDE = true, enUS = true }
    end,
    Search = function(_, _, _, filter, _, _, activityFilter)
        hooks.filter = filter
        hooks.activityFilter = activityFilter
        namesReady = false
        searches = searches + 1
    end,
    GetSearchResults = function()
        return 2, { 1, 2 }
    end,
    GetSearchResultInfo = function(id)
        return {
            leaderName = namesReady and (id == 1 and "Secret Name" or "Other Name") or nil,
            partyGUID = "Party-123-" .. id,
            numMembers = 1,
            activityIDs = { 42 },
            hasSelf = id == 1,
            locale = "deDE",
            comment = "Private message",
        }
    end,
    GetSearchResultLeaderInfo = function()
        return { name = namesReady and "Secret Name" or nil, level = 60 }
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

C_FriendList = {
    GetNumWhoResults = function()
        return 2
    end,
    GetWhoInfo = function()
        return { fullName = "Private Who Name", preferredLocaleID = 9 }
    end,
    GetNumFriends = function()
        return 1
    end,
    GetFriendInfoByIndex = function()
        return { name = "Private Friend Name", notes = "Private Friend Note" }
    end,
}
function GetNumGuildMembers()
    return 1
end
function GetGuildRosterInfo()
    return "Private Roster Name", "Member", 1, 60, "Mage", "Zone", "Private Note"
end
C_ChatInfo = {
    GetChannelRosterInfo = function()
        return "Private Channel Name", false, false, "Private Channel GUID"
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
command("search enUS 1") -- Rejected until the settled capture finishes.
assert(searches == 1)
namesReady = true
timers[5]()
command("search enUS 1")
assert(hooks.filter.enUS)
events.OnEvent(nil, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
namesReady = true
timers[5]()
command("search deDE 1")
events.OnEvent(nil, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
namesReady = true
timers[5]()
assert(searches == 3)
command("guild")
command("social 1")

local output = table.concat(LinguaFlagsDebugDB.lines, "\n")
for _, expected in ipairs({
    "Own client: deDE",
    "Client locale ID 3: deDE",
    "Preferred locale ID 5: German",
    "Own preferred online language: ID=5; language=German",
    "Own guild preferred online language: ID=5; language=German",
    "locale=deDE",
    "Leader overlap deDE/enUS: 2",
    "Party overlap deDE/enUS: 2",
    "Leader overlap deDE/deDE: 2",
    "named=0; partyGUID=2",
    "named=2; partyGUID=2",
    "recruitmentLocale=3",
    "Who entries: 2",
    "preferredLocaleID=9",
    "Friend entries: 1",
    "Guild roster entries: 1",
    "GetGuildRosterInfo: return types string,string,number,number,string,string,string",
    "GetChannelRosterInfo: return types string,boolean,boolean,string",
}) do
    assert(output:find(expected, 1, true), "Missing: " .. expected)
end

-- Raw player data must not be persisted in the report.
for _, privateValue in ipairs({
    "Secret Name",
    "Other Name",
    "Player-123-456",
    "Party-123-",
    "Private message",
    "Private Guild",
    "Private Who Name",
    "Private Friend Name",
    "Private Friend Note",
    "Private Roster Name",
    "Private Note",
    "Private Channel Name",
    "Private Channel GUID",
}) do
    assert(not output:find(privateValue, 1, true), "Unexpected raw data: " .. privateValue)
end

-- A manual refresh during the settling period invalidates the sample.
command("search frFR 1")
events.OnEvent(nil, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
C_LFGList.Search(1, 0, 0, { deDE = true })
timers[5]()
output = table.concat(LinguaFlagsDebugDB.lines, "\n")
assert(output:find("Pending capture cancelled", 1, true))
assert(not output:find("phase=settled; category=1; total=2; observed filter=frFR", 1, true))

-- Focused activity searches must not be compared with broad category searches.
command("watch Secret Name")
command("search deDE 1 42")
assert(hooks.activityFilter[1] == 42)
events.OnEvent(nil, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
namesReady = true
timers[5]()
output = table.concat(LinguaFlagsDebugDB.lines, "\n")
assert(output:find("Activity requested=42; observed=42", 1, true))
assert(output:find("Self listings=1; requested activity matches=2", 1, true))
assert(output:match("Watched leader P%d+: present"))
assert(not output:find("Secret Name", 1, true))

command("clear")
assert(#LinguaFlagsDebugDB.lines == 0)
print("PASS: smoke")
