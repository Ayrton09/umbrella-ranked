#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <multicolors>

// =============================================================================
// VARIABLES GLOBALES
// =============================================================================
#define RANK_DB_CONNECTION "ranked_db"
#define RANK_SQLITE_FALLBACK "umbrella_ranked"
#define RANK_TOP1_SOUND "buttons/bell1.wav"
#define RANK_MIN_POINTS 0
#define RANK_DB_MAX_RETRIES 3
#define RANK_DB_RETRY_DELAY 5.0
#define RANK_DB_CONNECT_RETRY_DELAY 30.0
#define RANK_MAX_WEAPON_DELTAS 64
EngineVersion g_GameEngine;
Database g_hDatabase = null;
char g_szDriver[16];
char g_szDbConfName[64];
bool g_bDbConnectStarted;

// Toda frase que el plugin usa: si falta alguna, el archivo de traducciones
// no está o es de otra versión, y cada mensaje de chat tiraría un error.
static const char g_szRequiredPhrases[][] =
{
    "Rank Line", "Unranked Line", "Stats Line", "Top1 Welcome", "Top5 Welcome", "Cooldown Message",
    "Points Kill Change", "Points Death Change", "Points Teamkill Penalty", "Points Suicide Penalty",
    "Points Assist", "Points MVP", "Objective Bomb Planted", "Objective Bomb Defused",
    "Objective Bomb Exploded", "Objective Hostage Rescued", "Session Line", "Rank Disabled",
    "Rank Not Enough Players", "Data Loading", "Command In Game Only", "Time Format Days", "Time Format",
    "Top Time Title", "Time Line First", "Time Line Rest", "Top Title", "Top Line First", "Top Line Rest",
    "Weapon Menu Title", "Top Weapon Title", "Weapon Line First", "Weapon Line Rest",
    "Rank Position Error", "Top Load Error", "No Ranked Players Yet", "Top Time Load Error",
    "No Playtime Yet", "Weapon Menu Load Error", "No Weapons Yet", "Weapon Top Load Error",
    "No Weapon Kills Yet", "Reset Rank Cooldown", "Reset Rank Success", "Reset Rank Error",
    "Reset Rank In Progress", "Reset Rank Confirm Title", "Reset Rank Confirm Yes", "Reset Rank Confirm No"
};

// Tiers de mayor a menor: puntos mínimos, nombre y color.
// CS:S usa colores con nombre de MoreColors; CS:GO solo tiene su paleta fija de colors.inc.
static const int g_iRankTierMinPoints[] = { 5000, 3000, 2500, 2000, 1600, 1300, 1000, 0 };
static const char g_szRankTierNames[][] =
{
    "Challenger", "Grand Master", "Master", "Diamond", "Platinum", "Gold", "Silver", "Bronze"
};
static const char g_szRankTierColorCSS[][] =
{
    "{fuchsia}", "{crimson}", "{mediumpurple}", "{deepskyblue}", "{turquoise}", "{gold}", "{silver}", "{peru}"
};
static const char g_szRankTierColorCSGO[][] =
{
    "{darkred}", "{lightred}", "{orchid}", "{darkblue}", "{bluegrey}", "{yellow}", "{grey}", "{orange}"
};

int g_iKills[MAXPLAYERS + 1];
int g_iDeaths[MAXPLAYERS + 1];
int g_iPoints[MAXPLAYERS + 1];
int g_iPlayTime[MAXPLAYERS + 1];
int g_iSessionStart[MAXPLAYERS + 1];
int g_iLastReset[MAXPLAYERS + 1];
int g_iHeadshots[MAXPLAYERS + 1];
int g_iDominations[MAXPLAYERS + 1];
int g_iRevenges[MAXPLAYERS + 1];
int g_iTeamKills[MAXPLAYERS + 1];
int g_iSuicides[MAXPLAYERS + 1];
int g_iBombPlants[MAXPLAYERS + 1];
int g_iBombDefuses[MAXPLAYERS + 1];
int g_iBombExplosions[MAXPLAYERS + 1];
int g_iHostagesRescued[MAXPLAYERS + 1];

int g_iConnectTime[MAXPLAYERS + 1];
int g_iSessionPoints[MAXPLAYERS + 1];
int g_iSessionKills[MAXPLAYERS + 1];
int g_iSessionDeaths[MAXPLAYERS + 1];
int g_iSessionHeadshots[MAXPLAYERS + 1];
int g_iSessionObjectives[MAXPLAYERS + 1];

bool g_bDataLoaded[MAXPLAYERS + 1];
int g_iLoadRetryCount[MAXPLAYERS + 1];
int g_iSaveSequence[MAXPLAYERS + 1];

float g_fLastCmdTime[MAXPLAYERS + 1];
bool g_bResetInProgress[MAXPLAYERS + 1];

ConVar g_cvRankEnabled;
ConVar g_cvMinPlayers;
ConVar g_cvDatabase;

ConVar g_cvStartPoints;
ConVar g_cvMinKills;
ConVar g_cvCmdCooldown;
ConVar g_cvAutosaveInterval;
ConVar g_cvResetCooldownDays;
ConVar g_cvBareTriggers;

ConVar g_cvKillBase;
ConVar g_cvKillMin;
ConVar g_cvKillMax;
ConVar g_cvDiffStep;
ConVar g_cvDeathMultiplier;
ConVar g_cvHeadshotBonus;
ConVar g_cvDominationBonus;
ConVar g_cvRevengeBonus;
ConVar g_cvKnifeMultiplier;
ConVar g_cvTaserBonus;
ConVar g_cvAssistPoints;
ConVar g_cvTeamkillPenalty;
ConVar g_cvSuicidePenalty;
ConVar g_cvMvpPoints;
ConVar g_cvBombPlant;
ConVar g_cvBombDefuse;
ConVar g_cvBombExplode;
ConVar g_cvHostageRescue;
ConVar g_cvTeamWin;
ConVar g_cvTeamLoss;

Handle g_hAutoSaveTimer = null;

char g_szWeaponDeltaName[MAXPLAYERS + 1][RANK_MAX_WEAPON_DELTAS][32];
int g_iWeaponDeltaKills[MAXPLAYERS + 1][RANK_MAX_WEAPON_DELTAS];
int g_iWeaponDeltaCount[MAXPLAYERS + 1];
int g_iWeaponFlushesInFlight[MAXPLAYERS + 1];

public Plugin myinfo =
{
    name = "Umbrella Ranked System",
    author = "Ayrton09",
    description = "Ranking System: Points, KDR, Time & Weapons (CS:GO/CS:S)",
    version = "1.9.0",
    url = "https://github.com/Ayrton09/umbrella-ranked"
};

// =============================================================================
// INICIO / FIN
// =============================================================================
public void OnPluginStart()
{
    g_GameEngine = GetEngineVersion();
    if (g_GameEngine != Engine_CSGO && g_GameEngine != Engine_CSS)
    {
        SetFailState("This plugin only supports CS:GO and CS:S.");
    }

    LoadTranslations("umbrella_ranked.phrases.txt");
    CheckTranslations();

    g_cvRankEnabled = CreateConVar("sm_rank_enabled", "1", "1 = Enabled, 0 = Disabled.", _, true, 0.0, true, 1.0);
    g_cvMinPlayers = CreateConVar("sm_rank_min_players", "2", "Minimum real players required for ranked points to count.", _, true, 0.0);
    g_cvDatabase = CreateConVar("sm_rank_database", RANK_DB_CONNECTION, "Entry of addons/sourcemod/configs/databases.cfg to use (MySQL or SQLite). If it is ranked_db and that entry does not exist, a local SQLite file (data/sqlite/umbrella_ranked.sq3) is used. Applies on server restart.");

    g_cvStartPoints = CreateConVar("sm_rank_start_points", "1000", "Points a new player starts with.", _, true, 0.0);
    g_cvMinKills = CreateConVar("sm_rank_min_kills", "100", "Minimum kills required to appear in tops / be ranked.", _, true, 0.0);
    g_cvCmdCooldown = CreateConVar("sm_rank_cmd_cooldown", "3.0", "Cooldown (seconds) between rank commands per player.", _, true, 0.0);
    g_cvAutosaveInterval = CreateConVar("sm_rank_autosave_interval", "120.0", "Interval (seconds) between automatic saves. 0 = disabled.", _, true, 0.0);
    g_cvResetCooldownDays = CreateConVar("sm_rank_reset_cooldown_days", "30", "Days a player must wait between rank resets. 0 = no cooldown.", _, true, 0.0);
    g_cvBareTriggers = CreateConVar("sm_rank_bare_triggers", "1", "1 = chat words like 'rank' or 'top' open the stats without an ! or / prefix. 0 = require ! or /.", _, true, 0.0, true, 1.0);

    g_cvKillBase = CreateConVar("sm_rank_kill_base", "2", "Base points for a kill (before point-difference bonus).", _, true, 0.0);
    g_cvKillMin = CreateConVar("sm_rank_kill_min", "1", "Minimum points a kill can grant (after difference bonus, before other bonuses).", _, true, 0.0);
    g_cvKillMax = CreateConVar("sm_rank_kill_max", "15", "Maximum points a kill can grant (after difference bonus, before other bonuses).", _, true, 0.0);
    g_cvDiffStep = CreateConVar("sm_rank_diff_step", "100", "Point difference per +1 kill bonus (killing higher-ranked players is worth more).", _, true, 1.0);
    g_cvDeathMultiplier = CreateConVar("sm_rank_death_multiplier", "1.0", "Multiplier on the base kill points (without bonuses) to compute what the victim loses.", _, true, 0.0);
    g_cvHeadshotBonus = CreateConVar("sm_rank_headshot_bonus", "1", "Extra points for a headshot kill (killer only, the victim does not lose them).", _, true, 0.0);
    g_cvDominationBonus = CreateConVar("sm_rank_domination_bonus", "2", "Extra points for a domination kill (killer only, the victim does not lose them).", _, true, 0.0);
    g_cvRevengeBonus = CreateConVar("sm_rank_revenge_bonus", "1", "Extra points for a revenge kill (killer only, the victim does not lose them).", _, true, 0.0);
    g_cvKnifeMultiplier = CreateConVar("sm_rank_knife_multiplier", "2.0", "Multiplier on the killer's points for a knife kill (the victim only loses the base points).", _, true, 0.0);
    g_cvTaserBonus = CreateConVar("sm_rank_taser_bonus", "2", "Extra points for a taser/zeus kill (CS:GO, killer only).", _, true, 0.0);
    g_cvAssistPoints = CreateConVar("sm_rank_assist_points", "1", "Points for an assist (CS:GO only).", _, true, 0.0);
    g_cvTeamkillPenalty = CreateConVar("sm_rank_teamkill_penalty", "5", "Points lost for a teamkill.", _, true, 0.0);
    g_cvSuicidePenalty = CreateConVar("sm_rank_suicide_penalty", "3", "Points lost for suicide or world damage.", _, true, 0.0);
    g_cvMvpPoints = CreateConVar("sm_rank_mvp_points", "1", "Points for being the round MVP.", _, true, 0.0);
    g_cvBombPlant = CreateConVar("sm_rank_bomb_plant", "2", "Points for planting the bomb.", _, true, 0.0);
    g_cvBombDefuse = CreateConVar("sm_rank_bomb_defuse", "3", "Points for defusing the bomb.", _, true, 0.0);
    g_cvBombExplode = CreateConVar("sm_rank_bomb_explode", "3", "Points for your planted bomb exploding.", _, true, 0.0);
    g_cvHostageRescue = CreateConVar("sm_rank_hostage_rescue", "3", "Points for rescuing a hostage.", _, true, 0.0);
    g_cvTeamWin = CreateConVar("sm_rank_team_win", "1", "Points for each player on the winning team at round end.", _, true, 0.0);
    g_cvTeamLoss = CreateConVar("sm_rank_team_loss", "1", "Points lost for each player on the losing team at round end.", _, true, 0.0);

    AutoExecConfig(true, "umbrella_ranked");

    RegConsoleCmd("sm_rank", Command_Rank);
    RegConsoleCmd("sm_top", Command_Top);
    RegConsoleCmd("sm_toparmas", Command_WeaponMenu);
    RegConsoleCmd("sm_topweapons", Command_WeaponMenu);
    RegConsoleCmd("sm_toptime", Command_TopTime);
    RegConsoleCmd("sm_session", Command_Session);
    RegConsoleCmd("sm_resetrank", Command_ResetRank);
    RegConsoleCmd("sm_rrank", Command_ResetRank);
    AddCommandListener(Command_Say, "say");
    AddCommandListener(Command_Say, "say_team");

    HookEvent("player_death", Event_PlayerDeath);
    HookEvent("bomb_planted", Event_BombPlanted);
    HookEvent("bomb_defused", Event_BombDefused);
    HookEvent("bomb_exploded", Event_BombExploded);
    HookEvent("hostage_rescued", Event_HostageRescued);
    HookEvent("round_end", Event_RoundEnd);
    HookEvent("round_mvp", Event_RoundMVP);

    StartAutoSaveTimer();
}

