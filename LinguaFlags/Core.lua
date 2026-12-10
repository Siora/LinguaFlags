-- LinguaFlags: channel language hints, never a claim about a player's client.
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

local function playerGUID(guid)
    return accessible(guid) and type(guid) == "string" and guid:match("^Player%-") ~= nil
end

--- A second different channel language makes the session record ambiguous.
-- Store only bounded GUID-to-channel evidence, never chat content or names.
local function observe(guid, language)
    if not playerGUID(guid) or not language then
        return
    end
    if records[guid] == nil then
        if #order >= MAX_PLAYERS then
            records[table.remove(order, 1)] = nil
        end
        order[#order + 1] = guid
        records[guid] = language
    elseif records[guid] ~= language then
        records[guid] = false
    end
end

local function hint(guid)
    return playerGUID(guid) and records[guid] or nil
end

local function flag(language)
    return "|TInterface\\AddOns\\LinguaFlags\\Flags\\" .. language .. ".tga:12:20|t"
end

local function observeChannel(...)
    observe(select(12, ...), channelLanguage(select(4, ...), select(7, ...)))
end

--- Preserve all event parameters; prefix the displayed message only.
local function filter(_, event, message, ...)
    if event == "CHAT_MSG_CHANNEL" then
        observeChannel(message, ...)
    end
    if not settings or not settings.chat or not accessible(message) or type(message) ~= "string" then
        return false
    end
    local language = hint(select(11, ...))
    if language then
        return false, flag(language) .. " " .. message, ...
    end
    return false
end

local function tooltipPostCall(tooltip, data)
    if not settings or not settings.tooltip or tooltip ~= GameTooltip
        or not accessible(data) or type(data) ~= "table" then
        return
    end
    local language = hint(data.guid)
    if language then
        local label = GetLocale() == "deDE" and "Chatkanal-Sprache (Hinweis)" or "Chat channel language (hint)"
        tooltip:AddLine(flag(language) .. " " .. label, 0.8, 0.8, 0.8)
    end
end

local function status()
    print("LinguaFlags: chat=" .. tostring(settings.chat) .. ", tooltip=" .. tostring(settings.tooltip)
        .. ", observed=" .. #order)
end

SLASH_LINGUAFLAGS1 = "/lf"
SlashCmdList.LINGUAFLAGS = function(message)
    if not settings then
        return
    end
    local option, value = message:lower():match("^(%S*)%s*(%S*)$")
    if (option == "chat" or option == "tooltip") and (value == "on" or value == "off") then
        settings[option] = value == "on"
    elseif option == "clear" then
        records, order = {}, {}
    else
        print("LinguaFlags: /lf chat on|off, /lf tooltip on|off, /lf clear")
    end
    status()
end

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("CHAT_MSG_CHANNEL")
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_CHANNEL" then
        observeChannel(...)
    elseif select(1, ...) == ADDON then
        LinguaFlagsDB = type(LinguaFlagsDB) == "table" and LinguaFlagsDB or {}
        settings = LinguaFlagsDB
        settings.chat = settings.chat ~= false
        settings.tooltip = settings.tooltip ~= false
        if ChatFrameUtil and type(ChatFrameUtil.AddMessageEventFilter) == "function" then
            for _, chatEvent in ipairs({
                "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD",
                "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
                "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_WHISPER",
            }) do
                ChatFrameUtil.AddMessageEventFilter(chatEvent, filter)
            end
        end
        if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, tooltipPostCall)
        end
        print("LinguaFlags 0.2.0-alpha: /lf (chat channel hints only)")
    end
end)
