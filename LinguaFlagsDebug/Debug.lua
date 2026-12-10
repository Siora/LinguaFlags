--- LinguaFlags Debug: read-only diagnostics for the WoW Forever language APIs.
-- Search requests are issued only through an explicit slash command.
-- No character names, GUIDs or chat messages are written to the report.

local ADDON = ...
local MAX_LINES, MAX_RESULTS = 500, 100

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
local function alias(value)
    if secret(value) or type(value) ~= "string" or value == "" then
        return nil
    end

    if not aliases[value] then
        serial = serial + 1
        aliases[value] = "P" .. serial
    end

    return aliases[value]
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

--- Inspect the local client's language, build and available language filters.
local function own()
    local ok, locale = call("GetLocale", GetLocale)
    if ok then
        log("Own client: " .. plain(locale))
    end

    local _, version, build, _, toc = call("GetBuildInfo", GetBuildInfo)
    log("Build: " .. plain(version) .. " / " .. plain(build) .. " / " .. plain(toc))

    local api = C_AccountServices or {}
    local good, a, b, c, d = call("GetPreferredPlaySettings", api.GetPreferredPlaySettings)
    if good then
        -- This return position is a locale candidate, not a verified schema.
        log("Own play settings (only locale candidate, return #2): " .. plain(b))
        log("Other return types: " .. type(a) .. "," .. type(c) .. "," .. type(d))
    end

    local good2, data = call("GetPreferredLocales", api.GetPreferredLocales)
    if good2 then
        fields("Preferred locale structure", data)
    end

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
    log("Unit " .. unitToken .. " " .. id)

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

--- Read the current LFG result set and compare pseudonymous leader identities.
-- A filter match demonstrates search visibility, not proof of client language.
local function capture(label)
    local lfg = C_LFGList or {}
    local ok, total, ids = call("GetSearchResults", lfg.GetSearchResults)
    if not ok or secret(ids) or type(ids) ~= "table" then
        log("No accessible search result array")
        return
    end

    log(
        "LFG snapshot " .. label .. "; total=" .. plain(total)
            .. "; observed filter=" .. (lastFilter or "unknown")
    )

    local set, count = {}, 0

    for _, id in ipairs(ids) do
        if count >= MAX_RESULTS then
            break
        end

        if not secret(id) and type(id) == "number" then
            count = count + 1
            local good, data = call("GetSearchResultInfo", lfg.GetSearchResultInfo, id)

            if good and not secret(data) and type(data) == "table" then
                local leader = alias(data.leaderName)
                if leader then
                    set[leader] = true
                end

                -- Inspect only the first result's schema to keep reports bounded.
                if count == 1 then
                    fields("Result fields", data)
                end

                local yes, player = call("GetSearchResultLeaderInfo", lfg.GetSearchResultLeaderInfo, id)
                if yes and not secret(player) and type(player) == "table" then
                    leader = leader or alias(player.name)
                    if leader then
                        set[leader] = true
                    end
                    if count == 1 then
                        fields("Leader fields", player)
                    end
                end

                if count == 1 and not secret(data.numMembers)
                    and type(data.numMembers) == "number" and data.numMembers > 0 then
                    local yes2, member = call("GetSearchResultPlayerInfo", lfg.GetSearchResultPlayerInfo, id, 1)
                    if yes2 then
                        fields("Member fields", member)
                    end
                end
            end
        end
    end

    local sorted = {}
    for key in pairs(set) do
        sorted[#sorted + 1] = key
    end
    table.sort(sorted)
    log("Accessible leaders (" .. count .. " sampled results): " .. table.concat(sorted, ","))

    if locales[label] then
        for key, old in pairs(snapshots) do
            if key ~= label then
                local overlap = 0
                for player in pairs(set) do
                    if old[player] then
                        overlap = overlap + 1
                    end
                end
                log("Overlap " .. key .. "/" .. label .. ": " .. overlap)
            end
        end
        snapshots[label] = set
    end
end

--- Read current recruitment locales; never apply them to individual members.
local function guild()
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
local function scan(locale, category)
    if not locales[locale] or not category or category < 1 or category ~= math.floor(category) then
        say("Usage: /lfd search deDE <categoryID>")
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

    pending = { locale = locale }
    lastFilter = "requested " .. locale
    local ok = call("Manual C_LFGList.Search", lfg.Search, category, 0, 0, { [locale] = true })

    if not ok then
        pending = nil
        say("Search rejected. Use the normal group finder and /lfd lfg.")
        return
    end

    -- The token prevents an old timer from cancelling a later search.
    local token = pending
    if C_Timer and C_Timer.After then
        C_Timer.After(15, function()
            if pending == token then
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
    elseif command == "guild" then
        guild()
        say("Guild results captured.")
    elseif command == "search" then
        local locale, category = args:match("^(%S+)%s+(%d+)$")
        scan(locale, tonumber(category))
    elseif command == "categories" then
        categories()
    elseif command == "cancel" then
        pending = nil
        say("Pending capture cancelled.")
    elseif command == "clear" then
        LinguaFlagsDebugDB.lines = {}
        aliases = {}
        serial = 0
        snapshots = {}
        say("Local report cleared.")
    elseif command == "report" or command == "" then
        show()
    else
        say(
            "/lfd own | target | lfg [locale] | guild | categories | "
                .. "search <locale> <categoryID> | report | clear | cancel"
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
            pcall(hooksecurefunc, C_LFGList, "Search", function(_, _, _, filter)
                lastFilter = filterText(filter)
            end)
        end

        say("0.1.0 loaded. /lfd help")
    elseif event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" and pending then
        local locale = pending.locale
        pending = nil
        capture(locale)
        say("Search captured: " .. locale)
    elseif event == "LFG_LIST_SEARCH_FAILED" and pending then
        pending = nil
        log("Search failed")
        say("Search failed.")
    end
end)