public void OnConfigsExecuted()
{
    PrecacheTop1Sound();
    StartAutoSaveTimer();

    // La conexión espera al cfg para respetar sm_rank_database.
    if (!g_bDbConnectStarted)
    {
        g_bDbConnectStarted = true;
        ConnectDatabase();
    }
}

void CheckTranslations()
{
    for (int i = 0; i < sizeof(g_szRequiredPhrases); i++)
    {
        if (!TranslationPhraseExists(g_szRequiredPhrases[i]))
        {
            SetFailState("Translation phrase \"%s\" not found: addons/sourcemod/translations/umbrella_ranked.phrases.txt is missing, unreadable or from another version. Upload the one from this release and restart the server.", g_szRequiredPhrases[i]);
        }
    }
}

public void OnMapStart()
{
    PrecacheTop1Sound();
}

public void OnMapEnd()
{
    SaveAllClientsData();
}

public void OnPluginEnd()
{
    SaveAllClientsData();

    if (g_hAutoSaveTimer != null)
    {
        delete g_hAutoSaveTimer;
        g_hAutoSaveTimer = null;
    }

}

// =============================================================================
// UTILIDADES Y SISTEMA ANTI-SPAM
// =============================================================================
void ClearWeaponDeltas(int client)
{
    if (client <= 0 || client > MaxClients)
    {
        return;
    }

    for (int i = 0; i < RANK_MAX_WEAPON_DELTAS; i++)
    {
        g_szWeaponDeltaName[client][i][0] = '\0';
        g_iWeaponDeltaKills[client][i] = 0;
    }

    g_iWeaponDeltaCount[client] = 0;
}

void ResetClientData(int client)
{
    g_iKills[client] = 0;
    g_iDeaths[client] = 0;
    g_iPoints[client] = g_cvStartPoints.IntValue;
    g_iPlayTime[client] = 0;
    g_iSessionStart[client] = GetTime();
    g_iLastReset[client] = 0;
    g_iHeadshots[client] = 0;
    g_iDominations[client] = 0;
    g_iRevenges[client] = 0;
    g_iTeamKills[client] = 0;
    g_iSuicides[client] = 0;
    g_iBombPlants[client] = 0;
    g_iBombDefuses[client] = 0;
    g_iBombExplosions[client] = 0;
    g_iHostagesRescued[client] = 0;
    g_iConnectTime[client] = GetTime();
    g_iSessionPoints[client] = 0;
    g_iSessionKills[client] = 0;
    g_iSessionDeaths[client] = 0;
    g_iSessionHeadshots[client] = 0;
    g_iSessionObjectives[client] = 0;

    g_bDataLoaded[client] = false;
    g_iLoadRetryCount[client] = 0;
    g_iSaveSequence[client] = 0;
    g_fLastCmdTime[client] = 0.0;
    g_bResetInProgress[client] = false;
    g_iWeaponFlushesInFlight[client] = 0;

    ClearWeaponDeltas(client);
}

int ClampInt(int value, int minValue, int maxValue)
{
    if (value < minValue)
    {
        return minValue;
    }

    if (value > maxValue)
    {
        return maxValue;
    }

    return value;
}

int ApplyPointDelta(int client, int delta)
{
    if (client <= 0 || client > MaxClients)
    {
        return 0;
    }

    int minPoints = RANK_MIN_POINTS;
    int oldPoints = g_iPoints[client];
    g_iPoints[client] += delta;

    if (g_iPoints[client] < minPoints)
    {
        g_iPoints[client] = minPoints;
    }

    int appliedDelta = g_iPoints[client] - oldPoints;
    g_iSessionPoints[client] += appliedDelta;
    return appliedDelta;
}

bool IsKnifeKill(const char[] weapon)
{
    return (StrContains(weapon, "knife", false) != -1 || StrContains(weapon, "bayonet", false) != -1);
}

bool IsTaserKill(const char[] weapon)
{
    return (StrContains(weapon, "taser", false) != -1 || StrContains(weapon, "zeus", false) != -1);
}

int GetRealPlayerCount()
{
    int count = 0;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i))
        {
            count++;
        }
    }

    return count;
}

bool IsRankActive()
{
    return (g_cvRankEnabled.BoolValue && GetRealPlayerCount() >= g_cvMinPlayers.IntValue);
}

bool CheckRankAvailability(int client)
{
    if (!g_cvRankEnabled.BoolValue)
    {
        CPrintToChat(client, "%t", "Rank Disabled");
        return false;
    }

    int currentPlayers = GetRealPlayerCount();
    int minPlayers = g_cvMinPlayers.IntValue;
    if (currentPlayers < minPlayers)
    {
        CPrintToChat(client, "%t", "Rank Not Enough Players", currentPlayers, minPlayers);
        return false;
    }

    return true;
}

// Parte base de la kill: depende solo de la diferencia de puntos. Es lo único
// que pierde la víctima; los bonus se suman aparte y solo para el atacante.
int CalculateBaseKillPoints(int attacker, int victim)
{
    int diffStep = g_cvDiffStep.IntValue;
    if (diffStep < 1)
    {
        diffStep = 1;
    }

    int diffBonus = (g_iPoints[victim] - g_iPoints[attacker]) / diffStep;
    return ClampInt(g_cvKillBase.IntValue + diffBonus, g_cvKillMin.IntValue, g_cvKillMax.IntValue);
}

int AddKillBonuses(int points, bool headshot, bool dominated, bool revenge, const char[] weapon)
{
    if (headshot)
    {
        points += g_cvHeadshotBonus.IntValue;
    }

    if (dominated)
    {
        points += g_cvDominationBonus.IntValue;
    }

    if (revenge)
    {
        points += g_cvRevengeBonus.IntValue;
    }

    if (IsTaserKill(weapon))
    {
        points += g_cvTaserBonus.IntValue;
    }

    if (IsKnifeKill(weapon))
    {
        points = RoundToCeil(float(points) * g_cvKnifeMultiplier.FloatValue);
    }

    return points;
}

// Puntos de sesión con su color: verde si ganó, rojo si perdió, gris si quedó igual.
void FormatSessionPoints(int value, char[] buffer, int maxlen)
{
    if (value > 0)
    {
        Format(buffer, maxlen, "{green}+%d", value);
    }
    else if (value < 0)
    {
        Format(buffer, maxlen, "{red}%d", value);
    }
    else
    {
        strcopy(buffer, maxlen, "{grey}0");
    }
}

bool IsValidRankClient(int client)
{
    return (client > 0 && client <= MaxClients && IsClientInGame(client) && !IsFakeClient(client) && g_bDataLoaded[client] && !g_bResetInProgress[client]);
}

int GetPointTier(int points)
{
    int last = sizeof(g_iRankTierMinPoints) - 1;
    for (int i = 0; i < last; i++)
    {
        if (points >= g_iRankTierMinPoints[i])
        {
            return i;
        }
    }

    return last;
}

// Nombre del rango con el tag de color de su tier delante ({gold}Gold).
// MultiColors reemplaza el tag al imprimir, también cuando viene como argumento.
void FormatColoredRank(int points, char[] buffer, int maxlen)
{
    int tier = GetPointTier(points);

    if (g_GameEngine == Engine_CSGO)
    {
        Format(buffer, maxlen, "%s%s", g_szRankTierColorCSGO[tier], g_szRankTierNames[tier]);
    }
    else
    {
        Format(buffer, maxlen, "%s%s", g_szRankTierColorCSS[tier], g_szRankTierNames[tier]);
    }
}

bool CheckCooldown(int client)
{
    if (client <= 0 || client > MaxClients)
    {
        return true;
    }

    float currentTime = GetEngineTime();
    float cooldown = g_cvCmdCooldown.FloatValue;
    float elapsed = currentTime - g_fLastCmdTime[client];

    if (elapsed < cooldown)
    {
        CPrintToChat(client, "%t", "Cooldown Message", cooldown - elapsed);
        return false;
    }

    g_fLastCmdTime[client] = currentTime;
    return true;
}

// El cooldown va primero: es el único freno anti-spam de las respuestas de error.
bool CanUseRankCommand(int client, bool requireActive)
{
    if (client <= 0 || !IsClientInGame(client))
    {
        ReplyToCommand(client, "[Umbrella Ranked] %t", "Command In Game Only");
        return false;
    }

    if (!CheckCooldown(client))
    {
        return false;
    }

    if (requireActive && !CheckRankAvailability(client))
    {
        return false;
    }

    if (g_hDatabase == null || !g_bDataLoaded[client] || g_bResetInProgress[client])
    {
        CPrintToChat(client, "%t", "Data Loading");
        return false;
    }

    return true;
}

