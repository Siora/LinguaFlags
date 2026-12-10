--- LinguaFlags Debug: read-only diagnostics for the WoW Forever language APIs.
-- Search requests are issued only through an explicit slash command.
-- No character names, GUIDs or chat messages are written to the report.

local ADDON = ...
local MAX_LINES, MAX_RESULTS = 500, 200
local SETTLE_SECONDS, SEARCH_TIMEOUT = 5, 15

local locales = {
    deDE = true,
    enUS = true,
    frFR = true,
    esES = true,
    esMX = true,
    itIT = true,
    ptBR = true,
    ruRU = true,
    koKR = true,
    zhCN = true,
    zhTW = true,
}

-- Session state is intentionally not saved: aliases cannot identify players
-- across client restarts, and search snapshots are only comparable in-session.
local aliases, serial, snapshots = {}, 0, {}
local lastFilter, pending = nil, nil
local issuingSearch = false
local watchedLeader, lastActivity = nil, nil
local frame = CreateFrame("Frame")
local report, edit

-- Value handling and reporting ------------------------------------------------

--- Check for restricted (secret) values before performing Lua operations.
-- The function is optional on clients that do not support secret values.
local function secret(value)
    return type(issecretvalue) == "function" and issecretvalue(value)
end

--- Convert a diagnostic scalar into safe display text; never expand tables.
local function plain(value)
    if secret(value) then
        return "<restricted>"
    end

    local valueType = type(value)
    if valueType == "string" or valueType == "number" or valueType == "boolean" or valueType == "nil" then
        return tostring(value)
    end

    return "<" .. valueType .. ">"
end

--- Assign a session-local pseudonym to an accessible character identifier.
local function alias(value, prefix)
    if secret(value) or type(value) ~= "string" or value == "" then
        return nil
    end

    prefix = prefix or "P"
    local key = prefix .. ":" .. value
    if not aliases[key] then
        serial = serial + 1
        aliases[key] = prefix .. serial
    end

    return aliases[key]
end

