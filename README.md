# LinguaFlags — WoW Forever

Independent language flag addon project. Version **0.1.4-debug** is a diagnostic prototype, not the final flag overlay.

## Installation (Windows)

1. Download the repository ZIP and extract it.
2. Copy only the `LinguaFlagsDebug` directory into `World of Warcraft\_forever_\Interface\AddOns\`.
3. Completely restart the game, enable LinguaFlags Debug at character selection.
4. Type `/lfd help` in chat. No dependencies.

## Test sequence / Testablauf

1. `/lfd own` prints the own text locale and available locale-related API metadata into a local report.
2. Select another player and run `/lfd target`. This lists accessible identity return types and checks for potential direct locale APIs, without guessing undocumented signatures.
3. Open Group Finder and perform a normal search. `/lfd lfg` captures field names and pseudonymous leader IDs.
4. `/lfd categories` shows native category IDs. Optionally try `/lfd search deDE <categoryID>`, wait until the addon says Search captured (five-second settling period), then repeat with `enUS`, `frFR`. This is an explicit user-initiated search only; it may be rejected by the client. No automated polling, protected-action workaround or search retries. It may change currently displayed search results. Do not manually refresh while a test is pending; `/lfd cancel` cancels the capture (not the server request).
5. Better controlled test: ask a second player to list the same activity, with known client locale and preferred online language set differently. Search each language separately, repeat once, and compare matches. Only the leader is attributable, never infer all members' client languages. A missing result or overlap alone does not prove a locale; result limits and listing churn matter.
6. Open Guild Finder, load results, run `/lfd guild` for recruitment locale fields. These describe the guild, not its members.
7. `/lfd report` opens the report. Click Select all and Ctrl+C to copy to chat with the developer. `/lfd clear` clears local diagnostics. `/reload` saves the local report; player aliases reset each session.

The prototype does not store chat messages, player names or GUIDs in the report. Session-local aliases (P1, P2... and G1, G2... for party GUIDs) permit comparing searches.

Version 0.1.1 captures both initial and settled results (one local cache read five seconds later), up to 200 entries. It reports named/readable coverage and separate leader/party overlap, including repeated searches of the same locale. Party GUIDs are not assumed to be stable across searches. Only settled, observed single-language searches of the same category are compared. It does not send addon messages, change account language or contact external servers. Searches use the normal game API only on explicit command. A language filter match is evidence of the listing's search visibility, not yet proof of the client's language. No flags are assigned until validated.

## API references
- https://wowaddons.gg/forever-api/C_LFGList
- https://wowaddons.gg/forever-api/C_ClubFinder
- https://wowaddons.gg/forever-api/Locale
- https://braden1996.github.io/wow-forever-luau-types/api/namespaces/C_LFGList/

## Roadmap
- 0.1: validate client-language sources in live Forever.
- Next: local data model, flag graphics and independent tooltip/chat/group/guild display options, based on validated sources.

## Development

See [CONTRIBUTING.md](CONTRIBUTING.md) for coding standards, formatting and tests.


### Controlled activity search (0.1.2)

Use `/lfd activities 2` to find a dungeon activity ID. Search the same
activity with `/lfd search deDE 2 <activityID>`, then English, French
and German again. Wait for Search captured each time. Use an activity
with fewer than 200 results to avoid the server result cap.

Optionally ask a friend with a known client language to list that activity.
Enter their exact full listing name using `/lfd watch <name>`.
The report only records their session alias and whether it was observed.
Run `/lfd watch` to clear it. The report also records own listings
(hasSelf) where available. A missing listing in a capped or incomplete
sample is not evidence of a language. Do not assign flags from these tests
until the relationship to the client rather than social language is verified.


### Client and preferred online language (0.1.3)

`/lfd own` reports client locale IDs and decodes the account's preferred
online language using the two arrays returned by GetPreferredLocales.
`/lfd guild` reads the own guild's preferred online language separately
from recruitment listings, which are unavailable in the tested client.
These values are not individual character client languages. Missing
mappings remain unknown. No settings are changed or requested automatically.

Live EU mapping observed: preferred IDs 4 (French), 5 (German), 7
(European Spanish), 9 (English), 13 (Russian), 16 (European Portuguese).
Client locale IDs differ; the code reads the live arrays and does not
hardcode this table.


### Cached social records (0.1.4)

Run a normal Who search using the game interface, open the friend list and
guild roster, then use /lfd social. It samples up to three cached Who and
friend records by field name, and one guild roster record by return type.
Optionally use /lfd social 1 after opening a channel roster to sample the
first entry of channel index 1. Channel indexes are not chat shortcut IDs.
No refresh requests, messages, names, notes or GUIDs are logged.

Live tests on build 71346 found that GetPreferredPlaySettings returned the
same own-account values with no arguments, a target unit token, target GUID
or character name. No foreign locale parameter has been validated.
The diagnostic addon does not assign language flags from these results.

## Functional alpha 0.2.0

Copy the separate `LinguaFlags` folder into AddOns and restart the client.
The diagnostic folder remains optional. Flags identify the observed native
Trade channel language, not the player's nationality, client locale or
preferred account language. The live client returned Trade - English 31
and an accessible sender GUID in CHAT_MSG_CHANNEL. Empty channel rosters
do not provide evidence.

The alpha learns only from native Trade events with a recognized language
suffix. The session cache is bounded to 1,000 GUIDs; contradictory evidence
suppresses the flag. No chat text, names, or identifiers are saved to disk,
and no chat or network requests are sent. Chat and tooltip display are
independently controlled with /lf chat on|off and /lf tooltip on|off.
/lf clear clears the session cache. Unknown players have no flag.
Group finder and guild display are not yet implemented.


### 0.2.1 alpha

Chat text can now provide a separate, optional language hint in all supported
chat events, including General. At least two different language-specific words
and a clear lead over the other languages are required. Item links, textures
and shared keywords are excluded. A flag is evidence of message language,
never proof of client language or nationality. Unclear messages are ignored.
Contradictory observations do not yield a player hint; a clearly classified
current message can still display its own language. No message text is stored.
Use /lf text off to disable this source and /lf text on to enable it.
The tooltip checks its own displayed unit when its GUID is missing, without
attempting to access restricted GUIDs. Select a player and use /lf target
to see whether the session cache actually contains a hint for that target.

Native Trade channel evidence is **disabled by default**: the live test
showed the English channel label even when using a German text client.
A channel label alone does not identify its participants' languages.
Use /lf channel on only if you intentionally want channel-context hints;
/lf channel off ignores channel evidence. Text detection remains enabled.


All native player-written chats share the same detection: public/custom
channels, say, yell, custom emotes, guild, officer, communities, party,
raid, raid warning, instance group and incoming whisper. Hidden chat tabs
can still supply accessible observations via native chat events.
Outgoing whispers, Battle.net whispers and guild Discord messages may
display text hints but never assign language to the recipient or external
account. System, NPC, predefined emote and generated messages are excluded.
Restricted messages remain unchanged.