void FormatPlayTime(int client, int totalSeconds, char[] buffer, int maxlen)
{
    int days = totalSeconds / 86400;
    int remaining = totalSeconds % 86400;
    int hours = remaining / 3600;
    int mins = (remaining % 3600) / 60;

    if (days > 0)
    {
        Format(buffer, maxlen, "%T", "Time Format Days", client, days, hours, mins);
    }
    else
    {
        Format(buffer, maxlen, "%T", "Time Format", client, hours, mins);
    }
}

void NormalizeWeaponName(char[] weapon, int maxlen)
{
    if (StrContains(weapon, "weapon_", false) == 0)
    {
        ReplaceString(weapon, maxlen, "weapon_", "");
    }

    if (StrContains(weapon, "knife", false) != -1 || StrContains(weapon, "bayonet", false) != -1)
    {
        strcopy(weapon, maxlen, "Knife");
        return;
    }

    if (g_GameEngine == Engine_CSGO)
    {
        if (StrEqual(weapon, "m4a1_silencer", false))
        {
            strcopy(weapon, maxlen, "M4A1-S");
            return;
        }
        else if (StrEqual(weapon, "usp_silencer", false))
        {
            strcopy(weapon, maxlen, "USP-S");
            return;
        }
        else if (StrEqual(weapon, "molotov", false) || StrEqual(weapon, "incgrenade", false))
        {
            strcopy(weapon, maxlen, "Molotov/Inc");
            return;
        }
    }

    if (StrEqual(weapon, "hegrenade", false))
    {
        strcopy(weapon, maxlen, "HE Grenade");
    }
    else if (StrEqual(weapon, "flashbang", false))
    {
        strcopy(weapon, maxlen, "Flashbang");
    }
    else if (StrEqual(weapon, "smokegrenade", false))
    {
        strcopy(weapon, maxlen, "Smoke Grenade");
    }
    else if (StrEqual(weapon, "decoy", false))
    {
        strcopy(weapon, maxlen, "Decoy");
    }
    else if (StrEqual(weapon, "inferno", false))
    {
        strcopy(weapon, maxlen, "Fire");
    }
    else if (StrEqual(weapon, "world", false))
    {
        strcopy(weapon, maxlen, "World");
    }
    else if (weapon[0] == '\0')
    {
        strcopy(weapon, maxlen, "Unknown");
    }
}

void UpdateSessionPlayTime(int client)
{
    if (client <= 0 || client > MaxClients)
    {
        return;
    }

    if (g_iSessionStart[client] <= 0)
    {
        g_iSessionStart[client] = GetTime();
        return;
    }

    int now = GetTime();
    int sessionSeconds = now - g_iSessionStart[client];

    // Segmentos >= 24h se descartan: son saltos de reloj (NTP/resume), no juego real.
    if (sessionSeconds > 0 && sessionSeconds < 86400)
    {
        g_iPlayTime[client] += sessionSeconds;
    }

    g_iSessionStart[client] = now;
}

bool GetClientSteam2Safe(int client, char[] auth, int maxlen)
{
    if (client <= 0 || client > MaxClients)
    {
        return false;
    }

    return GetClientAuthId(client, AuthId_Steam2, auth, maxlen);
}

bool IsChatTriggerMatch(const char[] text, const char[] trigger)
{
    if (g_cvBareTriggers.BoolValue && StrEqual(text, trigger, false))
    {
        return true;
    }

    char prefixed[64];

    Format(prefixed, sizeof(prefixed), "!%s", trigger);
    if (StrEqual(text, prefixed, false))
    {
        return true;
    }

    Format(prefixed, sizeof(prefixed), "/%s", trigger);
    if (StrEqual(text, prefixed, false))
    {
        return true;
    }

    return false;
}

void SanitizePlayerName(char[] name, int maxlen)
{
    TrimString(name);

    if (name[0] == '\0')
    {
        strcopy(name, maxlen, "Unknown");
        return;
    }

    ReplaceString(name, maxlen, "\n", " ");
    ReplaceString(name, maxlen, "\r", " ");
    ReplaceString(name, maxlen, "\t", " ");
    ReplaceString(name, maxlen, "{", "(");
    ReplaceString(name, maxlen, "}", ")");
}

void GetSafeClientName(int client, char[] name, int maxlen)
{
    if (!GetClientName(client, name, maxlen))
    {
        strcopy(name, maxlen, "Unknown");
    }

    SanitizePlayerName(name, maxlen);
}

bool EscapeSqlString(Database db, const char[] input, char[] output, int maxlen, const char[] context = "value")
{
    if (db == null)
    {
        return false;
    }

    if (db.Escape(input, output, maxlen))
    {
        return true;
    }

    output[0] = '\0';
    LogError("[Umbrella Ranked] SQL escape failed for %s. Input length: %d, buffer: %d.", context, strlen(input), maxlen);
    return false;
}

void GetTop1SoundPath(char[] sample, int sampleLen, char[] download, int downloadLen)
{
    strcopy(sample, sampleLen, RANK_TOP1_SOUND);
    TrimString(sample);

    if (sample[0] == '\0')
    {
        download[0] = '\0';
        return;
    }

    if (StrContains(sample, "sound/", false) == 0)
    {
        strcopy(download, downloadLen, sample);

        int dst = 0;
        for (int src = 6; sample[src] != '\0' && dst < sampleLen - 1; src++)
        {
            sample[dst++] = sample[src];
        }
        sample[dst] = '\0';
        return;
    }

    Format(download, downloadLen, "sound/%s", sample);
}


bool CanUseResetRank(int client, bool showMessages = true, bool checkCooldown = true)
{
    if (client <= 0 || !IsClientInGame(client))
    {
        return false;
    }

    if (checkCooldown && !CheckCooldown(client))
    {
        return false;
    }

    if (g_hDatabase == null || !g_bDataLoaded[client])
    {
        if (showMessages)
        {
            CPrintToChat(client, "%t", "Data Loading");
        }
        return false;
    }

    if (g_bResetInProgress[client])
    {
        if (showMessages)
        {
            CPrintToChat(client, "%t", "Reset Rank In Progress");
        }
        return false;
    }

    if (g_iWeaponFlushesInFlight[client] > 0)
    {
        if (showMessages)
        {
            CPrintToChat(client, "%t", "Data Loading");
        }
        return false;
    }

    int cooldownDays = g_cvResetCooldownDays.IntValue;
    int now = GetTime();

    if (cooldownDays > 0 && g_iLastReset[client] > 0)
    {
        int nextReset = g_iLastReset[client] + (cooldownDays * 86400);
        if (now < nextReset)
        {
            int remaining = nextReset - now;
            int days = remaining / 86400;
            int hours = (remaining % 86400) / 3600;

            if (showMessages)
            {
                CPrintToChat(client, "%t", "Reset Rank Cooldown", days, hours);
            }
            return false;
        }
    }

    return true;
}

void ShowResetRankConfirmMenu(int client)
{
    Menu menu = new Menu(MenuHandler_ResetRankConfirm);

    char title[256];
    Format(title, sizeof(title), "%T", "Reset Rank Confirm Title", client);
    menu.SetTitle(title);

    char yesText[64], noText[64];
    Format(yesText, sizeof(yesText), "%T", "Reset Rank Confirm Yes", client);
    Format(noText, sizeof(noText), "%T", "Reset Rank Confirm No", client);

    menu.AddItem("yes", yesText);
    menu.AddItem("no", noText);
    menu.ExitButton = true;
    menu.Display(client, 20);
}

void StartResetRankNow(int client)
{
    if (!CanUseResetRank(client, true, false))
    {
        return;
    }

    char auth[32], escAuth[64], deleteQuery[256], saveQuery[8192];
    if (!GetClientSteam2Safe(client, auth, sizeof(auth)))
    {
        CPrintToChat(client, "%t", "Data Loading");
        return;
    }

    if (!EscapeSqlString(g_hDatabase, auth, escAuth, sizeof(escAuth), "reset steamid"))
    {
        CPrintToChat(client, "%t", "Data Loading");
        return;
    }
    UpdateSessionPlayTime(client);

    char name[64], escName[128];
    GetSafeClientName(client, name, sizeof(name));
    if (!EscapeSqlString(g_hDatabase, name, escName, sizeof(escName), "reset name"))
    {
        CPrintToChat(client, "%t", "Data Loading");
        return;
    }

    int resetTime = GetTime();
    int startPoints = g_cvStartPoints.IntValue;
    int resetPoints = (g_iPoints[client] < startPoints) ? g_iPoints[client] : startPoints;
    int resetSeq = ++g_iSaveSequence[client];

    if (StrEqual(g_szDriver, "sqlite"))
    {
        Format(saveQuery, sizeof(saveQuery),
            "INSERT INTO player_stats (steamid, name, kills, deaths, points, playtime, last_seen, last_reset, save_seq, headshots, dominations, revenges, teamkills, suicides, bomb_plants, bomb_defuses, bomb_explosions, hostages_rescued) VALUES ('%s', '%s', 0, 0, %d, %d, %d, %d, %d, 0, 0, 0, 0, 0, 0, 0, 0, 0) ON CONFLICT(steamid) DO UPDATE SET name = excluded.name, kills = 0, deaths = 0, points = excluded.points, playtime = excluded.playtime, last_seen = excluded.last_seen, last_reset = excluded.last_reset, save_seq = excluded.save_seq, headshots = 0, dominations = 0, revenges = 0, teamkills = 0, suicides = 0, bomb_plants = 0, bomb_defuses = 0, bomb_explosions = 0, hostages_rescued = 0 WHERE excluded.last_seen > player_stats.last_seen OR (excluded.last_seen = player_stats.last_seen AND excluded.save_seq >= player_stats.save_seq)",
            escAuth, escName, resetPoints, g_iPlayTime[client], resetTime, resetTime, resetSeq
        );
    }
    else
    {
        Format(saveQuery, sizeof(saveQuery),
            "INSERT INTO player_stats (steamid, name, kills, deaths, points, playtime, last_seen, last_reset, save_seq, headshots, dominations, revenges, teamkills, suicides, bomb_plants, bomb_defuses, bomb_explosions, hostages_rescued) VALUES ('%s', '%s', 0, 0, %d, %d, %d, %d, %d, 0, 0, 0, 0, 0, 0, 0, 0, 0) ON DUPLICATE KEY UPDATE name=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(name), name), kills=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), 0, kills), deaths=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), 0, deaths), points=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(points), points), playtime=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(playtime), playtime), last_reset=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(last_reset), last_reset), headshots=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), 0, headshots), dominations=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), 0, dominations), revenges=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), 0, revenges), teamkills=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), 0, teamkills), suicides=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), 0, suicides), bomb_plants=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), 0, bomb_plants), bomb_defuses=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), 0, bomb_defuses), bomb_explosions=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), 0, bomb_explosions), hostages_rescued=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), 0, hostages_rescued), save_seq=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(save_seq), save_seq), last_seen=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(last_seen), last_seen)",
            escAuth, escName, resetPoints, g_iPlayTime[client], resetTime, resetTime, resetSeq
        );
    }

    DataPack pack = new DataPack();
    pack.WriteCell(GetClientUserId(client));
    pack.WriteCell(resetTime);
    pack.WriteCell(resetPoints);
    pack.WriteCell(resetSeq);

    g_bResetInProgress[client] = true;

    Format(deleteQuery, sizeof(deleteQuery), "DELETE FROM weapon_stats WHERE steamid = '%s'", escAuth);

    Transaction txn = new Transaction();
    txn.AddQuery(deleteQuery);
    txn.AddQuery(saveQuery);
    g_hDatabase.Execute(txn, SQL_OnResetTransactionSuccess, SQL_OnResetTransactionFailure, pack);
}