--- Append a line to the bounded SavedVariables report.
local function log(message)
    local db = LinguaFlagsDebugDB
    if not db then
        return
    end

    db.lines[#db.lines + 1] = message
    while #db.lines > MAX_LINES do
        table.remove(db.lines, 1)
    end
end

--- Display diagnostic status locally without transmitting a chat message.
local function say(message)
    print("|cff72cdeaLinguaFlags Debug:|r " .. message)
end

--- Call an optional game API and preserve up to eight return values.
-- Missing or rejected functions are recorded, not retried or bypassed.
local function call(label, fn, ...)
    if type(fn) ~= "function" then
        log(label .. ": unavailable")
        return false
    end

    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if not ok then
        log(label .. ": call rejected/error")
        return false
    end

    return true, a, b, c, d, e, f, g, h
end

--- Record available field names, showing values only for language-related keys.
local function fields(label, data)
    if secret(data) or type(data) ~= "table" then
        log(label .. ": " .. plain(data))
        return
    end

    local output = {}
    for key, value in pairs(data) do
        if not secret(key) and type(key) == "string" then
            local lower = key:lower()
            if lower:find("locale", 1, true) or lower:find("language", 1, true) then
                output[#output + 1] = key .. "=" .. plain(value)
            else
                output[#output + 1] = key
            end
        end
    end

    table.sort(output)
    log(label .. ": " .. table.concat(output, ", "))
end

--- Summarize enabled locale keys in a WoW language filter table.
local function filterText(data)
    if secret(data) or type(data) ~= "table" then
        return plain(data)
    end

    local enabled = {}
    for key, value in pairs(data) do
        if not secret(key) and not secret(value) and locales[key] and value == true then
            enabled[#enabled + 1] = key
        end
    end

    table.sort(enabled)
    return #enabled > 0 and table.concat(enabled, ",") or "(none)"
end

-- Diagnostic probes ----------------------------------------------------------

--- Read parallel preferred-locale ID and localized-name arrays.
-- Preferred-play IDs are a separate namespace from client locale IDs.
local function preferredLocales()
    local api = C_AccountServices or {}
    local ok, ids, names = call("GetPreferredLocales", api.GetPreferredLocales)
    local map = {}
    if not ok or secret(ids) or secret(names) or type(ids) ~= "table" or type(names) ~= "table" then
        log("Preferred locale mapping unavailable")
        return map
    end

    for index, id in ipairs(ids) do
        local name = names[index]
        if not secret(id) and type(id) == "number" and not secret(name) and type(name) == "string" then
            map[id] = name
        end
    end
    return map
end

--- Record the client locale IDs independently of preferred-play settings.
local function clientLocales()
    local ok, entries = call("GetAvailableLocaleInfo", GetAvailableLocaleInfo)
    if not ok or secret(entries) or type(entries) ~= "table" then
        return
    end
    for _, entry in ipairs(entries) do
        if not secret(entry) and type(entry) == "table" then
            log("Client locale ID " .. plain(entry.localeId) .. ": " .. plain(entry.localeName))
        end
    end
end

--- Decode the current account or own-guild preferred locale when loaded.
-- Never interpret the numeric ID as a client locale or an individual member's language.
local function preferredSettings(label, api, map)
    local ok, loaded, localeID, localityID = call(label, api.GetPreferredPlaySettings)
    if not ok or secret(loaded) or loaded ~= true then
        log(label .. ": not loaded")
        return
    end
    local name = not secret(localeID) and type(localeID) == "number" and map[localeID] or nil
    log(label .. ": ID=" .. plain(localeID) .. "; language=" .. (name or "unknown")
        .. "; localityID=" .. plain(localityID))
end

--- Inspect the local client's language, build and available language filters.
local function own()
    local ok, locale = call("GetLocale", GetLocale)
    if ok then
        log("Own client: " .. plain(locale))
    end

    local _, version, build, _, toc = call("GetBuildInfo", GetBuildInfo)
    log("Build: " .. plain(version) .. " / " .. plain(build) .. " / " .. plain(toc))

    clientLocales()
    local map = preferredLocales()
    local ids = {}
    for id in pairs(map) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        log("Preferred locale ID " .. id .. ": " .. map[id])
    end
    preferredSettings("Own preferred online language", C_AccountServices or {}, map)

    local lfg = C_LFGList or {}
    local filterFunctions = {
        "GetAvailableLanguageSearchFilter",
        "GetDefaultLanguageSearchFilter",
        "GetLanguageSearchFilter",
    }

    for _, key in ipairs(filterFunctions) do
        local yes, value = call(key, lfg[key])
        if yes then
            log(key .. ": " .. filterText(value))
            fields(key .. " fields", value)
        end
    end
end

--- Inspect an accessible unit without persisting its raw identity.
local function unit(unitToken)
    local ok, guid = call("UnitGUID", UnitGUID, unitToken)
    if not ok or secret(guid) or type(guid) ~= "string" then
        log(unitToken .. ": no accessible GUID")
        return
    end

    local id = alias(guid)
    log("Unit " .. unitToken .. " " .. (id or "<unavailable>"))

    local good, a, b, c, d, e, f, h, i = call("GetPlayerInfoByGUID", GetPlayerInfoByGUID, guid)
    if good then
        local types = { type(a), type(b), type(c), type(d), type(e), type(f), type(h), type(i) }
        log("GetPlayerInfoByGUID: return types " .. table.concat(types, ","))
    end

    local candidates = {
        "UnitLocale",
        "UnitLanguage",
        "UnitClientLocale",
        "GetPlayerLocale",
        "GetPlayerLanguage",
        "GetPlayerClientLocale",
    }

    for _, key in ipairs(candidates) do
        -- Test existence only: undocumented signatures are not guessed.
        log(key .. ": " .. type(_G[key]))
    end
end

--- Summarize a set of pseudonymous identifiers, without persisting raw IDs.
local function sortedAliases(set)
    local sorted = {}
    for key in pairs(set) do
        sorted[#sorted + 1] = key
    end
    table.sort(sorted)
    return sorted
end

--- Count identifiers appearing in both sampled result sets.
local function overlapCount(first, second)
    local count = 0
    for key in pairs(first) do
        if second[key] then
            count = count + 1
        end
    end
    return count
end

--- Compare only settled searches in the same category and activity scope.
local function compareSnapshots(request, leaders, parties)
    local scope = request.category .. ":" .. (request.activity or "all")
    snapshots[scope] = snapshots[scope] or {}
    local previous = snapshots[scope]
    for locale, old in pairs(previous) do
        log("Leader overlap " .. locale .. "/" .. request.locale .. ": " .. overlapCount(old.leaders, leaders))
        log("Party overlap " .. locale .. "/" .. request.locale .. ": " .. overlapCount(old.parties, parties))
    end
    previous[request.locale] = { leaders = leaders, parties = parties }
end

--- Read the current LFG cache; no server request is made by this function.
-- Party GUIDs are listing-level candidates, not verified stable character IDs.
-- A filter match demonstrates search visibility, not proof of client language.
local function capture(label, request, phase)
    local lfg = C_LFGList or {}
    local ok, total, ids = call("GetSearchResults", lfg.GetSearchResults)
    if not ok or secret(ids) or type(ids) ~= "table" then
        log("No accessible search result array")
        return
    end

    log(
        "LFG snapshot " .. label .. "; phase=" .. (phase or "manual")
            .. "; category=" .. (request and request.category or "?")
            .. "; total=" .. plain(total) .. "; observed filter=" .. (lastFilter or "unknown")
    )

    local leaders, parties = {}, {}
    local sampled, readable, named, partyCount = 0, 0, 0, 0
    local selfCount, activityMatches = 0, 0
    log("Activity requested=" .. (request and request.activity or "all")
        .. "; observed=" .. (lastActivity or "unknown"))

    for _, id in ipairs(ids) do
        if sampled >= MAX_RESULTS then
            break
        end

        if not secret(id) and type(id) == "number" then
            sampled = sampled + 1
            local good, data = call("GetSearchResultInfo", lfg.GetSearchResultInfo, id)

            if good and not secret(data) and type(data) == "table" then
                readable = readable + 1
                if not secret(data.hasSelf) and data.hasSelf == true then
                    selfCount = selfCount + 1
                end
                if request and request.activity and not secret(data.activityIDs)
                    and type(data.activityIDs) == "table" then
                    for _, activity in ipairs(data.activityIDs) do
                        if not secret(activity) and activity == request.activity then
                            activityMatches = activityMatches + 1
                            break
                        end
                    end
                end
                local leader = alias(data.leaderName)
                local party = alias(data.partyGUID, "G")
                if party then
                    parties[party] = true
                    partyCount = partyCount + 1
                end

                -- Inspect only the first readable result's schema to keep reports bounded.
                if readable == 1 then
                    fields("Result fields", data)
                end

                local yes, player = call("GetSearchResultLeaderInfo", lfg.GetSearchResultLeaderInfo, id)
                if yes and not secret(player) and type(player) == "table" then
                    leader = leader or alias(player.name)
                    if readable == 1 then
                        fields("Leader fields", player)
                    end
                end

                if leader then
                    leaders[leader] = true
                    named = named + 1
                end

                if readable == 1 and not secret(data.numMembers)
                    and type(data.numMembers) == "number" and data.numMembers > 0 then
                    local yes2, member = call("GetSearchResultPlayerInfo", lfg.GetSearchResultPlayerInfo, id, 1)
                    if yes2 then
                        fields("Member fields", member)
                    end
                end
            end
        end
    end

    local sortedLeaders, sortedParties = sortedAliases(leaders), sortedAliases(parties)
    log("Coverage: sampled=" .. sampled .. "; readable=" .. readable .. "; named=" .. named
        .. "; partyGUID=" .. partyCount)
    log("Distinct leaders (" .. #sortedLeaders .. "): " .. table.concat(sortedLeaders, ","))
    log("Distinct parties (" .. #sortedParties .. "): " .. table.concat(sortedParties, ","))

    log("Self listings=" .. selfCount .. "; requested activity matches=" .. activityMatches)
    if watchedLeader then
        log("Watched leader " .. watchedLeader .. ": " .. (leaders[watchedLeader] and "present" or "not observed"))
    end
    if not secret(total) and type(total) == "number" and (total >= MAX_RESULTS or total > sampled) then
        log("Warning: result cap or incomplete sample; absence is not evidence")
    end

    -- Exclude immediate and unverified snapshots from cross-language comparison.
    if request and phase == "settled" and lastFilter == request.locale
        and lastActivity == (request.activity and tostring(request.activity) or "all") then
        compareSnapshots(request, leaders, parties)
    elseif request and phase == "settled" then
        log("Comparison skipped: requested filter not confirmed by the search hook")
    end
end

--- Read current recruitment locales; never apply them to individual members.
local function guild()
    preferredSettings("Own guild preferred online language", C_GuildInfo or {}, preferredLocales())
    local ok, list = call("ReturnMatchingGuildList", C_ClubFinder and C_ClubFinder.ReturnMatchingGuildList)
    if not ok or secret(list) or type(list) ~= "table" then
        return
    end

    log("Guild recruitment entries: " .. #list)

    for index, data in ipairs(list) do
        if index > 20 then
            break
        end
        if not secret(data) and type(data) == "table" then
            log(
                "Guild " .. index .. ": localeSet=" .. plain(data.localeSet)
                    .. " recruitmentLocale=" .. plain(data.recruitmentLocale)
            )
            if index == 1 then
                fields("Guild fields", data)
            end
        end
    end
end

-- Diagnostic report window ----------------------------------------------------

--- Lazily create the report window and refresh its copyable text.
local function show()
    if not report then
        report = CreateFrame("Frame", "LinguaFlagsDebugReport", UIParent, "BackdropTemplate")
        report:SetSize(620, 420)
        report:SetPoint("CENTER")
        report:SetFrameStrata("DIALOG")
        report:EnableMouse(true)
        report:SetMovable(true)
        report:RegisterForDrag("LeftButton")
        report:SetScript("OnDragStart", function(self)
            self:StartMoving()
        end)
        report:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
        end)
        report:SetBackdrop({
            bgFile = "Interface/Tooltips/UI-Tooltip-Background",
            edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
            edgeSize = 16,
        })
        report:SetBackdropColor(0.04, 0.05, 0.08, 0.98)

        local title = report:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -12)
        title:SetText("LinguaFlags Debug - Diagnostic report")

        local close = CreateFrame("Button", nil, report, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT")

        local scroll = CreateFrame("ScrollFrame", nil, report, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 16, -42)
        scroll:SetPoint("BOTTOMRIGHT", -34, 48)

        edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject(ChatFontNormal)
        edit:SetWidth(555)
        edit:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
        end)
        scroll:SetScrollChild(edit)

        local button = CreateFrame("Button", nil, report, "UIPanelButtonTemplate")
        button:SetSize(180, 25)
        button:SetPoint("BOTTOMLEFT", 16, 12)
        button:SetText("Select all (Ctrl+C)")
        button:SetScript("OnClick", function()
            edit:SetFocus()
            edit:HighlightText()
        end)
    end

    edit:SetText(table.concat(LinguaFlagsDebugDB.lines, "\n"))
    edit:SetCursorPosition(0)
    report:Show()
end

-- Manual searches and event handling -----------------------------------------

--- Start one explicit, user-requested search for a supported locale.
-- Only one request may be pending. No background polling or automatic retry.
local function scan(locale, category, activity)
    if not locales[locale] or not category or category < 1 or category ~= math.floor(category) then
        say("Usage: /lfd search deDE <categoryID> [activityID]")
        return
    end

    if activity and (activity < 1 or activity ~= math.floor(activity)) then
        say("Invalid activity ID.")
        return
    end

    if pending then
        say("A search is pending; wait or /lfd cancel")
        return
    end

    if InCombatLockdown and InCombatLockdown() then
        say("Not in combat.")
        return
    end

    local lfg = C_LFGList or {}
    if type(lfg.Search) ~= "function" then
        say("Search unavailable")
        return
    end

    pending = { locale = locale, category = category, activity = activity }
    lastFilter = "requested " .. locale
    lastActivity = nil
    issuingSearch = true
    local ok
    if activity then
        -- The documented seventh argument narrows results to the selected activity.
        ok = call("Manual C_LFGList.Search", lfg.Search, category, 0, 0, { [locale] = true },
            false, nil, { activity })
    else
        ok = call("Manual C_LFGList.Search", lfg.Search, category, 0, 0, { [locale] = true })
    end
    issuingSearch = false

    if not ok then
        pending = nil
        say("Search rejected. Use the normal group finder and /lfd lfg.")
        return
    end

    -- The token prevents an old timer from cancelling a later search.
    local token = pending
    if C_Timer and C_Timer.After then
        C_Timer.After(SEARCH_TIMEOUT, function()
            if pending == token and not token.received then
                pending = nil
                log("Search timeout")
                say("Search timed out.")
            end
        end)
    end

    say("Search requested; wait for results.")
end

--- List the available native LFG categories for manual experiments.
local function categories()
    local ok, data = call("GetAvailableCategories", C_LFGList and C_LFGList.GetAvailableCategories)
    if ok and type(data) == "table" and not secret(data) then
        for _, id in ipairs(data) do
            if not secret(id) and type(id) == "number" then
                local yes, info = call("GetLfgCategoryInfo", C_LFGList.GetLfgCategoryInfo, id)
                local name = yes and not secret(info) and type(info) == "table" and plain(info.name) or "?"
                log("Category " .. id .. ": " .. name)
            end
        end
    end
    show()
end

--- List native activity IDs without initiating a search.
local function activities(category)
    if not category or category < 1 then
        say("Usage: /lfd activities <categoryID>")
        return
    end
    local lfg = C_LFGList or {}
    local ok, data = call("GetAvailableActivities", lfg.GetAvailableActivities, category)
    if ok and not secret(data) and type(data) == "table" then
        for _, id in ipairs(data) do
            if not secret(id) and type(id) == "number" then
                local yes, name = call("GetActivityFullName", lfg.GetActivityFullName, id)
                log("Activity " .. id .. ": " .. (yes and plain(name) or "?"))
            end
        end
    end
    show()
end

--- Inspect only cached social information; no roster requests are issued.
-- Positional results are represented by types, never by names, notes or GUIDs.
local function returnTypes(label, fn, ...)
    if type(fn) ~= "function" then
        log(label .. ": unavailable")
        return
    end

    local function captureReturns(ok, ...)
        if not ok then
            log(label .. ": call rejected/error")
            return
        end
        local types = {}
        for index = 1, select("#", ...) do
            local value = select(index, ...)
            types[index] = secret(value) and "restricted" or type(value)
        end
        log(label .. ": return types " .. table.concat(types, ","))
    end
    captureReturns(pcall(fn, ...))
end

--- Read a bounded sample of cached table records and report their fields.
local function socialRecords(label, countFunction, recordFunction)
    local ok, count = call(label .. " count", countFunction)
    if not ok or secret(count) or type(count) ~= "number" or count < 0 then
        return
    end
    log(label .. " entries: " .. count)
    for index = 1, math.min(count, 3) do
        local available, data = call(label .. " record", recordFunction, index)
        if available then
            fields(label .. " sample " .. index, data)
        end
    end
end

--- Probe who and friend caches plus guild and selected channel record shapes.
local function social(channel)
    local friends = C_FriendList or {}
    socialRecords("Who", friends.GetNumWhoResults, friends.GetWhoInfo)
    socialRecords("Friend", friends.GetNumFriends, friends.GetFriendInfoByIndex)

    local ok, count = call("GetNumGuildMembers", GetNumGuildMembers)
    if ok and not secret(count) and type(count) == "number" then
        log("Guild roster entries: " .. count)
        if count > 0 then
            returnTypes("GetGuildRosterInfo", GetGuildRosterInfo, 1)
        end
    end

    if channel and channel >= 1 and channel <= 100 and channel == math.floor(channel) then
        local chat = C_ChatInfo or {}
        returnTypes("GetChannelRosterInfo", chat.GetChannelRosterInfo, channel, 1)
    end
    say("Cached social data captured.")
end

--- Dispatch user commands; diagnostics never run implicitly on login.
SLASH_LINGUAFLAGSDEBUG1 = "/lfd"
SlashCmdList.LINGUAFLAGSDEBUG = function(message)
    local command, args = message:match("^(%S*)%s*(.-)%s*$")
    command = command:lower()

    if command == "own" then
        own()
        say("Own API captured.")
    elseif command == "target" then
        unit("target")
        say("Target captured.")
    elseif command == "lfg" then
        capture(args ~= "" and args or "manual")
        say("Current results captured.")
    elseif command == "social" then
        social(tonumber(args))
    elseif command == "guild" then
        guild()
        say("Guild results captured.")
    elseif command == "search" then
        local locale, category, activity = args:match("^(%S+)%s+(%d+)%s+(%d+)$")
        if not locale then
            locale, category = args:match("^(%S+)%s+(%d+)$")
        end
        scan(locale, tonumber(category), tonumber(activity))
    elseif command == "activities" then
        activities(tonumber(args))
    elseif command == "watch" then
        -- Keep the exact name in the existing in-memory alias map, never in logs.
        watchedLeader = args ~= "" and alias(args) or nil
        say(watchedLeader and ("Watching " .. watchedLeader) or "Watch cleared.")
    elseif command == "categories" then
        categories()
    elseif command == "cancel" then
        pending = nil
        say("Pending capture cancelled.")
    elseif command == "clear" then
        pending = nil
        LinguaFlagsDebugDB.lines = {}
        aliases = {}
        serial = 0
        snapshots = {}
        watchedLeader = nil
        say("Local report cleared.")
    elseif command == "report" or command == "" then
        show()
    else
        say(
            "/lfd own | target | lfg [locale] | guild | social [channelIndex] | categories | "
                .. "search <locale> <categoryID> [activityID] | activities <categoryID> | "
                .. "watch <name> | report | clear | cancel"
        )
    end
end

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
frame:RegisterEvent("LFG_LIST_SEARCH_FAILED")

--- Initialize SavedVariables and capture responses to explicit searches.
frame:SetScript("OnEvent", function(_, event, arg)
    if event == "ADDON_LOADED" and arg == ADDON then
        LinguaFlagsDebugDB = type(LinguaFlagsDebugDB) == "table" and LinguaFlagsDebugDB or {}
        LinguaFlagsDebugDB.lines = type(LinguaFlagsDebugDB.lines) == "table" and LinguaFlagsDebugDB.lines or {}
        log("--- New session (player aliases reset) ---")

        -- Observe requested filters without replacing or intercepting the API.
        if C_LFGList and type(C_LFGList.Search) == "function" and hooksecurefunc then
            pcall(hooksecurefunc, C_LFGList, "Search", function(_, _, _, filter, _, _, activityFilter)
                if pending and not issuingSearch then
                    pending = nil
                    log("Pending capture cancelled: another search was observed")
                end
                lastFilter = filterText(filter)
                if secret(activityFilter) then
                    lastActivity = "restricted"
                elseif type(activityFilter) == "table" and #activityFilter == 1
                    and not secret(activityFilter[1]) and type(activityFilter[1]) == "number" then
                    lastActivity = tostring(activityFilter[1])
                elseif activityFilter == nil then
                    lastActivity = "all"
                else
                    lastActivity = "other"
                end
            end)
        end

        say("0.1.4 loaded. /lfd help")
    elseif event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" and pending and not pending.received then
        local request = pending
        request.received = true
        capture(request.locale, request, "initial")

        -- Give the client time to populate leader names in the local cache.
        -- This schedules one local read only, never another search.
        local function finish()
            if pending ~= request then
                return
            end
            pending = nil
            capture(request.locale, request, "settled")
            say("Search captured: " .. request.locale)
        end

        if C_Timer and C_Timer.After then
            say("Results received; waiting for names. Do not refresh.")
            C_Timer.After(SETTLE_SECONDS, finish)
        else
            finish()
        end
    elseif event == "LFG_LIST_SEARCH_FAILED" and pending then
        pending = nil
        log("Search failed")
        say("Search failed.")
    end
end)
