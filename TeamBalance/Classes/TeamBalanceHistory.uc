//=============================================================================
// TeamBalanceHistory
// What the balancer remembers between maps, in System\TeamBalanceHistory.ini
// (written by the mutator, safe to delete: it starts again empty):
//
//   [History TeamBalanceHistory]
//   MapsPlayed=212                                  maps whose match ran
//   LastPlayed=29898730                             last minute a match was running
//   Moves=(Guid="1a2b...",Map=213)                  one line per team switch
//   Lineups=(Guid="1a2b...",Team=0,Map=212)         each player's team at the end
//
// Map = the map's number in MapsPlayed order; the map being played is
// MapsPlayed + 1 until its match ends. LastPlayed = minutes since 1970 by the
// server clock (MutTeamBalance.NowMinute). Moves spread switches over players
// (no one moved every map); line-ups let the match-start pass mix teams up
// instead of repeating them. Both are kept for the last HistoryMaps maps, and
// forgotten after HistoryIdleMinutes without play: players start fresh when
// they come back, usually the next day.
//=============================================================================
class TeamBalanceHistory extends Object
    config(TeamBalanceHistory)
    PerObjectConfig;

const MaxMoves = 500;       // oldest moves dropped beyond this

struct MoveEntry
{
    var string Guid;
    var int    Map;
};

struct TeamEntry
{
    var string Guid;
    var int    Team;
    var int    Map;
};

var config int              MapsPlayed;
var config int              LastPlayed;
var config array<MoveEntry> Moves;
var config array<TeamEntry> Lineups;

// Forgets everything after IdleMinutes without play (0 = never), or if the
// server clock went back. True if it did.
function bool Expire(int Now, int IdleMinutes)
{
    if (LastPlayed <= 0 || (Moves.Length == 0 && Lineups.Length == 0))
        return false;
    if (Now >= LastPlayed && (IdleMinutes <= 0 || Now - LastPlayed < IdleMinutes))
        return false;
    Moves.Length   = 0;
    Lineups.Length = 0;
    SaveConfig();
    return true;
}

// A match is running: players are playing now (saved with the next change).
function Played(int Now)
{
    LastPlayed = Now;
}

// Forgets what is older than the last Keep maps.
function Prune(int Keep)
{
    local int i;

    for (i = Moves.Length - 1; i >= 0; i--)
        if (Moves[i].Map < MapsPlayed + 1 - Keep)
            Moves.Remove(i, 1);
    for (i = Lineups.Length - 1; i >= 0; i--)
        if (Lineups[i].Map <= MapsPlayed - Keep)
            Lineups.Remove(i, 1);
}

// A switch on the map being played.
function AddMove(string Guid, int Now)
{
    local int n;

    if (Guid == "")
        return;
    if (Moves.Length >= MaxMoves)
        Moves.Remove(0, Moves.Length - MaxMoves + 1);
    n = Moves.Length;
    Moves.Length = n + 1;
    Moves[n].Guid = Guid;
    Moves[n].Map  = MapsPlayed + 1;
    LastPlayed = Now;
    SaveConfig();
}

// Switches of Guid on the map being played and the Keep maps before it.
function int RecentMoves(string Guid, int Keep)
{
    local int i, n;

    if (Keep <= 0)
        return 0;
    for (i = 0; i < Moves.Length; i++)
        if (Moves[i].Guid == Guid && Moves[i].Map >= MapsPlayed + 1 - Keep)
            n++;
    return n;
}

// The teams at the end of the map being played; it becomes the last map.
function AddLineup(array<string> Keys, array<int> Teams, int Keep, int Now)
{
    local int i, n;

    MapsPlayed++;
    for (i = 0; i < Keys.Length; i++)
    {
        if (Keys[i] == "")
            continue;
        n = Lineups.Length;
        Lineups.Length = n + 1;
        Lineups[n].Guid = Keys[i];
        Lineups[n].Team = Teams[i];
        Lineups[n].Map  = MapsPlayed;
    }
    LastPlayed = Now;
    Prune(Keep);
    SaveConfig();
}

// The map change AddLineup was for failed (MutTeamBalance.TravelFailed): the
// map is still being played, so its line-up goes (saved again when it ends),
// and its moves count for it again. What AddLineup pruned stays gone: the
// oldest map, which that save drops anyway.
function UndoLineup()
{
    local int i;

    if (MapsPlayed <= 0)
        return;
    for (i = Lineups.Length - 1; i >= 0; i--)
        if (Lineups[i].Map == MapsPlayed)
            Lineups.Remove(i, 1);
    MapsPlayed--;
    SaveConfig();
}

// Guid's team Back maps ago (0 = the last map), or -1 if they weren't there.
function int TeamOn(string Guid, int Back)
{
    local int i, Map;

    Map = MapsPlayed - Back;
    for (i = 0; i < Lineups.Length; i++)
        if (Lineups[i].Map == Map && Lineups[i].Guid == Guid)
            return Lineups[i].Team;
    return -1;
}

defaultproperties
{
}
