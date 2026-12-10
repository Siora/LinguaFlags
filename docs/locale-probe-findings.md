# Locale probe findings — 2026-12-10

Client: WoW Forever 1.60.1, build 71346 (initial report). Debug 0.1.2 tested Gnomeregan (category 2, activity 803).

| Query | Total | Initially named | Settled named | Matching activity |
| --- | ---: | ---: | ---: | ---: |
| deDE | 21 | 0 | 21 | 21 |
| enUS | 17 | 17 | 17 | 17 |
| frFR | 18 | 17 | 18 | 18 |
| deDE repeat | 18 | 17 | 18 | 18 |

All settled entries had readable party GUIDs; no cap warning or own listing was observed. Leader and party overlaps were identical. Pairwise overlaps: first DE/EN 17, first DE/FR 17, EN/FR 17, first DE/repeat DE 16, FR/repeat DE 17, EN/repeat DE 16. The intersection across all four settled leader sets contained 16 aliases; the union contained 23. Across the first three, 17 leaders occurred in every set.

## Interpretation

The activity restriction was effective on this sample. Waiting five seconds resolved missing names. The requested single-language flags were observed at the local call boundary, not verified server-side. The substantial cross-language overlap, comparable with the same-language control, rules out treating a positive search hit as an exclusive client-language label. These results do not establish whether the server ignores these filters, prioritizes languages or uses another language setting. No direct character locale field was returned in prior probes.

## Implementation constraint

Do not assign or cache player flags from LFG filter membership or absence. The next design decision is whether to implement opt-in, client-locale self-reporting between addon users and explicitly separate guild recruitment locales. Guild locale is not an individual player locale. Unknown or ambiguous languages should remain unknown; text inference is a distinct optional source, not client language.

No raw character names, GUIDs or chat content are included in this document.
