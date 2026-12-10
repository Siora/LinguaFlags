# LinguaFlags development instructions

Read CONTRIBUTING.md before changing this repository.

- Use UTF-8, LF endings, four spaces per indentation level (never hard tabs)
  for Lua and Python, and a trailing newline. Follow .editorconfig.
- Use descriptive names, local variables/functions, double-quoted Lua strings,
  small functions, and a single statement per line; avoid unexplained constants.
- Keep lines within 120 columns where practical. Document non-obvious logic,
  public entry points, game API assumptions, data sources, and limitations in
  English; keep comments accurate when code changes.
- Remain compatible with WoW Forever's Lua dialect; avoid Lua 5.2+ features
  unsupported by the client. No unnecessary dependencies.
- Check optional APIs and restricted values before use. Do not bypass protected
  game actions, guess player languages, or send background requests.
- Store no unnecessary character identity or chat content. Keep diagnostics bounded.
- Keep the README, user-visible commands and version metadata consistent.
- Run the smoke tests and formatting checks before committing. Use separate
  branches and pull requests for subsequent changes; do not merge without
  the maintainer's decision.
