# Umbrella Ranked System

![Version](https://img.shields.io/badge/version-1.9.0-blue)
![Game](https://img.shields.io/badge/game-CS%3AS%20%2F%20CS%3AGO-orange)
![Platform](https://img.shields.io/badge/platform-SourceMod%201.11%2B-green)
![Author](https://img.shields.io/badge/author-Ayrton09-purple)
![Database](https://img.shields.io/badge/database-SQLite%20%2F%20MySQL-lightgrey)
![Languages](https://img.shields.io/badge/languages-33-yellow)
![License](https://img.shields.io/badge/license-GPLv3-blue)

A points-based ranking plugin for Counter-Strike: Source and CS:GO servers running SourceMod.
It tracks points, rank tiers, kills, deaths, KDR, headshots, objectives, playtime, weapon stats and per-session performance, and shows them through chat commands and menus.

## Features

- Points that move with every kill, based on the point difference between killer and victim.
- Bonuses for headshots, dominations, revenges, knife kills, round MVP and objectives (bomb and hostages), plus team win/loss adjustments.
- Penalties for teamkills and suicides. Dying to a bot costs no points.
- Top players, top playtime, weapon leaderboards and session stats.
- Colored chat: every rank tier has its own color, and each stat is shown in a color of its own.
- Works out of the box with a local SQLite database, or with MySQL/MariaDB.
- Every scoring value is a ConVar: tune it without recompiling.
- Translated to all 33 SourceMod languages. Each player reads the messages in their own game language.

## Requirements

- A Counter-Strike: Source or CS:GO dedicated server.
- SourceMod 1.11 or newer (built with 1.12, also compiles on 1.13).
- Optional: a MySQL or MariaDB database. Without one, the plugin uses SQLite.

## Installation

1. Download `umbrella-ranked-X.Y.Z.zip` from the [releases page](https://github.com/Ayrton09/umbrella-ranked/releases).
2. Inside the zip there is a folder named `umbrella-ranked-X.Y.Z`. Copy the **`addons` folder inside it** into your game folder (`cstrike/` on CS:S, `csgo/` on CS:GO). Do not copy the `umbrella-ranked-X.Y.Z` folder itself.
3. Check that these two files ended up in place (names are case-sensitive on Linux):

   ```text
   cstrike/addons/sourcemod/plugins/umbrella_rank.smx
   cstrike/addons/sourcemod/translations/umbrella_ranked.phrases.txt
   ```

4. Restart the server.

That is all: with no database configured the plugin creates `addons/sourcemod/data/sqlite/umbrella_ranked.sq3` and starts ranking.
On the first start SourceMod also creates `cfg/sourcemod/umbrella_ranked.cfg` with every setting.

The translations file is required. If it is missing or outdated the plugin does not load and says so in `addons/sourcemod/logs/errors_*.log`.

## Database

The database is chosen with `sm_rank_database` (in `cfg/sourcemod/umbrella_ranked.cfg`), which names an entry of `addons/sourcemod/configs/databases.cfg`. The connection details (driver, host, user, password) always live in `databases.cfg`, the standard SourceMod place for them.

| Setup | What to do |
| --- | --- |
| **SQLite (default)** | Nothing. If `databases.cfg` has no `ranked_db` entry, the local file `data/sqlite/umbrella_ranked.sq3` is used. |
| **MySQL / MariaDB** | Add an entry to `databases.cfg` and point `sm_rank_database` at it (or name the entry `ranked_db`). |

MySQL entry example, inside the `"Databases" { ... }` block of `databases.cfg`:

```text
"ranked_db"
{
    "driver"    "mysql"
    "host"      "your-db-host"
    "database"  "your-db-name"
    "user"      "your-user"
    "pass"      "your-password"
    "port"      "3306"
}
```

You can also reuse an entry you already have (for example `"default"`) by setting `sm_rank_database "default"`.

Notes:

- The database itself must exist; the plugin creates and updates its tables and indexes on its own. The user needs `SELECT`, `INSERT`, `UPDATE`, `DELETE`, `CREATE`, `ALTER` and `INDEX` on it.
- If the database runs on another machine, it must accept connections from the game server's IP.
- Restart the server after changing `databases.cfg` or `sm_rank_database`.
- If the connection fails, the reason is written to `logs/errors_*.log` and the plugin retries every 30 seconds.
- Switching between SQLite and MySQL does not move existing data: the ranking starts empty in the new database.

## Updating from an older version

1. Replace `umbrella_rank.smx` **and** `umbrella_ranked.phrases.txt` with the ones from the new zip.
2. Restart the server. The database tables are migrated automatically.
3. SourceMod never rewrites an existing `cfg/sourcemod/umbrella_ranked.cfg`, so settings added in newer versions (such as `sm_rank_database`) are not added to it. Either add the lines you need by hand, or delete the file and restart to get a fresh one with every setting (and then re-apply your custom values).

## Commands

| Command | Description |
| --- | --- |
| `!rank` | Two chat lines: your position, tier (in its color) and points, then kills, deaths, KDR, headshots and playtime. |
| `!top` | Top players by points. |
| `!toptime` | Most active players by playtime. |
| `!session` | Two chat lines: session points (green if gained, red if lost) and objectives, then kills, deaths, KDR, headshots and time. |
| `!topweapons` / `!toparmas` | Weapon leaderboards. |
| `!resetrank` / `!rrank` | Resets combat and weapon stats (asks for confirmation). Playtime is kept, and points only go back to `sm_rank_start_points` if you are above it. |

Commands also work with `/` (silent) and, by default, as plain chat words like `rank` or `top` (see `sm_rank_bare_triggers`).

## CVars

All of them are written to `cfg/sourcemod/umbrella_ranked.cfg` on first start.

### General

| CVar | Default | Description |
| --- | ---: | --- |
| `sm_rank_enabled` | `1` | Enables or disables ranked scoring and rank commands. |
| `sm_rank_database` | `ranked_db` | `databases.cfg` entry to use. If it is `ranked_db` and that entry does not exist, the local SQLite file is used. Applies on restart. |
| `sm_rank_min_players` | `2` | Minimum real players online for points to count. |
| `sm_rank_start_points` | `1000` | Points a new player starts with. |
| `sm_rank_min_kills` | `100` | Kills needed to appear in the tops and get a rank position. |
| `sm_rank_cmd_cooldown` | `3.0` | Seconds between rank commands per player. |
| `sm_rank_autosave_interval` | `120.0` | Seconds between automatic saves. `0` disables them. |
| `sm_rank_reset_cooldown_days` | `30` | Days between rank resets. `0` means no cooldown. |
| `sm_rank_bare_triggers` | `1` | `1` = chat words like `rank` or `top` work without `!` or `/`. `0` = a prefix is required. |

`!toptime` and `!session` keep working when scoring is disabled. While there are not enough players, rank commands show the current and required player count.

### Kill formula

| CVar | Default | Description |
| --- | ---: | --- |
| `sm_rank_kill_base` | `2` | Base points for a kill, before the point-difference bonus. |
| `sm_rank_kill_min` | `1` | Minimum points a kill can give (after the difference bonus, before other bonuses). |
| `sm_rank_kill_max` | `15` | Maximum points a kill can give (after the difference bonus, before other bonuses). |
| `sm_rank_diff_step` | `100` | Point difference worth `+1` kill point. |
| `sm_rank_death_multiplier` | `1.0` | Share of the base kill points (without bonuses) that the victim loses. |
| `sm_rank_knife_multiplier` | `2.0` | Multiplier on the killer's points for knife kills. |

### Bonuses and penalties

| CVar | Default | Description |
| --- | ---: | --- |
| `sm_rank_headshot_bonus` | `1` | Extra points for a headshot kill. |
| `sm_rank_domination_bonus` | `2` | Extra points for a domination kill. |
| `sm_rank_revenge_bonus` | `1` | Extra points for a revenge kill. |
| `sm_rank_taser_bonus` | `2` | Extra points for a taser kill (CS:GO only). |
| `sm_rank_assist_points` | `1` | Points for an assist (CS:GO only). |
| `sm_rank_teamkill_penalty` | `5` | Points lost for a teamkill. |
| `sm_rank_suicide_penalty` | `3` | Points lost for a suicide or world damage. |
| `sm_rank_mvp_points` | `1` | Points for the round MVP. |
| `sm_rank_bomb_plant` | `2` | Points for planting the bomb. |
| `sm_rank_bomb_defuse` | `3` | Points for defusing the bomb. |
| `sm_rank_bomb_explode` | `3` | Points for the planter when the bomb explodes. |
| `sm_rank_hostage_rescue` | `3` | Points for rescuing a hostage. |
| `sm_rank_team_win` | `1` | Points for each player of the winning team. |
| `sm_rank_team_loss` | `1` | Points lost by each player of the losing team. |

## Point system

Kill points depend on the point difference between victim and killer:

```text
kill_points = sm_rank_kill_base + (victim_points - killer_points) / sm_rank_diff_step
```

With the defaults that is `2 + (victim_points - killer_points) / 100`, limited to `1` to `15`. Killing stronger players is worth more, and dying to a weaker player costs more.

The victim loses these base points multiplied by `sm_rank_death_multiplier`. Bonuses (headshot, domination, revenge, knife, taser) are added for the killer only: the victim does not lose them.

| Event | Default | CVar |
| --- | ---: | --- |
| Headshot | `+1` | `sm_rank_headshot_bonus` |
| Domination | `+2` | `sm_rank_domination_bonus` |
| Revenge | `+1` | `sm_rank_revenge_bonus` |
| Knife kill | `x2` | `sm_rank_knife_multiplier` |
| Taser kill (CS:GO) | `+2` | `sm_rank_taser_bonus` |
| Assist (CS:GO) | `+1` | `sm_rank_assist_points` |
| Round MVP | `+1` | `sm_rank_mvp_points` |
| Bomb planted / defused / exploded | `+2` / `+3` / `+3` | `sm_rank_bomb_*` |
| Hostage rescued | `+3` | `sm_rank_hostage_rescue` |
| Team win / loss (each player) | `+1` / `-1` | `sm_rank_team_win` / `sm_rank_team_loss` |
| Teamkill | `-5` | `sm_rank_teamkill_penalty` |
| Suicide or world damage | `-3` | `sm_rank_suicide_penalty` |

Bots never give or take points: killing a bot gives nothing, and dying to one only counts as a death.
Killing a player who is already at `0` points gives no points (the kill and its stats still count): that player cannot lose anything, so an account at `0` cannot be farmed.
Points never go below `0`.

## Rank tiers

| Tier | Points | Chat color on CS:S |
| --- | ---: | --- |
| Bronze | below `1000` | `#CD853F` (peru) |
| Silver | `1000+` | `#C0C0C0` (silver) |
| Gold | `1300+` | `#FFD700` (gold) |
| Platinum | `1600+` | `#40E0D0` (turquoise) |
| Diamond | `2000+` | `#00BFFF` (deep sky blue) |
| Master | `2500+` | `#9370D8` (medium purple) |
| Grand Master | `3000+` | `#DC143C` (crimson) |
| Challenger | `5000+` | `#FF00FF` (fuchsia) |

The tier color is used in `!rank` and in the top 1 and top 5 join announcements. CS:GO only has a fixed set of chat colors, so there each tier uses the closest one.

## Translations

`umbrella_ranked.phrases.txt` covers the 33 languages SourceMod supports: Arabic, Brazilian Portuguese, Bulgarian, Chinese (Simplified and Traditional), Czech, Danish, Dutch, English, Finnish, French, German, Greek, Hebrew, Hungarian, Italian, Japanese, Korean, Latin American Spanish, Latvian, Lithuanian, Norwegian, Polish, Portuguese, Romanian, Russian, Slovak, Spanish, Swedish, Thai, Turkish, Ukrainian and Vietnamese.

Each player sees the messages in the language of their game client; announcements to everyone (such as a top player joining) are also sent in each player's own language.

## How data is saved

- Player data loads when the player is authenticated; failed loads are retried up to 3 times.
- Stats are saved on the autosave interval, on disconnect and on map end.
- Saves are ordered and idempotent, so a late or retried save never overwrites newer data.
- Weapon kills are batched and written in one query per player.
- While a rank reset is being processed, that player's saves wait for it to finish.

## Troubleshooting

| Message in `logs/errors_*.log` | Cause and fix |
| --- | --- |
| `Translation phrase "..." not found` (plugin does not load) | `addons/sourcemod/translations/umbrella_ranked.phrases.txt` is missing, unreadable or from another version. Upload the one from the release and restart. |
| `databases.cfg has no "..." entry (set by sm_rank_database)` | `sm_rank_database` names an entry that does not exist in `databases.cfg`. Fix the name or add the entry, then restart. |
| `Could not connect to '...'` | Wrong host, user, password or database name, or the database does not accept the server's IP. The plugin keeps retrying every 30 seconds. |

## Compiling from source

The repository includes the [MultiColors](https://github.com/Bara/Multi-Colors) include files, so it compiles with a stock SourceMod compiler:

```text
spcomp addons/sourcemod/scripting/umbrella_rank.sp -i addons/sourcemod/scripting/include
```

## License

Licensed under the [GNU General Public License v3.0](LICENSE).
