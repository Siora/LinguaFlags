-- Verify channel evidence and UI callbacks with a minimal client stand-in.
local events, filters, registered = {}, {}, {}
local tooltipCallback
SlashCmdList = {}
ChatFrameUtil = {
    AddMessageEventFilter = function(event, callback)
        filters[event] = callback
    end,
}
Enum = { TooltipDataType = { Unit = 2 } }
TooltipDataProcessor = {
    AddTooltipPostCall = function(_, callback)
        tooltipCallback = callback
    end,
}
GameTooltip = {
    AddLine = function(self, value)
        self.last = value
    end,
}
function CreateFrame()
    return {
        RegisterEvent = function(_, event)
            registered[event] = true
        end,
        SetScript = function(_, key, fn)
            events[key] = fn
        end,
    }
end
function GetLocale()
    return "deDE"
end
function issecretvalue(value)
    return value == "SECRET"
end
assert(loadfile("LinguaFlags/Core.lua"))("LinguaFlags")
events.OnEvent(nil, "ADDON_LOADED", "LinguaFlags")
local function chat(event, guid, channel, zone, message)
    return filters[event](nil, event, message or "hello", "Name", "Orcish", channel,
        "", "", zone, 4, "Trade", 1, 10, guid, 99, false)
end
local guid = "Player-1-123"
assert(LinguaFlagsDB.channel == false)
local _, defaultChannel = chat("CHAT_MSG_CHANNEL", guid, "4. Handel - Englisch 31", 2)
assert(defaultChannel == nil)
local _, germanTrade = chat("CHAT_MSG_CHANNEL", "Player-1-321", "Trade - English 31", 2,
    "Suche Schneider mit 300 Skill")
assert(germanTrade:find("de.tga", 1, true))
SlashCmdList.LINGUAFLAGS("channel on")
local discard, result = chat("CHAT_MSG_CHANNEL", guid, "4. Handel - Englisch 31", 2)
assert(discard == false and result:find("en.tga", 1, true))
tooltipCallback(GameTooltip, { guid = guid })
assert(GameTooltip.last:find("Chatkanal-Sprache", 1, true))
local _, known = chat("CHAT_MSG_GUILD", guid, "", 0)
assert(known:find("en.tga", 1, true))
local _, unknown = chat("CHAT_MSG_CHANNEL", "Player-1-456", "Trade - English 31", 0)
assert(unknown == nil)
local _, restricted = chat("CHAT_MSG_CHANNEL", "SECRET", "Trade - English 31", 2)
assert(restricted == nil)
local _, conflict = chat("CHAT_MSG_CHANNEL", guid, "Trade - German 12", 2)
assert(conflict == nil)
GameTooltip.last = nil
tooltipCallback(GameTooltip, { guid = guid })
assert(GameTooltip.last == nil)
local cmd = SlashCmdList.LINGUAFLAGS
cmd("chat off")
assert(LinguaFlagsDB.chat == false)
local _, disabled = chat("CHAT_MSG_CHANNEL", "Player-1-789", "Trade - French 2", 2)
assert(disabled == nil)
cmd("clear")
cmd("chat on")
local _, cleared = chat("CHAT_MSG_GUILD", "Player-1-789", "", 0)
assert(cleared == nil)
for key in pairs(LinguaFlagsDB) do
    assert(key == "chat" or key == "tooltip" or key == "text" or key == "channel")
end
local germanGUID = "Player-1-999"
local _, german = chat("CHAT_MSG_CHANNEL", germanGUID, "General - Orgrimmar", 1, "Suche Schneider mit 300 Skill")
assert(german:find("de.tga", 1, true))
tooltipCallback(GameTooltip, { guid = germanGUID })
assert(GameTooltip.last:find("Text-Hinweis", 1, true))
GameTooltip.GetUnit = function()
    return "Name", "mouseover"
end
function UnitGUID()
    return germanGUID
end
GameTooltip.last = nil
tooltipCallback(GameTooltip, {})
assert(GameTooltip.last:find("de.tga", 1, true))
GameTooltip.last = nil
tooltipCallback(GameTooltip, { guid = "SECRET" })
assert(GameTooltip.last == nil)
local _, short = chat("CHAT_MSG_CHANNEL", "Player-1-101", "General", 1, "LF")
assert(short == nil)
local _, link = chat("CHAT_MSG_CHANNEL", "Player-1-102", "General", 1, "|Hitem:1|h[Suche Schneider]|h")
assert(link == nil)
cmd("channel off")
local _, channelDisabled = chat("CHAT_MSG_CHANNEL", "Player-1-105", "Trade - English 31", 2)
assert(channelDisabled == nil)
cmd("text off")
local _, noText = chat("CHAT_MSG_CHANNEL", "Player-1-103", "General", 1, "Suche Schneider mit 300 Skill")
assert(noText == nil)
cmd("text on")
local eventsToTest = {
    "CHAT_MSG_CHANNEL", "CHAT_MSG_COMMUNITIES_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL",
    "CHAT_MSG_EMOTE", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_WHISPER",
}
for index, event in ipairs(eventsToTest) do
    assert(registered[event] and filters[event])
    local sender = "Player-2-" .. index
    local _, text = chat(event, sender, "", 0, "Suche Schneider mit 300 Skill")
    assert(text:find("de.tga", 1, true), event)
end
-- Learn from a player event without waiting for the visible chat filter.
local hiddenGUID = "Player-2-hidden"
events.OnEvent(nil, "CHAT_MSG_OFFICER", "Suche Schneider", "Name", "Orcish", "", "", "",
    0, 0, "", 1, 1, hiddenGUID)
GameTooltip.last = nil
tooltipCallback(GameTooltip, { guid = hiddenGUID })
assert(GameTooltip.last:find("de.tga", 1, true))
-- Outgoing/private external text must never attribute language to a recipient.
local recipient = "Player-9-recipient"
for _, event in ipairs({
    "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM", "CHAT_MSG_GUILD_DISCORD",
}) do
    local _, text = chat(event, recipient, "", 0, "Suche Schneider")
    assert(text:find("de.tga", 1, true))
end
GameTooltip.last = nil
tooltipCallback(GameTooltip, { guid = recipient })
assert(GameTooltip.last == nil)
assert(not filters.CHAT_MSG_SYSTEM and not filters.CHAT_MSG_MONSTER_SAY and not filters.CHAT_MSG_TEXT_EMOTE)
print("PASS: channel smoke")