void PrecacheTop1Sound()
{
    char sample[PLATFORM_MAX_PATH], download[PLATFORM_MAX_PATH];
    GetTop1SoundPath(sample, sizeof(sample), download, sizeof(download));

    if (sample[0] == '\0')
    {
        return;
    }

    if (FileExists(download, true))
    {
        AddFileToDownloadsTable(download);
    }

    PrecacheSound(sample, true);
}

// =============================================================================
// BASE DE DATOS Y PERSISTENCIA
// =============================================================================
void ConnectDatabase()
{
    g_cvDatabase.GetString(g_szDbConfName, sizeof(g_szDbConfName));
    TrimString(g_szDbConfName);
    if (g_szDbConfName[0] == '\0')
    {
        strcopy(g_szDbConfName, sizeof(g_szDbConfName), RANK_DB_CONNECTION);
    }

    if (SQL_CheckConfig(g_szDbConfName))
    {
        Database.Connect(SQL_OnConnect, g_szDbConfName);
        return;
    }

    // Una entrada elegida a mano que no existe es un error de configuración:
    // no se cambia a SQLite en silencio para no partir los datos en dos bases.
    if (!StrEqual(g_szDbConfName, RANK_DB_CONNECTION))
    {
        LogError("[Umbrella Ranked] databases.cfg has no \"%s\" entry (set by sm_rank_database). Retrying in %.0f seconds.", g_szDbConfName, RANK_DB_CONNECT_RETRY_DELAY);
        CreateTimer(RANK_DB_CONNECT_RETRY_DELAY, Timer_RetryConnect);
        return;
    }

    // Sin configurar nada: base SQLite local, el plugin funciona de entrada.
    char error[256];
    Database db = SQLite_UseDatabase(RANK_SQLITE_FALLBACK, error, sizeof(error));
    if (db == null)
    {
        LogError("[Umbrella Ranked] Could not open the local SQLite database '%s': %s. Retrying in %.0f seconds.", RANK_SQLITE_FALLBACK, error, RANK_DB_CONNECT_RETRY_DELAY);
        CreateTimer(RANK_DB_CONNECT_RETRY_DELAY, Timer_RetryConnect);
        return;
    }

    LogMessage("[Umbrella Ranked] databases.cfg has no \"%s\" entry: using the local SQLite database data/sqlite/%s.sq3.", RANK_DB_CONNECTION, RANK_SQLITE_FALLBACK);
    SQL_OnConnect(db, "", 0);
}

public void SQL_OnConnect(Database db, const char[] error, any data)
{
    if (db == null)
    {
        LogError("[Umbrella Ranked] Could not connect to '%s': %s. Retrying in %.0f seconds.", g_szDbConfName, error, RANK_DB_CONNECT_RETRY_DELAY);
        CreateTimer(RANK_DB_CONNECT_RETRY_DELAY, Timer_RetryConnect);
        return;
    }

    if (g_hDatabase != null)
    {
        delete db;
        return;
    }

    SetupDatabase(db);
}

public Action Timer_RetryConnect(Handle timer)
{
    if (g_hDatabase == null)
    {
        ConnectDatabase();
    }

    return Plugin_Stop;
}

void SetupDatabase(Database db)
{
    g_hDatabase = db;
    g_hDatabase.Driver.GetIdentifier(g_szDriver, sizeof(g_szDriver));

    RunDatabaseMigrationStep(0);
}

bool IsExpectedSchemaError(const char[] error)
{
    if (error[0] == '\0')
    {
        return false;
    }

    if (StrContains(error, "duplicate", false) != -1 || StrContains(error, "exists", false) != -1 || StrContains(error, "already exists", false) != -1)
    {
        return true;
    }

    return false;
}

void RunDatabaseMigrationStep(int step)
{
    char query[1024];

    switch (step)
    {
        case 0:
        {
            strcopy(query, sizeof(query), "CREATE TABLE IF NOT EXISTS player_stats (steamid VARCHAR(32) PRIMARY KEY, name VARCHAR(64), kills INT DEFAULT 0, deaths INT DEFAULT 0, points INT DEFAULT 1000, playtime INT DEFAULT 0, last_seen INT DEFAULT 0, last_reset INT DEFAULT 0, save_seq INT DEFAULT 0, headshots INT DEFAULT 0, dominations INT DEFAULT 0, revenges INT DEFAULT 0, teamkills INT DEFAULT 0, suicides INT DEFAULT 0, bomb_plants INT DEFAULT 0, bomb_defuses INT DEFAULT 0, bomb_explosions INT DEFAULT 0, hostages_rescued INT DEFAULT 0)");
        }
        case 1:
        {
            strcopy(query, sizeof(query), "ALTER TABLE player_stats ADD COLUMN points INT DEFAULT 1000");
        }
        case 2:
        {
            strcopy(query, sizeof(query), "ALTER TABLE player_stats ADD COLUMN last_seen INT DEFAULT 0");
        }
        case 3:
        {
            strcopy(query, sizeof(query), "ALTER TABLE player_stats ADD COLUMN last_reset INT DEFAULT 0");
        }
        case 4:
        {
            strcopy(query, sizeof(query), "ALTER TABLE player_stats ADD COLUMN headshots INT DEFAULT 0");
        }
        case 5:
        {
            strcopy(query, sizeof(query), "ALTER TABLE player_stats ADD COLUMN dominations INT DEFAULT 0");
        }
        case 6:
        {
            strcopy(query, sizeof(query), "ALTER TABLE player_stats ADD COLUMN revenges INT DEFAULT 0");
        }
        case 7:
        {
            strcopy(query, sizeof(query), "ALTER TABLE player_stats ADD COLUMN teamkills INT DEFAULT 0");
        }
        case 8:
        {
            strcopy(query, sizeof(query), "ALTER TABLE player_stats ADD COLUMN suicides INT DEFAULT 0");
        }
        case 9:
        {
            strcopy(query, sizeof(query), "ALTER TABLE player_stats ADD COLUMN bomb_plants INT DEFAULT 0");
        }
        case 10:
        {
            strcopy(query, sizeof(query), "ALTER TABLE player_stats ADD COLUMN bomb_defuses INT DEFAULT 0");
        }
        case 11:
        {
            strcopy(query, sizeof(query), "ALTER TABLE player_stats ADD COLUMN bomb_explosions INT DEFAULT 0");
        }
        case 12:
        {
            strcopy(query, sizeof(query), "ALTER TABLE player_stats ADD COLUMN hostages_rescued INT DEFAULT 0");
        }
        case 13:
        {
            strcopy(query, sizeof(query), "CREATE TABLE IF NOT EXISTS weapon_stats (steamid VARCHAR(32), weapon VARCHAR(32), kills INT DEFAULT 0, PRIMARY KEY (steamid, weapon))");
        }
        case 14:
        {
            strcopy(query, sizeof(query), "ALTER TABLE player_stats ADD COLUMN save_seq INT DEFAULT 0");
        }
        case 15:
        {
            Format(query, sizeof(query), "CREATE INDEX %sidx_player_rank ON player_stats (points, kills, deaths, playtime, name)", StrEqual(g_szDriver, "sqlite") ? "IF NOT EXISTS " : "");
        }
        case 16:
        {
            Format(query, sizeof(query), "CREATE INDEX %sidx_player_playtime ON player_stats (playtime, name)", StrEqual(g_szDriver, "sqlite") ? "IF NOT EXISTS " : "");
        }
        case 17:
        {
            Format(query, sizeof(query), "CREATE INDEX %sidx_weapon_rank ON weapon_stats (weapon, kills)", StrEqual(g_szDriver, "sqlite") ? "IF NOT EXISTS " : "");
        }
        default:
        {
            FinishDatabaseSetup();
            return;
        }
    }

    g_hDatabase.Query(SQL_OnMigrationStep, query, step);
}

public void SQL_OnMigrationStep(Database db, DBResultSet results, const char[] error, any data)
{
    if (error[0] != '\0' && !IsExpectedSchemaError(error))
    {
        SetFailState("[Umbrella Ranked] Database migration failed on step %d: %s", data, error);
        return;
    }

    RunDatabaseMigrationStep(data + 1);
}

void FinishDatabaseSetup()
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i) && !g_bDataLoaded[i])
        {
            // Solo inicializar si el slot nunca pasó por OnClientPostAdminCheck
            // (carga tardía del plugin); si ya pasó, conserva su hora de conexión.
            if (g_iConnectTime[i] == 0)
            {
                ResetClientData(i);
            }
            LoadClientData(i);
        }
    }
}

public void SQL_IgnoreError(Database db, DBResultSet results, const char[] error, any data)
{
    if (error[0] == '\0')
    {
        return;
    }

    LogError("[Umbrella DB Error] %s", error);
}

DataPack CreateClientSavePack(const char[] auth, const char[] query, int retryCount)
{
    DataPack pack = new DataPack();
    pack.WriteString(auth);
    pack.WriteCell(retryCount);
    pack.WriteString(query);
    return pack;
}

void ScheduleClientSaveRetry(const char[] auth, const char[] query, int retryCount)
{
    DataPack retry = CreateClientSavePack(auth, query, retryCount);
    CreateTimer(RANK_DB_RETRY_DELAY, Timer_RetryClientSave, retry);
}

