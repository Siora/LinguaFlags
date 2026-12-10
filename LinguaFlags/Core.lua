-- LinguaFlags: observed channel and message-language hints, never client locale.
local ADDON = ...
local MAX_PLAYERS = 1000
local TRADE_ZONE_CHANNEL_ID = 2
local records, order = {}, {}
local settings
local frame = CreateFrame("Frame")

local languageLabels = {
    english = "en",
    englisch = "en",
    anglais = "en",
    ["inglés"] = "en",
    ["inglês"] = "en",
    ["Английский"] = "en",
    german = "de",
    deutsch = "de",
    allemand = "de",
    ["alemán"] = "de",
    ["alemão"] = "de",
    ["Немецкий"] = "de",
    french = "fr",
    ["französisch"] = "fr",
    ["français"] = "fr",
    ["francés"] = "fr",
    ["francês"] = "fr",
    ["Французский"] = "fr",
    spanish = "es",
    spanisch = "es",
    espagnol = "es",
    ["español"] = "es",
    espanhol = "es",
    ["Испанский"] = "es",
    portuguese = "pt",
    portugiesisch = "pt",
    portugais = "pt",
    ["portugués"] = "pt",
    ["português"] = "pt",
    ["Португальский"] = "pt",
    russian = "ru",
    russisch = "ru",
    russe = "ru",
    ruso = "ru",
    russo = "ru",
    ["Русский"] = "ru",
}

-- Deliberately conservative multilingual vocabulary. Require two different
-- words and a clear lead; do not classify single words, names or item links.
local wordLists = {
    de = "suche gesucht schneider schurke schlossknacken für mit brauche verkaufe kaufe jemand bitte hätte",
    en = "looking selling buying need somebody anyone please with your mats crafted crafting enchanting",
    fr = "cherche recherche vends achète besoin quelqu'un avec pour merci groupe bonjour",
    es = "busco vendo compro necesito alguien para gracias puedo grupo buenas",
    pt = "procuro vendo compro preciso alguém para obrigado obrigada grupo vocês",
    ru = "ищу куплю продам нужен нужна пожалуйста спасибо кто может группа",
}
local wordMap = {}
for language, words in pairs(wordLists) do
    for word in words:gmatch("%S+") do
        if wordMap[word] == nil then
            wordMap[word] = language
        elseif wordMap[word] ~= language then
            wordMap[word] = false
        end
    end
end

-- Native player-authored message events, all with sender GUID in payload #12.
-- External and outgoing whispers are classified for display only: their GUID
-- may identify a recipient or non-WoW account, not the message author.
local playerEvents = {
    CHAT_MSG_CHANNEL = true,
    CHAT_MSG_COMMUNITIES_CHANNEL = true,
    CHAT_MSG_SAY = true,
    CHAT_MSG_YELL = true,
    CHAT_MSG_EMOTE = true,
    CHAT_MSG_GUILD = true,
    CHAT_MSG_OFFICER = true,
    CHAT_MSG_PARTY = true,
    CHAT_MSG_PARTY_LEADER = true,
    CHAT_MSG_RAID = true,
    CHAT_MSG_RAID_LEADER = true,
    CHAT_MSG_RAID_WARNING = true,
    CHAT_MSG_INSTANCE_CHAT = true,
    CHAT_MSG_INSTANCE_CHAT_LEADER = true,
    CHAT_MSG_WHISPER = true,
}
local displayOnlyEvents = {
    CHAT_MSG_WHISPER_INFORM = true,
    CHAT_MSG_BN_WHISPER = true,
    CHAT_MSG_BN_WHISPER_INFORM = true,
    CHAT_MSG_GUILD_DISCORD = true,
}

local function accessible(value)
    return not (type(issecretvalue) == "function" and issecretvalue(value))
end

--- Only native Trade events with an explicit language suffix provide evidence.
local function channelLanguage(channelName, zoneChannelID)
    if not accessible(channelName) or not accessible(zoneChannelID)
        or type(channelName) ~= "string" or zoneChannelID ~= TRADE_ZONE_CHANNEL_ID then
        return nil
    end
    local label = channelName:match(" %- (.-) %d+$")
    return label and (languageLabels[label] or languageLabels[label:lower()]) or nil
end

--- Classify only the visible natural-language text, never persist the text.
local function messageLanguage(message)
    if not accessible(message) or type(message) ~= "string" then
        return nil
    end
    local clean = message:gsub("|H.-|h.-|h", " "):gsub("|T.-|t", " "):gsub("|A.-|a", " ")
    clean = clean:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
    local seen, scores = {}, {}
    for word in clean:gmatch("[%a\128-\255]+") do
        local language = wordMap[word]
        if language and not seen[word] then
            seen[word] = true
            scores[language] = (scores[language] or 0) + 1
        end
    end
    local best, highest, second = nil, 0, 0
    for language, score in pairs(scores) do
        if score > highest then
            best, second, highest = language, highest, score
        elseif score > second then
            second = score
        end
    end
    if highest >= 2 and highest - second >= 2 then
        return best
    end
end

local function playerGUID(guid)
    return accessible(guid) and type(guid) == "string" and guid:match("^Player%-") ~= nil
end

