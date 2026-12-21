# Changelog

All notable changes to Umbrella Ranked System are documented in this file.

## [1.9.0]

### Added
- Each rank tier has its own chat color: Bronze, Silver, Gold, Platinum, Diamond, Master, Grand Master and Challenger. On CS:GO each tier uses the closest of the game's chat colors.
- The top 1 and top 5 join announcements show the player's rank in its tier color.

### Fixed
- Killing a player who is already at 0 points no longer gives points. That player could not lose anything, so an account at 0 could be farmed without limit. The kill and its stats still count.

### Changed
- The victim now loses only the base kill points (the part that depends on the point difference), multiplied by `sm_rank_death_multiplier`. Headshot, domination, revenge, knife and taser bonuses are added for the killer only. Before, the victim also paid the killer's bonuses, so a headshot death cost one point more and a knife death cost double.
- `!rank` and `!session` print two lines: first position, rank and points (or session points and objectives), then the stats. Each stat has its own color: kills green, deaths red, KDR yellow, headshots orange, playtime olive. With every color on a single line the message would not fit in the chat.
- Session points are green when gained, red when lost and grey when unchanged.
- Player names in chat messages are light blue instead of dark purple, which was hard to read on CS:S.
- "Unranked" is shown in grey.
- Built with SourceMod 1.12.0 build 7265.

### Upgrade notes
- Scoring changes on existing servers: deaths cost less when the killer gets bonuses, and killing a player at 0 points gives nothing.
- Upload the new `umbrella_ranked.phrases.txt` together with the plugin: the rank, session and top join messages have new phrases and the plugin will not load with the 1.8.0 file. If you customized those messages, move your changes to `Rank Line`, `Unranked Line`, `Stats Line`, `Session Line`, `Top1 Welcome` and `Top5 Welcome`.

## [1.8.0]

### Added
- `sm_rank_database` (default `ranked_db`): picks which `databases.cfg` entry the plugin uses, so MySQL or SQLite can be chosen from the plugin config, including an entry that already exists such as `default`.
- Works without any database setup: if `databases.cfg` has no `ranked_db` entry, the plugin uses a local SQLite file (`data/sqlite/umbrella_ranked.sq3`). An entry named explicitly in `sm_rank_database` that does not exist is reported as an error instead, so data is never split between two databases by accident.
- Translations for all 33 SourceMod languages. The file now uses `#format` with numbered parameters so each language can order the words naturally.
- The plugin refuses to load, with a clear message, when the translations file is missing, unreadable or from another version. Before, it loaded anyway and threw an error on every chat message.

### Changed
- `sm_rank_min_kills` now defaults to `100`. Existing servers keep the value in their `umbrella_ranked.cfg`.
- The database connection starts after the config is executed, so `sm_rank_database` from `umbrella_ranked.cfg` is respected.
- The top 1 and top 5 join announcements reach each player in their own language instead of the server language.
- The "this command can only be used in-game" reply is translated.
- Log and error messages are in English.
- Menu titles, menu lines and playtime strings use larger buffers, so long translations (Thai, Arabic, Greek, Chinese) are not cut off.
- The rank reset error message says the rank reset failed (it mentioned only weapon stats).
- Removed the cover image from the repository and rewrote the README (installation, database setup, updating, troubleshooting).
- Built with SourceMod 1.12.0 build 7265.

### Upgrade notes
- Upload the new `umbrella_ranked.phrases.txt` together with the plugin: the old file does not have the new phrases and the plugin will not load with it.
- SourceMod does not add new settings to an existing `cfg/sourcemod/umbrella_ranked.cfg`. Add `sm_rank_database` by hand if you need it, or delete the file to regenerate it.

## [1.7.0]

### Fixed
- Domination and revenge bonuses now apply on CS:S. The game sends both fields in `player_death`, but the plugin only read them on CS:GO.
- The round MVP reward now applies on CS:S. `round_mvp` was only hooked on CS:GO.
- Dying to a bot (or to a player whose data is still loading) no longer counts as a suicide. It now counts as a death with no point change, instead of applying the suicide penalty.
- The "back" button of a weapon leaderboard no longer hits the command cooldown when pressed right after opening the weapon menu.