public Action Timer_RetryClientSave(Handle timer, any data)
{
    DataPack pack = view_as<DataPack>(data);
    if (pack == null)
    {
        return Plugin_Stop;
    }

    pack.Reset();

    char auth[32];
    pack.ReadString(auth, sizeof(auth));
    int retryCount = pack.ReadCell();
    char query[8192];
    pack.ReadString(query, sizeof(query));

    if (g_hDatabase == null)
    {
        delete pack;
        if (retryCount < RANK_DB_MAX_RETRIES)
        {
            ScheduleClientSaveRetry(auth, query, retryCount + 1);
        }
        else
        {
            LogError("[Umbrella Ranked] Save retry exhausted for %s because database is disconnected.", auth);
        }

        return Plugin_Stop;
    }

    g_hDatabase.Query(SQL_OnClientDataSaved, query, pack);
    return Plugin_Stop;
}

public void SQL_OnClientDataSaved(Database db, DBResultSet results, const char[] error, any data)
{
    DataPack pack = view_as<DataPack>(data);
    if (pack == null)
    {
        LogError("[Umbrella Ranked] Save callback without context data.");
        return;
    }

    pack.Reset();

    char auth[32];
    pack.ReadString(auth, sizeof(auth));
    int retryCount = pack.ReadCell();
    char query[8192];
    pack.ReadString(query, sizeof(query));
    delete pack;

    if (error[0] != '\0')
    {
        LogError("[Umbrella Ranked] Error saving player data for %s: %s", auth, error);

        // Reintentar es seguro: el upsert lleva guard de last_seen/save_seq (idempotente).
        if (retryCount < RANK_DB_MAX_RETRIES)
        {
            ScheduleClientSaveRetry(auth, query, retryCount + 1);
        }
        else
        {
            LogError("[Umbrella Ranked] Save retry exhausted for %s.", auth);
        }
    }
}

void LoadClientData(int client)
{
    if (g_hDatabase == null || client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
    {
        return;
    }

    char auth[32], escAuth[64];
    if (!GetClientSteam2Safe(client, auth, sizeof(auth)))
    {
        return;
    }

    if (!EscapeSqlString(g_hDatabase, auth, escAuth, sizeof(escAuth), "load steamid"))
    {
        return;
    }

    char query[768];
    Format(query, sizeof(query), "SELECT kills, deaths, points, playtime, last_reset, headshots, dominations, revenges, teamkills, suicides, bomb_plants, bomb_defuses, bomb_explosions, hostages_rescued FROM player_stats WHERE steamid = '%s'", escAuth);
    g_hDatabase.Query(SQL_OnDataLoaded, query, GetClientUserId(client));
}

void SaveClientData(int client, bool allowDisconnected = false)
{
    if (g_hDatabase == null || client <= 0 || client > MaxClients || IsFakeClient(client) || !g_bDataLoaded[client] || g_bResetInProgress[client])
    {
        return;
    }

    if (!allowDisconnected && !IsClientInGame(client))
    {
        return;
    }

    char auth[32], escAuth[64];
    if (!GetClientSteam2Safe(client, auth, sizeof(auth)))
    {
        return;
    }

    if (!EscapeSqlString(g_hDatabase, auth, escAuth, sizeof(escAuth), "save steamid"))
    {
        return;
    }

    char name[64], escName[128], query[8192];
    int lastSeen = GetTime();
    int lastReset = g_iLastReset[client];
    int saveSeq = ++g_iSaveSequence[client];

    GetSafeClientName(client, name, sizeof(name));
    if (!EscapeSqlString(g_hDatabase, name, escName, sizeof(escName), "save name"))
    {
        return;
    }

    UpdateSessionPlayTime(client);

    if (StrEqual(g_szDriver, "sqlite"))
    {
        Format(query, sizeof(query),
            "INSERT INTO player_stats (steamid, name, kills, deaths, points, playtime, last_seen, last_reset, save_seq, headshots, dominations, revenges, teamkills, suicides, bomb_plants, bomb_defuses, bomb_explosions, hostages_rescued) VALUES ('%s', '%s', %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d) ON CONFLICT(steamid) DO UPDATE SET name = excluded.name, kills = excluded.kills, deaths = excluded.deaths, points = excluded.points, playtime = excluded.playtime, last_seen = excluded.last_seen, last_reset = excluded.last_reset, save_seq = excluded.save_seq, headshots = excluded.headshots, dominations = excluded.dominations, revenges = excluded.revenges, teamkills = excluded.teamkills, suicides = excluded.suicides, bomb_plants = excluded.bomb_plants, bomb_defuses = excluded.bomb_defuses, bomb_explosions = excluded.bomb_explosions, hostages_rescued = excluded.hostages_rescued WHERE excluded.last_seen > player_stats.last_seen OR (excluded.last_seen = player_stats.last_seen AND excluded.save_seq >= player_stats.save_seq)",
            escAuth, escName, g_iKills[client], g_iDeaths[client], g_iPoints[client], g_iPlayTime[client], lastSeen, lastReset, saveSeq, g_iHeadshots[client], g_iDominations[client], g_iRevenges[client], g_iTeamKills[client], g_iSuicides[client], g_iBombPlants[client], g_iBombDefuses[client], g_iBombExplosions[client], g_iHostagesRescued[client]
        );
    }
    else
    {
        Format(query, sizeof(query),
            "INSERT INTO player_stats (steamid, name, kills, deaths, points, playtime, last_seen, last_reset, save_seq, headshots, dominations, revenges, teamkills, suicides, bomb_plants, bomb_defuses, bomb_explosions, hostages_rescued) VALUES ('%s', '%s', %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d) ON DUPLICATE KEY UPDATE name=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(name), name), kills=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(kills), kills), deaths=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(deaths), deaths), points=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(points), points), playtime=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(playtime), playtime), last_reset=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(last_reset), last_reset), headshots=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(headshots), headshots), dominations=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(dominations), dominations), revenges=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(revenges), revenges), teamkills=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(teamkills), teamkills), suicides=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(suicides), suicides), bomb_plants=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(bomb_plants), bomb_plants), bomb_defuses=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(bomb_defuses), bomb_defuses), bomb_explosions=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(bomb_explosions), bomb_explosions), hostages_rescued=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(hostages_rescued), hostages_rescued), save_seq=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(save_seq), save_seq), last_seen=IF(VALUES(last_seen)>last_seen OR (VALUES(last_seen)=last_seen AND VALUES(save_seq)>=save_seq), VALUES(last_seen), last_seen)",
            escAuth, escName, g_iKills[client], g_iDeaths[client], g_iPoints[client], g_iPlayTime[client], lastSeen, lastReset, saveSeq, g_iHeadshots[client], g_iDominations[client], g_iRevenges[client], g_iTeamKills[client], g_iSuicides[client], g_iBombPlants[client], g_iBombDefuses[client], g_iBombExplosions[client], g_iHostagesRescued[client]
        );
    }

    DataPack pack = CreateClientSavePack(auth, query, 0);
    g_hDatabase.Query(SQL_OnClientDataSaved, query, pack);
}

void SaveAllClientsData()
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientConnected(i) && !IsFakeClient(i))
        {
            FlushWeaponStats(i);
            SaveClientData(i, true);
        }
    }
}

bool AppendQueryPart(char[] query, int maxlen, const char[] part)
{
    if (strlen(query) + strlen(part) >= maxlen)
    {
        return false;
    }

    StrCat(query, maxlen, part);
    return true;
}

void AddWeaponKillDelta(int client, const char[] rawWeapon)
{
    if (client <= 0 || client > MaxClients || IsFakeClient(client))
    {
        return;
    }

    char weapon[32];
    strcopy(weapon, sizeof(weapon), rawWeapon);
    NormalizeWeaponName(weapon, sizeof(weapon));

    for (int i = 0; i < g_iWeaponDeltaCount[client]; i++)
    {
        if (StrEqual(g_szWeaponDeltaName[client][i], weapon, false))
        {
            g_iWeaponDeltaKills[client][i]++;
            return;
        }
    }

    if (g_iWeaponDeltaCount[client] >= RANK_MAX_WEAPON_DELTAS)
    {
        FlushWeaponStats(client);

        if (g_iWeaponDeltaCount[client] >= RANK_MAX_WEAPON_DELTAS)
        {
            LogError("[Umbrella Ranked] Weapon delta buffer full for client %d. Dropping weapon stat for '%s'.", client, weapon);
            return;
        }
    }

    int index = g_iWeaponDeltaCount[client]++;
    strcopy(g_szWeaponDeltaName[client][index], sizeof(g_szWeaponDeltaName[][]), weapon);
    g_iWeaponDeltaKills[client][index] = 1;
}

void FlushWeaponStats(int client)
{
    if (g_hDatabase == null || client <= 0 || client > MaxClients || IsFakeClient(client) || g_iWeaponDeltaCount[client] <= 0 || g_bResetInProgress[client])
    {
        return;
    }

    char auth[32], escAuth[64];
    if (!GetClientSteam2Safe(client, auth, sizeof(auth)))
    {
        return;
    }
    if (!EscapeSqlString(g_hDatabase, auth, escAuth, sizeof(escAuth), "weapon steamid"))
    {
        return;
    }

    int weaponCount = 0;
    char query[8192], part[160], escWeapon[64];

    strcopy(query, sizeof(query), "INSERT INTO weapon_stats (steamid, weapon, kills) VALUES ");

    for (int i = 0; i < g_iWeaponDeltaCount[client]; i++)
    {
        if (g_iWeaponDeltaKills[client][i] <= 0)
        {
            continue;
        }

        if (!EscapeSqlString(g_hDatabase, g_szWeaponDeltaName[client][i], escWeapon, sizeof(escWeapon), "weapon name"))
        {
            return;
        }
        Format(part, sizeof(part), "%s('%s', '%s', %d)", (weaponCount == 0) ? "" : ", ", escAuth, escWeapon, g_iWeaponDeltaKills[client][i]);
        if (!AppendQueryPart(query, sizeof(query), part))
        {
            LogError("[Umbrella Ranked] Weapon flush query too large for %s.", auth);
            return;
        }

        weaponCount++;
    }

    if (weaponCount <= 0)
    {
        return;
    }

    if (StrEqual(g_szDriver, "sqlite"))
    {
        if (!AppendQueryPart(query, sizeof(query), " ON CONFLICT(steamid, weapon) DO UPDATE SET kills = kills + excluded.kills"))
        {
            LogError("[Umbrella Ranked] Weapon flush query too large for %s.", auth);
            return;
        }
    }
    else
    {
        if (!AppendQueryPart(query, sizeof(query), " ON DUPLICATE KEY UPDATE kills = kills + VALUES(kills)"))
        {
            LogError("[Umbrella Ranked] Weapon flush query too large for %s.", auth);
            return;
        }
    }

    // Los deltas pasan a ser propiedad de la query en vuelo: no se reintentan
    // ante error de query (el upsert aditivo no es idempotente y reenviar
    // podría duplicar kills si la query sí se aplicó).
    g_iWeaponFlushesInFlight[client]++;
    ClearWeaponDeltas(client);

    DataPack pack = new DataPack();
    pack.WriteCell(GetClientUserId(client));
    pack.WriteString(auth);
    g_hDatabase.Query(SQL_OnWeaponStatsFlushed, query, pack);
}