--- Track each source separately; contradictory observations never become
-- a player-language claim. Only the current message may have its own hint.
local function observe(guid, language, source)
    if not playerGUID(guid) or not language then
        return
    end
    if records[guid] == nil then
        if #order >= MAX_PLAYERS then
            records[table.remove(order, 1)] = nil
        end
        order[#order + 1] = guid
        records[guid] = {}
    end
    local record = records[guid]
    if record[source] == nil then
        record[source] = language
    elseif record[source] ~= language then
        record[source] = false
    end
end

local function hint(guid)
    local record = playerGUID(guid) and records[guid]
    if not record then
        return nil
    end
    local channel, written
    if settings and settings.channel then
        channel = record.channel
    end
    if settings and settings.text then
        written = record.written
    end
    if channel == false or written == false or (channel and written and channel ~= written) then
        return nil
    end
    if written then
        return written, "written"
    end
    return channel, "channel"
end

local function flag(language)
    return "|TInterface\\AddOns\\LinguaFlags\\Flags\\" .. language .. ".tga:12:20|t"
end

local function observeChannel(...)
    if not settings or not settings.channel then
        return
    end
    observe(select(12, ...), channelLanguage(select(4, ...), select(7, ...)), "channel")
end

--- Learn only from an accessible sender GUID, even for hidden chat tabs.
-- The current message may still be classified without a character identity
-- for external or outgoing messages; those never enter the player cache.
local function observeMessage(event, message, ...)
    if not settings or not accessible(message) or type(message) ~= "string" then
        return nil
    end
    if event == "CHAT_MSG_CHANNEL" then
        observeChannel(message, ...)
    end
    local guid = select(11, ...)
    if not accessible(guid) then
        return nil
    end
    if displayOnlyEvents[event] then
        return settings.text and messageLanguage(message) or nil
    end
    if not playerEvents[event] or not playerGUID(guid) then
        return nil
    end
    local written = settings.text and messageLanguage(message) or nil
    observe(guid, written, "written")
    return written or hint(guid)
end

--- Preserve all event parameters; prefix the displayed message only.
local function filter(_, event, message, ...)
    local language = observeMessage(event, message, ...)
    if settings and settings.chat and language then
        return false, flag(language) .. " " .. message, ...
    end
    return false
end

--- The unit tooltip may omit its GUID; use its own displayed unit when
-- available, never the current target or mouseover as an unrelated fallback.
local function tooltipGUID(tooltip, data)
    if not accessible(data.guid) then
        return nil
    end
    if playerGUID(data.guid) then
        return data.guid
    end
    if data.guid ~= nil or type(tooltip.GetUnit) ~= "function" or type(UnitGUID) ~= "function" then
        return nil
    end
    local _, unit = tooltip:GetUnit()
    if accessible(unit) and type(unit) == "string" then
        return UnitGUID(unit)
    end
end

local function tooltipPostCall(tooltip, data)
    if not settings or not settings.tooltip or tooltip ~= GameTooltip
        or not accessible(data) or type(data) ~= "table" then
        return
    end
    local language, source = hint(tooltipGUID(tooltip, data))
    if language then
        local german = GetLocale() == "deDE"
        local label = german and "Chatkanal-Sprache (Hinweis)" or "Chat channel language (hint)"
        if source == "written" then
            label = german and "Chatsprache (Text-Hinweis)" or "Chat language (text hint)"
        end
        tooltip:AddLine(flag(language) .. " " .. label, 0.8, 0.8, 0.8)
    end
end

local function status()
    print("LinguaFlags: chat=" .. tostring(settings.chat) .. ", tooltip=" .. tostring(settings.tooltip)
        .. ", text=" .. tostring(settings.text) .. ", channel=" .. tostring(settings.channel)
        .. ", observed=" .. #order)
end

SLASH_LINGUAFLAGS1 = "/lf"
SlashCmdList.LINGUAFLAGS = function(message)
    if not settings then
        return
    end
    local option, value = message:lower():match("^(%S*)%s*(%S*)$")
    local validOption = option == "chat" or option == "tooltip" or option == "text" or option == "channel"
    if validOption and (value == "on" or value == "off") then
        settings[option] = value == "on"
    elseif option == "target" then
        local language, source = hint(type(UnitGUID) == "function" and UnitGUID("target"))
        print("LinguaFlags target: " .. (language or "unknown") .. " (" .. (source or "no evidence") .. ")")
    elseif option == "clear" then
        records, order = {}, {}
    else
        print("LinguaFlags: /lf chat|tooltip|text|channel on|off, /lf target, /lf clear")
    end
    status()
end

frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, ...)
    if playerEvents[event] then
        observeMessage(event, ...)
    elseif event == "ADDON_LOADED" and select(1, ...) == ADDON then
        LinguaFlagsDB = type(LinguaFlagsDB) == "table" and LinguaFlagsDB or {}
        settings = LinguaFlagsDB
        settings.chat = settings.chat ~= false
        settings.tooltip = settings.tooltip ~= false
        settings.text = settings.text ~= false
        settings.channel = settings.channel == true
        for eventName in pairs(playerEvents) do
            frame:RegisterEvent(eventName)
        end
        if ChatFrameUtil and type(ChatFrameUtil.AddMessageEventFilter) == "function" then
            for eventName in pairs(playerEvents) do
                ChatFrameUtil.AddMessageEventFilter(eventName, filter)
            end
            for eventName in pairs(displayOnlyEvents) do
                ChatFrameUtil.AddMessageEventFilter(eventName, filter)
            end
        end
        if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, tooltipPostCall)
        end
        print("LinguaFlags 0.2.1-alpha: /lf (observed language hints)")
    end
end)