### Changed
- CS:S servers start getting the domination (`+2`), revenge (`+1`) and MVP (`+1`) points with their current values. Set `sm_rank_domination_bonus`, `sm_rank_revenge_bonus` or `sm_rank_mvp_points` to `0` to keep the old scoring.
- The bundled MultiColors include files are now byte-for-byte copies of Bara/Multi-Colors master.
- The rank reset transaction uses the `Transaction` methodmap constructor.
- The plugin info now links to the GitHub repository.
- Built with SourceMod 1.12.0 build 7265.

## [1.6.0]

### Changed
- Updated the bundled MoreColors include to 3.0.1-MC (Multi-Colors upstream), which compiles on SourceMod 1.13. Chat colors behave exactly as before.
- The plugin source now enforces `#pragma semicolon 1` and `#pragma newdecls required`.
- Built with SourceMod 1.12.0 build 7260.

## [1.5.0]

### Fixed
- The database connection is retried every 30 seconds if it fails at startup, instead of leaving the plugin without a database until the next reload.
- Failed player data loads are retried (up to 3 times, 5 seconds apart), instead of leaving the player unranked and unsaved for the whole session.
- Saves and weapon stat flushes are blocked while a rank reset is in progress. Previously `!rank` could force a save mid-reset and the reset could be silently skipped in the database while weapon stats were already deleted.
- Weapon stat batches are no longer retried after a query error. The additive upsert is not idempotent, so a retry could double-count kills when the database reported an error for a query that was actually applied. A failed batch now loses at most the kills accumulated since the previous flush and is logged.
- Weapon kills accumulated while a previous flush was still in flight are no longer lost when the player disconnects.
- Players already connected when the plugin loads get their session data initialized (`!session` showed a playtime measured from 1970).
- The top-5 welcome announcement can no longer fire twice for the same player when two data loads race during connect.
- SQLite index creation uses `CREATE INDEX IF NOT EXISTS` instead of relying on matching the error message text.

### Changed
- Rank commands used from the server console print an "in-game only" notice instead of doing nothing.
- The periodic autosave force-saves players directly instead of artificially marking them dirty first.
- The five rank commands share one precondition gate (in-game check, cooldown, availability, data loaded) instead of five hand-maintained copies.
- Removed the dirty-flag save bookkeeping: every save path already forces a write, so the flag no longer influenced behavior.

## [1.4.1]

### Added
- `sm_rank_bare_triggers` ConVar (default `1`): chat words like `rank` or `top` open the stats without an `!`/`/` prefix. Set to `0` to require a prefix.

### Changed
- Chat triggers respond to plain words again by default (e.g. `top`, `rank`), now toggleable via the ConVar above. The `!` and `/` prefixes always work.

## [1.4.0]

### Added
- **Taser/Zeus kill bonus** (`+2`, additive, CS:GO only).
- **Assist points** (`+1`, awarded to the rival-team assister, CS:GO only).
- **Round MVP reward** (`+1`, CS:GO only).
- **Team win reward** (`+1` to each player on the winning team at round end).
- **Team loss penalty** (`-1` to each player on the losing team at round end).
- **Full ConVar configuration**: every scoring value and timing is now exposed as a ConVar (27 total), written to `cfg/sourcemod/umbrella_ranked.cfg`. Values can be tuned without recompiling.
- New translation phrases `Points Assist` and `Points MVP` in all five languages (en/es/pt/ru/chi).

### Changed
- Adjusted point values: teamkill `-3 → -5`, suicide/world `-2 → -3`, bomb planted `+3 → +2`, bomb defused `+5 → +3`, bomb exploded `+4 → +3`, hostage rescued `+2 → +3`.
- Autosave interval is now configurable (`sm_rank_autosave_interval`, `0` disables it) and applies the value loaded from the config.
- Plugin version `3.0.0 → 1.4.0`.

> The kill formula is unchanged: point-difference scaling (clamped 1–15), headshot (+1), domination (+2), revenge (+1), knife multiplier (x2.0), and the victim losing the killer's earned points.

### Fixed
- Chat triggers (`rank`, `top`, `session`, etc.) no longer swallow normal chat messages: they only respond to the `!` and `/` prefixes.
- Increased the weapon-stats flush buffer (`4096 → 8192`) to prevent data loss when a player accumulates many distinct weapons.
- CS:GO-only `player_death` event keys (`dominated`, `revenge`, `assister`) are now read only on CS:GO.
- Added a divide-by-zero guard for `sm_rank_diff_step`.

### Defaults
All ConVar defaults match the previous behavior, so upgrading changes nothing until the config is edited.
