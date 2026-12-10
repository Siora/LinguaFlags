# Contributing

## Code style

| Rule | Standard |
| --- | --- |
| Encoding / line endings | UTF-8 / LF |
| Lua indentation | Four spaces; no literal tabs |
| Lua line width | 120 characters where practical |
| Lua quotes | Prefer double quotes |
| Naming | Descriptive lowerCamelCase for locals/functions, UPPER_SNAKE_CASE for constants |
| Scope | Prefer locals; globals only for required WoW manifests, SavedVariables and slash commands |
| Documentation | English comments for function purpose, API assumptions, side effects and non-obvious decisions |
| Function structure | Guard clauses, clear blocks, one statement per line |
| Compatibility | WoW Forever client Lua; check API availability at runtime |

Use an EditorConfig-compatible editor. StyLua configuration is included; run
`stylua LinguaFlagsDebug tests` to format and inspect the resulting diff.
Formatting alone must not change behaviour.

## Verification

From the repository root, run:

```sh
lua tests/smoke.lua
python3 tests/check_style.py
```

The smoke test uses a mocked game API and checks locale reporting, search
overlap, guild fields, pseudonymization and clearing diagnostics. It does not
replace an in-game test on WoW Forever. A simple style check enforces the most
important layout rules; StyLua may additionally be used for full formatting.

When introducing new behaviour, extend the tests and document live-client
verification in the pull request. Keep changes scoped and use descriptive
commit messages. Propose changes on a branch and open a pull request to main.

## Game API and privacy

- Do not guess a player's language or treat search visibility as proof.
- Treat potentially restricted values as unavailable; don't bypass restrictions.
- Avoid collecting raw player identities or chat contents.
- Do not send unsolicited chat messages or automated search polling.
- Update the README and manifest when changing user-facing behaviour or releases.