public void SQL_OnWeaponStatsFlushed(Database db, DBResultSet results, const char[] error, any data)
{
    DataPack pack = view_as<DataPack>(data);
    if (pack == null)
    {
        LogError("[Umbrella Ranked] Weapon flush callback without context data.");
        return;
    }

    pack.Reset();

    int userid = pack.ReadCell();
    char auth[32];
    pack.ReadString(auth, sizeof(auth));
    delete pack;

    if (error[0] != '\0')
    {
        LogError("[Umbrella Ranked] Error saving weapon stats for %s (batch dropped, not retried): %s", auth, error);
    }

    // El userid identifica la conexión de forma única: si sigue resolviendo,
    // el contador pertenece a esta misma sesión. No condicionar al auth, que
    // puede fallar transitoriamente y dejaría el contador clavado.
    int client = GetClientOfUserId(userid);
    if (client != 0 && g_iWeaponFlushesInFlight[client] > 0)
    {
        g_iWeaponFlushesInFlight[client]--;
    }
}

// =============================================================================
// AUTOSAVE
// =============================================================================
void StartAutoSaveTimer()
{
    if (g_hAutoSaveTimer != null)
    {
        delete g_hAutoSaveTimer;
        g_hAutoSaveTimer = null;
    }

    float interval = g_cvAutosaveInterval.FloatValue;
    if (interval <= 0.0)
    {
        return;
    }

    g_hAutoSaveTimer = CreateTimer(interval, Timer_AutoSave, _, TIMER_REPEAT);
}

public Action Timer_AutoSave(Handle timer, any data)
{
    if (g_hDatabase == null)
    {
        return Plugin_Continue;
    }

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i) && g_bDataLoaded[i])
        {
            SaveClientData(i);
            FlushWeaponStats(i);
        }
    }

    return Plugin_Continue;
}

// =============================================================================
// CONEXIONES Y CARGA DE DATOS
// =============================================================================
public void OnClientPostAdminCheck(int client)
{
    if (client <= 0 || client > MaxClients || IsFakeClient(client))
    {
        return;
    }

    ResetClientData(client);

    if (g_hDatabase != null)
    {
        LoadClientData(client);
    }
}

public void SQL_OnDataLoaded(Database db, DBResultSet results, const char[] error, any data)
{
    int client = GetClientOfUserId(data);
    if (client == 0 || !IsClientInGame(client))
    {
        return;
    }

    if (error[0] != '\0')
    {
        LogError("[Umbrella Ranked] Error loading data for %N: %s", client, error);
        g_bDataLoaded[client] = false;

        if (g_iLoadRetryCount[client] < RANK_DB_MAX_RETRIES)
        {
            g_iLoadRetryCount[client]++;
            CreateTimer(RANK_DB_RETRY_DELAY, Timer_RetryLoadClientData, data);
        }
        else
        {
            LogError("[Umbrella Ranked] Load retry exhausted for %N.", client);
        }

        return;
    }

    if (results != null && results.FetchRow())
    {
        g_iKills[client] = results.FetchInt(0);
        g_iDeaths[client] = results.FetchInt(1);
        g_iPoints[client] = results.FetchInt(2);
        g_iPlayTime[client] = results.FetchInt(3);
        g_iLastReset[client] = results.FetchInt(4);
        g_iHeadshots[client] = results.FetchInt(5);
        g_iDominations[client] = results.FetchInt(6);
        g_iRevenges[client] = results.FetchInt(7);
        g_iTeamKills[client] = results.FetchInt(8);
        g_iSuicides[client] = results.FetchInt(9);
        g_iBombPlants[client] = results.FetchInt(10);
        g_iBombDefuses[client] = results.FetchInt(11);
        g_iBombExplosions[client] = results.FetchInt(12);
        g_iHostagesRescued[client] = results.FetchInt(13);
    }

    bool firstLoad = !g_bDataLoaded[client];
    g_bDataLoaded[client] = true;
    g_iLoadRetryCount[client] = 0;
    g_iSessionStart[client] = GetTime();

    if (firstLoad && IsRankActive() && g_iKills[client] >= g_cvMinKills.IntValue)
    {
        CreateTimer(3.0, Timer_CheckWelcome, GetClientUserId(client));
    }
}

public Action Timer_RetryLoadClientData(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client != 0 && !g_bDataLoaded[client])
    {
        LoadClientData(client);
    }

    return Plugin_Stop;
}

public void OnClientDisconnect(int client)
{
    if (client <= 0 || client > MaxClients || IsFakeClient(client))
    {
        return;
    }

    FlushWeaponStats(client);
    SaveClientData(client, true);

    g_bDataLoaded[client] = false;
    g_bResetInProgress[client] = false;
}

// =============================================================================
// EVENTO DE MUERTE
// =============================================================================
public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    if (!IsRankActive())
    {
        return;
    }

    int atk = GetClientOfUserId(event.GetInt("attacker"));
    int vic = GetClientOfUserId(event.GetInt("userid"));
    bool headshot = event.GetBool("headshot");
    bool dominated = (event.GetInt("dominated") != 0);
    bool revenge = (event.GetInt("revenge") != 0);
    int assister = (g_GameEngine == Engine_CSGO) ? GetClientOfUserId(event.GetInt("assister")) : 0;

    char weapon[64];
    event.GetString("weapon", weapon, sizeof(weapon));

    bool validAttacker = (atk > 0 && atk <= MaxClients && !IsFakeClient(atk) && g_bDataLoaded[atk] && !g_bResetInProgress[atk]);
    bool validVictim = (vic > 0 && vic <= MaxClients && !IsFakeClient(vic) && g_bDataLoaded[vic] && !g_bResetInProgress[vic]);

    if (!validVictim)
    {
        return;
    }

    if (validAttacker && atk != vic)
    {
        bool teamKill = (GetClientTeam(atk) >= 2 && GetClientTeam(atk) == GetClientTeam(vic));

        if (teamKill)
        {
            int penalty = g_cvTeamkillPenalty.IntValue;

            g_iTeamKills[atk]++;
            int appliedPenalty = ApplyPointDelta(atk, -penalty);

            g_iDeaths[vic]++;
            g_iSessionDeaths[vic]++;

            if (appliedPenalty < 0)
            {
                char victimName[64];
                GetSafeClientName(vic, victimName, sizeof(victimName));
                CPrintToChat(atk, "%t", "Points Teamkill Penalty", -appliedPenalty, victimName, g_iPoints[atk]);
            }

            return;
        }

        int basePoints = CalculateBaseKillPoints(atk, vic);
        int points = AddKillBonuses(basePoints, headshot, dominated, revenge, weapon);
        int victimLoss = RoundToCeil(float(basePoints) * g_cvDeathMultiplier.FloatValue);

        // Una cuenta en 0 ya no puede perder nada: si matarla diera puntos, se podría
        // farmear sin límite. La kill y sus stats se cuentan igual.
        bool victimAtFloor = (g_iPoints[vic] <= RANK_MIN_POINTS);
        if (victimAtFloor)
        {
            points = 0;
        }

        g_iKills[atk]++;
        g_iSessionKills[atk]++;
        if (headshot)
        {
            g_iHeadshots[atk]++;
            g_iSessionHeadshots[atk]++;
        }
        if (dominated)
        {
            g_iDominations[atk]++;
        }
        if (revenge)
        {
            g_iRevenges[atk]++;
        }
        int appliedGain = ApplyPointDelta(atk, points);

        g_iDeaths[vic]++;
        g_iSessionDeaths[vic]++;
        int appliedLoss = ApplyPointDelta(vic, -victimLoss);

        AddWeaponKillDelta(atk, weapon);

        if (appliedGain > 0)
        {
            char victimName[64];
            GetSafeClientName(vic, victimName, sizeof(victimName));
            CPrintToChat(atk, "%t", "Points Kill Change", appliedGain, victimName, g_iPoints[atk]);
        }
        if (appliedLoss < 0)
        {
            char attackerName[64];
            GetSafeClientName(atk, attackerName, sizeof(attackerName));
            CPrintToChat(vic, "%t", "Points Death Change", -appliedLoss, attackerName, g_iPoints[vic]);
        }

        bool validAssister = (assister > 0 && assister <= MaxClients && assister != atk && assister != vic && !IsFakeClient(assister) && g_bDataLoaded[assister] && !g_bResetInProgress[assister]);
        if (validAssister && !victimAtFloor && GetClientTeam(assister) != GetClientTeam(vic))
        {
            int appliedAssist = ApplyPointDelta(assister, g_cvAssistPoints.IntValue);
            if (appliedAssist > 0)
            {
                char victimAssistName[64];
                GetSafeClientName(vic, victimAssistName, sizeof(victimAssistName));
                CPrintToChat(assister, "%t", "Points Assist", appliedAssist, victimAssistName, g_iPoints[assister]);
            }
        }

        return;
    }

    // Lo mató otro jugador que no rankea (bot o datos sin cargar): cuenta la
    // muerte pero no hay puntos en juego, igual que matar a un bot no da puntos.
    if (atk > 0 && atk != vic)
    {
        g_iDeaths[vic]++;
        g_iSessionDeaths[vic]++;
        return;
    }

    int suicidePenalty = g_cvSuicidePenalty.IntValue;
    g_iDeaths[vic]++;
    g_iSessionDeaths[vic]++;
    g_iSuicides[vic]++;
    int appliedSuicidePenalty = ApplyPointDelta(vic, -suicidePenalty);

    if (appliedSuicidePenalty < 0)
    {
        CPrintToChat(vic, "%t", "Points Suicide Penalty", -appliedSuicidePenalty, g_iPoints[vic]);
    }
}

int AwardObjectivePoints(int client, int points)
{
    if (!IsRankActive() || !IsValidRankClient(client))
    {
        return 0;
    }

    int appliedGain = ApplyPointDelta(client, points);
    if (appliedGain <= 0)
    {
        return 0;
    }

    g_iSessionObjectives[client]++;
    return appliedGain;
}

public void Event_BombPlanted(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (IsRankActive() && IsValidRankClient(client))
    {
        g_iBombPlants[client]++;
        int appliedGain = AwardObjectivePoints(client, g_cvBombPlant.IntValue);
        if (appliedGain > 0)
        {
            CPrintToChat(client, "%t", "Objective Bomb Planted", appliedGain, g_iPoints[client]);
        }
    }
}

public void Event_BombDefused(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (IsRankActive() && IsValidRankClient(client))
    {
        g_iBombDefuses[client]++;
        int appliedGain = AwardObjectivePoints(client, g_cvBombDefuse.IntValue);
        if (appliedGain > 0)
        {
            CPrintToChat(client, "%t", "Objective Bomb Defused", appliedGain, g_iPoints[client]);
        }
    }
}

public void Event_BombExploded(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (IsRankActive() && IsValidRankClient(client))
    {
        g_iBombExplosions[client]++;
        int appliedGain = AwardObjectivePoints(client, g_cvBombExplode.IntValue);
        if (appliedGain > 0)
        {
            CPrintToChat(client, "%t", "Objective Bomb Exploded", appliedGain, g_iPoints[client]);
        }
    }
}

public void Event_HostageRescued(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (IsRankActive() && IsValidRankClient(client))
    {
        g_iHostagesRescued[client]++;
        int appliedGain = AwardObjectivePoints(client, g_cvHostageRescue.IntValue);
        if (appliedGain > 0)
        {
            CPrintToChat(client, "%t", "Objective Hostage Rescued", appliedGain, g_iPoints[client]);
        }
    }
}

public void Event_RoundMVP(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (IsRankActive() && IsValidRankClient(client))
    {
        int appliedGain = ApplyPointDelta(client, g_cvMvpPoints.IntValue);
        if (appliedGain > 0)
        {
            CPrintToChat(client, "%t", "Points MVP", appliedGain, g_iPoints[client]);
        }
    }
}

public void Event_RoundEnd(Event event, const char[] name, bool dontBroadcast)
{
    if (!IsRankActive())
    {
        return;
    }

    int winner = event.GetInt("winner");
    if (winner != 2 && winner != 3)
    {
        return;
    }

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsValidRankClient(i))
        {
            continue;
        }

        int team = GetClientTeam(i);
        if (team == winner)
        {
            ApplyPointDelta(i, g_cvTeamWin.IntValue);
        }
        else if (team >= 2)
        {
            ApplyPointDelta(i, -g_cvTeamLoss.IntValue);
        }
    }
}

public Action Command_ResetRank(int client, int args)
{
    if (client <= 0 || !IsClientInGame(client))
    {
        ReplyToCommand(client, "[Umbrella Ranked] %t", "Command In Game Only");
        return Plugin_Handled;
    }

    if (!CanUseResetRank(client, true))
    {
        return Plugin_Handled;
    }

    ShowResetRankConfirmMenu(client);
    return Plugin_Handled;
}

public int MenuHandler_ResetRankConfirm(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        char info[16];
        menu.GetItem(param2, info, sizeof(info));

        if (StrEqual(info, "yes"))
        {
            StartResetRankNow(param1);
        }
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }

    return 0;
}

public void SQL_OnResetTransactionFailure(Database db, any data, int numQueries, const char[] error, int failIndex, any[] queryData)
{
    DataPack pack = view_as<DataPack>(data);
    if (pack == null)
    {
        LogError("[Umbrella Ranked] Reset failure callback without context data.");
        return;
    }

    pack.Reset();

    int userid = pack.ReadCell();
    delete pack;

    int client = GetClientOfUserId(userid);
    if (client != 0 && IsClientInGame(client))
    {
        g_bResetInProgress[client] = false;
        CPrintToChat(client, "%t", "Reset Rank Error");
    }

    LogError("[Umbrella Ranked] Reset transaction failed for userid %d on query %d/%d: %s", userid, failIndex, numQueries, error);
}

public void SQL_OnResetTransactionSuccess(Database db, any data, int numQueries, DBResultSet[] results, any[] queryData)
{
    DataPack pack = view_as<DataPack>(data);
    if (pack == null)
    {
        LogError("[Umbrella Ranked] Reset success callback without context data.");
        return;
    }

    pack.Reset();

    int userid = pack.ReadCell();
    int resetTime = pack.ReadCell();
    int resetPoints = pack.ReadCell();
    int resetSeq = pack.ReadCell();
    delete pack;

    int client = GetClientOfUserId(userid);
    if (client == 0 || !IsClientInGame(client))
    {
        return;
    }

    g_bResetInProgress[client] = false;

    g_iKills[client] = 0;
    g_iDeaths[client] = 0;
    g_iPoints[client] = resetPoints;
    g_iLastReset[client] = resetTime;
    g_iSaveSequence[client] = resetSeq;
    g_iHeadshots[client] = 0;
    g_iDominations[client] = 0;
    g_iRevenges[client] = 0;
    g_iTeamKills[client] = 0;
    g_iSuicides[client] = 0;
    g_iBombPlants[client] = 0;
    g_iBombDefuses[client] = 0;
    g_iBombExplosions[client] = 0;
    g_iHostagesRescued[client] = 0;
    g_iSessionPoints[client] = 0;
    g_iSessionKills[client] = 0;
    g_iSessionDeaths[client] = 0;
    g_iSessionHeadshots[client] = 0;
    g_iSessionObjectives[client] = 0;
    g_iSessionStart[client] = GetTime();
    ClearWeaponDeltas(client);

    CPrintToChat(client, "%t", "Reset Rank Success");
}


// =============================================================================
// COMANDOS DE RANK Y TOPS
// =============================================================================
public Action Command_Rank(int client, int args)
{
    if (!CanUseRankCommand(client, true))
    {
        return Plugin_Handled;
    }

    SaveClientData(client);

    char auth[32], escAuth[64], query[1024];
    if (!GetClientSteam2Safe(client, auth, sizeof(auth)))
    {
        CPrintToChat(client, "%t", "Data Loading");
        return Plugin_Handled;
    }

    if (!EscapeSqlString(g_hDatabase, auth, escAuth, sizeof(escAuth), "rank steamid"))
    {
        CPrintToChat(client, "%t", "Data Loading");
        return Plugin_Handled;
    }

    Format(query, sizeof(query),
        "SELECT CASE WHEN me.kills >= %d THEN 1 + (SELECT COUNT(*) FROM player_stats other WHERE other.kills >= %d AND (other.points > me.points OR (other.points = me.points AND (other.kills > me.kills OR (other.kills = me.kills AND (other.deaths < me.deaths OR (other.deaths = me.deaths AND (other.playtime > me.playtime OR (other.playtime = me.playtime AND other.name < me.name))))))))) ELSE 0 END AS rank_pos FROM player_stats me WHERE me.steamid = '%s' LIMIT 1",
        g_cvMinKills.IntValue, g_cvMinKills.IntValue, escAuth
    );
    g_hDatabase.Query(SQL_OnRankPos, query, GetClientUserId(client));

    return Plugin_Handled;
}

public void SQL_OnRankPos(Database db, DBResultSet results, const char[] error, any data)
{
    int client = GetClientOfUserId(data);
    if (client == 0 || !IsClientInGame(client))
    {
        return;
    }

    if (error[0] != '\0')
    {
        LogError("[Umbrella Ranked] Error loading the rank position for %N: %s", client, error);
        CPrintToChat(client, "%t", "Rank Position Error");
        return;
    }

    float kdr = (g_iDeaths[client] > 0) ? float(g_iKills[client]) / float(g_iDeaths[client]) : float(g_iKills[client]);

    char timeStr[64], rankName[48];
    FormatPlayTime(client, g_iPlayTime[client], timeStr, sizeof(timeStr));
    FormatColoredRank(g_iPoints[client], rankName, sizeof(rankName));

    int pos = 0;
    if (results != null && results.FetchRow())
    {
        pos = results.FetchInt(0);
    }

    // Dos líneas: con todos los colores en una sola, el mensaje no entra en el chat.
    if (pos > 0)
    {
        CPrintToChat(client, "%t", "Rank Line", pos, rankName, g_iPoints[client]);
    }
    else
    {
        CPrintToChat(client, "%t", "Unranked Line", rankName, g_iPoints[client]);
    }

    CPrintToChat(client, "%t", "Stats Line", g_iKills[client], g_iDeaths[client], kdr, g_iHeadshots[client], timeStr);
}

public Action Command_Top(int client, int args)
{
    if (!CanUseRankCommand(client, true))
    {
        return Plugin_Handled;
    }

    char query[512];
    Format(query, sizeof(query),
        "SELECT name, points, kills, deaths, (kills * 1.0 / CASE WHEN deaths = 0 THEN 1 ELSE deaths END) AS kdr FROM player_stats WHERE kills >= %d ORDER BY points DESC, kills DESC, deaths ASC, playtime DESC, name ASC LIMIT 50",
        g_cvMinKills.IntValue
    );
    g_hDatabase.Query(SQL_OnTop, query, GetClientUserId(client));

    return Plugin_Handled;
}

public void SQL_OnTop(Database db, DBResultSet results, const char[] error, any data)
{
    int client = GetClientOfUserId(data);
    if (client == 0 || !IsClientInGame(client))
    {
        return;
    }

    if (error[0] != '\0')
    {
        LogError("[Umbrella Ranked] Error loading the points top for %N: %s", client, error);
        CPrintToChat(client, "%t", "Top Load Error");
        return;
    }

    if (results == null)
    {
        return;
    }

    Menu menu = new Menu(MH);

    char title[128];
    Format(title, sizeof(title), "%T", "Top Title", client);
    menu.SetTitle(title);

    int p = 1;
    bool hasRows = false;
    char line[256];
    while (results.FetchRow())
    {
        hasRows = true;

        char n[64], entry[256];
        results.FetchString(0, n, sizeof(n));
        SanitizePlayerName(n, sizeof(n));

        int points = results.FetchInt(1);
        int kills = results.FetchInt(2);
        float kdr = results.FetchFloat(4);

        if (p == 1)
        {
            Format(entry, sizeof(entry), "%T", "Top Line First", client, n, points, kills, kdr);
        }
        else
        {
            Format(entry, sizeof(entry), "%T", "Top Line Rest", client, p, n, points, kills, kdr);
        }

        menu.AddItem("x", entry, ITEMDRAW_DISABLED);
        p++;
    }

    if (!hasRows)
    {
        FormatEx(line, sizeof(line), "%T", "No Ranked Players Yet", client);
        menu.AddItem("empty", line, ITEMDRAW_DISABLED);
    }

    menu.Display(client, 30);
}

public Action Command_TopTime(int client, int args)
{
    if (!CanUseRankCommand(client, false))
    {
        return Plugin_Handled;
    }

    g_hDatabase.Query(SQL_OnTopTimeLoaded, "SELECT name, playtime FROM player_stats ORDER BY playtime DESC, name ASC LIMIT 50", GetClientUserId(client));
    return Plugin_Handled;
}

public void SQL_OnTopTimeLoaded(Database db, DBResultSet results, const char[] error, any data)
{
    int client = GetClientOfUserId(data);
    if (client == 0 || !IsClientInGame(client))
    {
        return;
    }

    if (error[0] != '\0')
    {
        LogError("[Umbrella Ranked] Error loading the playtime top for %N: %s", client, error);
        CPrintToChat(client, "%t", "Top Time Load Error");
        return;
    }

    if (results == null)
    {
        return;
    }

    Menu menu = new Menu(MH);

    char title[128];
    Format(title, sizeof(title), "%T", "Top Time Title", client);
    menu.SetTitle(title);

    int p = 1;
    bool hasRows = false;
    char line[256];
    while (results.FetchRow())
    {
        hasRows = true;

        char name[64], timeStr[64];
        results.FetchString(0, name, sizeof(name));
        SanitizePlayerName(name, sizeof(name));
        FormatPlayTime(client, results.FetchInt(1), timeStr, sizeof(timeStr));

        if (p == 1)
        {
            Format(line, sizeof(line), "%T", "Time Line First", client, name, timeStr);
        }
        else
        {
            Format(line, sizeof(line), "%T", "Time Line Rest", client, p, name, timeStr);
        }

        menu.AddItem("x", line, ITEMDRAW_DISABLED);
        p++;
    }

    if (!hasRows)
    {
        FormatEx(line, sizeof(line), "%T", "No Playtime Yet", client);
        menu.AddItem("empty", line, ITEMDRAW_DISABLED);
    }

    menu.Display(client, 30);
}

public Action Command_Session(int client, int args)
{
    if (!CanUseRankCommand(client, false))
    {
        return Plugin_Handled;
    }

    char pointsDelta[24], timeStr[64];
    FormatSessionPoints(g_iSessionPoints[client], pointsDelta, sizeof(pointsDelta));
    FormatPlayTime(client, GetTime() - g_iConnectTime[client], timeStr, sizeof(timeStr));

    float kdr = (g_iSessionDeaths[client] > 0) ? float(g_iSessionKills[client]) / float(g_iSessionDeaths[client]) : float(g_iSessionKills[client]);
    CPrintToChat(client, "%t", "Session Line", pointsDelta, g_iSessionObjectives[client]);
    CPrintToChat(client, "%t", "Stats Line", g_iSessionKills[client], g_iSessionDeaths[client], kdr, g_iSessionHeadshots[client], timeStr);

    return Plugin_Handled;
}

public Action Command_WeaponMenu(int client, int args)
{
    if (!CanUseRankCommand(client, true))
    {
        return Plugin_Handled;
    }

    QueryWeaponMenu(client);
    return Plugin_Handled;
}

void QueryWeaponMenu(int client)
{
    g_hDatabase.Query(SQL_OnLoadWeaponMenu, "SELECT DISTINCT weapon FROM weapon_stats ORDER BY weapon ASC", GetClientUserId(client));
}

public void SQL_OnLoadWeaponMenu(Database db, DBResultSet results, const char[] error, any data)
{
    int client = GetClientOfUserId(data);
    if (client == 0 || !IsClientInGame(client))
    {
        return;
    }

    if (error[0] != '\0')
    {
        LogError("[Umbrella Ranked] Error loading the weapon menu for %N: %s", client, error);
        CPrintToChat(client, "%t", "Weapon Menu Load Error");
        return;
    }

    if (results == null)
    {
        return;
    }

    Menu menu = new Menu(MenuHandler_WeaponSelect);

    char title[128];
    Format(title, sizeof(title), "%T", "Weapon Menu Title", client);
    menu.SetTitle(title);

    bool hasRows = false;
    char line[256];
    while (results.FetchRow())
    {
        hasRows = true;

        char w[32];
        results.FetchString(0, w, sizeof(w));
        menu.AddItem(w, w);
    }

    if (!hasRows)
    {
        FormatEx(line, sizeof(line), "%T", "No Weapons Yet", client);
        menu.AddItem("empty", line, ITEMDRAW_DISABLED);
    }

    menu.Display(client, 30);
}

public int MenuHandler_WeaponSelect(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        if (g_hDatabase == null)
        {
            return 0;
        }

        char weapon[32], escWeapon[64], query[512];
        menu.GetItem(param2, weapon, sizeof(weapon));
        if (!EscapeSqlString(g_hDatabase, weapon, escWeapon, sizeof(escWeapon), "weapon menu"))
        {
            return 0;
        }

        Format(query, sizeof(query),
            "SELECT p.name, w.kills FROM weapon_stats w JOIN player_stats p ON w.steamid = p.steamid WHERE w.weapon = '%s' ORDER BY w.kills DESC, p.name ASC LIMIT 50",
            escWeapon
        );

        DataPack pack = new DataPack();
        pack.WriteCell(GetClientUserId(param1));
        pack.WriteString(weapon);

        g_hDatabase.Query(SQL_OnTopWeaponLoaded, query, pack);
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }

    return 0;
}

public void SQL_OnTopWeaponLoaded(Database db, DBResultSet results, const char[] error, any data)
{
    DataPack pack = view_as<DataPack>(data);
    pack.Reset();

    int client = GetClientOfUserId(pack.ReadCell());
    char weapon[32];
    pack.ReadString(weapon, sizeof(weapon));
    delete pack;

    if (client == 0 || !IsClientInGame(client))
    {
        return;
    }

    if (error[0] != '\0')
    {
        LogError("[Umbrella Ranked] Error loading the weapon top '%s' for %N: %s", weapon, client, error);
        CPrintToChat(client, "%t", "Weapon Top Load Error");
        return;
    }

    if (results == null)
    {
        return;
    }

    Menu menu = new Menu(MenuHandler_TopWeapon);

    char title[128];
    Format(title, sizeof(title), "%T", "Top Weapon Title", client, weapon);
    menu.SetTitle(title);

    int p = 1;
    bool hasRows = false;
    char line[256];
    while (results.FetchRow())
    {
        hasRows = true;

        char n[64];
        results.FetchString(0, n, sizeof(n));
        SanitizePlayerName(n, sizeof(n));

        int k = results.FetchInt(1);
        if (p == 1)
        {
            Format(line, sizeof(line), "%T", "Weapon Line First", client, n, k);
        }
        else
        {
            Format(line, sizeof(line), "%T", "Weapon Line Rest", client, p, n, k);
        }

        menu.AddItem("x", line, ITEMDRAW_DISABLED);
        p++;
    }

    if (!hasRows)
    {
        FormatEx(line, sizeof(line), "%T", "No Weapon Kills Yet", client);
        menu.AddItem("empty", line, ITEMDRAW_DISABLED);
    }

    menu.ExitBackButton = true;
    menu.Display(client, 30);
}

public int MenuHandler_TopWeapon(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Cancel && param2 == MenuCancel_ExitBack)
    {
        // Volver atrás es navegación dentro del mismo comando: sin cooldown.
        if (g_hDatabase != null && IsClientInGame(param1))
        {
            QueryWeaponMenu(param1);
        }
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }

    return 0;
}

// =============================================================================
// BIENVENIDA Y SONIDOS
// =============================================================================
public Action Timer_CheckWelcome(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client == 0 || !IsClientInGame(client) || g_hDatabase == null)
    {
        return Plugin_Stop;
    }

    char query[512];
    Format(query, sizeof(query),
        "SELECT steamid, points FROM player_stats WHERE kills >= %d ORDER BY points DESC, kills DESC, deaths ASC, playtime DESC, name ASC LIMIT 5",
        g_cvMinKills.IntValue
    );

    g_hDatabase.Query(SQL_OnCheckWelcome, query, GetClientUserId(client));
    return Plugin_Stop;
}

public void SQL_OnCheckWelcome(Database db, DBResultSet results, const char[] error, any data)
{
    int client = GetClientOfUserId(data);
    if (client == 0 || !IsClientInGame(client))
    {
        return;
    }

    if (error[0] != '\0')
    {
        LogError("[Umbrella Ranked] Error checking the top welcome for %N: %s", client, error);
        return;
    }

    if (results == null)
    {
        return;
    }

    char auth[32];
    if (!GetClientSteam2Safe(client, auth, sizeof(auth)))
    {
        return;
    }

    int pos = 1;
    int topPoints = 0;
    bool isTop = false;

    while (results.FetchRow())
    {
        char tsid[32];
        results.FetchString(0, tsid, sizeof(tsid));

        if (StrEqual(tsid, auth))
        {
            topPoints = results.FetchInt(1);
            isTop = true;
            break;
        }

        pos++;
    }

    if (isTop)
    {
        char name[64], rankName[48];
        GetClientName(client, name, sizeof(name));
        SanitizePlayerName(name, sizeof(name));
        FormatColoredRank(topPoints, rankName, sizeof(rankName));

        // %t dentro de CPrintToChatAll: cada jugador lo recibe en su idioma.
        if (pos == 1)
        {
            CPrintToChatAll("%t", "Top1 Welcome", name, rankName);

            char sample[PLATFORM_MAX_PATH], download[PLATFORM_MAX_PATH];
            GetTop1SoundPath(sample, sizeof(sample), download, sizeof(download));
            if (sample[0] != '\0')
            {
                EmitSoundToAll(sample);
            }
        }
        else
        {
            CPrintToChatAll("%t", "Top5 Welcome", pos, name, rankName);
        }
    }
}

// =============================================================================
// LISTENERS DE CHAT
// =============================================================================
public Action Command_Say(int client, const char[] command, int argc)
{
    if (client <= 0 || client > MaxClients)
    {
        return Plugin_Continue;
    }

    char text[192];
    GetCmdArgString(text, sizeof(text));
    StripQuotes(text);
    TrimString(text);

    if (IsChatTriggerMatch(text, "rank"))
    {
        Command_Rank(client, 0);
        return Plugin_Handled;
    }

    if (IsChatTriggerMatch(text, "top"))
    {
        Command_Top(client, 0);
        return Plugin_Handled;
    }

    if (IsChatTriggerMatch(text, "toparmas") || IsChatTriggerMatch(text, "topweapons"))
    {
        Command_WeaponMenu(client, 0);
        return Plugin_Handled;
    }

    if (IsChatTriggerMatch(text, "toptime"))
    {
        Command_TopTime(client, 0);
        return Plugin_Handled;
    }

    if (IsChatTriggerMatch(text, "session"))
    {
        Command_Session(client, 0);
        return Plugin_Handled;
    }

    if (IsChatTriggerMatch(text, "resetrank") || IsChatTriggerMatch(text, "rrank"))
    {
        Command_ResetRank(client, 0);
        return Plugin_Handled;
    }

    return Plugin_Continue;
}

// =============================================================================
// HANDLER MENU SIMPLE
// =============================================================================
public int MH(Menu m, MenuAction a, int p1, int p2)
{
    if (a == MenuAction_End)
    {
        delete m;
    }

    return 0;
}
