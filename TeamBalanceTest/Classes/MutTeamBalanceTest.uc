//=============================================================================
// MutTeamBalanceTest  -  TEST BUILD ONLY, never put this on a live server.
//
// Same as MutTeamBalance, except that bots are balanced like players, so the
// balancer can be watched on a local server with one human and some bots.
//   * Bots get their balancing score from BotScores, in the order they join
//     (the list repeats when it runs out). Humans keep their real rating.
//   * "mutate tbscore <name> <score>" sets anyone's score mid-match, bot or
//     human, to force an imbalance. "mutate tblist" lists everyone's score.
//   * "mutate tbmove <name>" (or "mutate tbmove me") switches a player now,
//     the way SwapMode 1/2 takes out a living swap partner - for checking
//     what the stats log records.
//   * "mutate tbvote <name> off|on" makes a bot vote balancing off, or take
//     the vote back (!voteoff / !voteon), since bots can't type.
//   * "mutate tbask <name>" makes a bot ask to switch teams on the team
//     display, or take it back (a right-click), since bots can't click.
//   * "mutate tbaddbot" adds a bot before the start (a player arriving while
//     the teams show; "admin addbots" only adds bots when the match starts).
//   * "mutate tbcountry <name> <code>" gives a player or bot a country flag on
//     the team display (local addresses have none); "mutate tbgeo <a.b.c.d>"
//     looks an address up in the country table.
//   * "mutate tbendgame [red|blue] [goal]" ends the match now (that team one
//     point ahead; out of time, or with "goal" at the goal score), to see
//     what shows at the end without playing it out.
//     "mutate tbcap red|blue [name]" or "mutate tbcap <name>" gives a team a
//     point, as a capture would, credited to that player (or the team's
//     first), and says who has how many: for the match timeline and the
//     flags (from 3, the hat) after the names. "mutate tbovertime" puts the
//     match into overtime (the OT mark on the timeline). "mutate tbswitch
//     <name>" (or "me") switches a player the way they would themselves
//     (the timeline's hollow arrow, not the balancer's solid one).
//     "mutate tbleave <name>" makes a bot leave the server (the leave check).
//   * "mutate tbping <name> <ms> [loss]" gives a bot a ping and packet loss
//     (%), shown on the pre-match team display (here bots' pings show too).
//   * "mutate tbspree <name> <kills>" / "mutate tbmulti <name> <kills>" (or
//     "me") gives a player a spree / multi-kill of that many kills, for the
//     rewards after their name (counted as real ones are, at their highest
//     level; no kills or score). Bots make real ones too. "mutate
//     tbheadshots <name> <n>" adds n headshot kills (Head Hunter at 15:
//     InstaGib bots make none), "mutate tbfirstblood <name>" gives First
//     Blood (if nobody has it yet); a Hat Trick is 3 captures (tbcap).
//   * "mutate tbname <name> <new name>" (or "me") renames a player or bot
//     the way the game does (at most 20 letters); "mutate tblongnames" gives
//     every bot a 20-letter name of wide letters, the longest a name can
//     be, for the team display.
//   * PreStartBots: the game adds bots only when the match starts, so the
//     team display would show the human alone. This many bots are added
//     before, when the first human joins (they spawn at the start as usual).
//   * NearHumanBots: the first this many bots get the first human's score
//     +0.5, -0.5, +0.5 ... instead of BotScores, so the human has players
//     close enough to swap with fairly on the team display (with BotScores
//     alone, nobody is within the point or so a fair swap allows).
//   * The game's own bot balancing (bBalanceTeams) is switched off while the
//     map runs; it would otherwise delete bots when team sizes differ. It is
//     not saved to UT2004.ini.
//
// Settings: section [TeamBalanceTest.MutTeamBalanceTest] of MutTeamBalance.ini.
//=============================================================================
class MutTeamBalanceTest extends MutTeamBalance;

var config array<float> BotScores;   // balancing score per bot, in join order
var config int          PreStartBots; // bots added before the match start (0 = none)
var config int          NearHumanBots; // the first N bots get the first human's score +-0.5

var array<int>    BotID;             // PlayerID of each bot seen, in join order
var array<string> OvName;            // "mutate tbscore" overrides, by player name
var array<float>  OvScore;
var bool          bBotsAdded;

function PostBeginPlay()
{
    Super.PostBeginPlay();
    NoStockBotBalancing();
    Log("[TeamBalanceTest] TEST BUILD: bots are balanced like players. BotScores="
        $ BotScores.Length $ " entries");
}

function Timer()
{
    if (!bBotsAdded && PreStartBots > 0 && Level.Game.bWaitingToStartMatch && Level.Game.NumPlayers > 0)
    {
        bBotsAdded = true;
        AddPreStartBots(PreStartBots);
    }
    Super.Timer();
}

// What DeathMatch.AddBot does once the match runs (before it, AddBot only
// remembers the bot for the start). The bot waits without a pawn and is
// spawned with everyone at the start (GameInfo.StartMatch).
function AddPreStartBots(int Count)
{
    local DeathMatch DM;
    local Bot B;
    local int i;

    DM = DeathMatch(Level.Game);
    if (DM == None)
        return;
    // A bot over the server's MinPlayers removes itself as soon as it enters
    // the game (TooManyBots): make room, for this map only (not saved).
    if (DM.NumPlayers + DM.NumBots + Count > DM.MinPlayers)
    {
        DM.MinPlayers = DM.NumPlayers + DM.NumBots + Count;
        Log("[TeamBalanceTest] MinPlayers raised to " $ DM.MinPlayers $ " for this map");
    }
    for (i = 0; i < Count; i++)
    {
        B = DM.SpawnBot();
        if (B == None)
            break;
        B.PlayerReplicationInfo.PlayerID = DM.CurrentID++;
        DM.NumBots++;
        B.GotoState('Dead', 'MPStart');
    }
    Log("[TeamBalanceTest] added " $ i $ " bots before the match start");
}

function NoStockBotBalancing()
{
    local TeamGame TG;

    TG = TeamGame(Level.Game);
    if (TG != None && TG.bBalanceTeams)
        TG.bBalanceTeams = false;
}

// As in MutTeamBalance, and the log says when the display links' texts no
// longer fit one update (TakeBudget: spread over the next ones, as for a
// player joining a full server during the match) and when they have caught
// up.
function UpdateLinks()
{
    local bool bWas;

    bWas = bLinkBacklog;
    Super.UpdateLinks();
    if (bLinkBacklog != bWas)
        Log("[TeamBalanceTest] display links: " $ Eval(bLinkBacklog, "texts wait for the next update (over the budget)",
            "caught up"));
}

// As in MutTeamBalance, but bots are included.
function int BuildRoster()
{
    local Controller C;
    local PlayerReplicationInfo PRI;
    local int n;
    local float S;

    NoStockBotBalancing();
    GCtrl.Length  = 0;
    GScore.Length = 0;
    GTeam.Length  = 0;
    GKey.Length   = 0;

    for (C = Level.ControllerList; C != None; C = C.NextController)
    {
        PRI = C.PlayerReplicationInfo;
        if (PRI == None || PRI.bOnlySpectator || PRI.Team == None)
            continue;
        if (PlayerController(C) == None && !PRI.bBot)
            continue;

        n = GCtrl.Length;
        TrackIndex(PRI.PlayerID);
        GCtrl[n] = C;
        GTeam[n] = PRI.Team.TeamIndex;
        GKey[n]  = RosterKey(C);
        if (!OverrideScore(PRI.PlayerName, S))
        {
            if (PlayerController(C) != None)
                S = ScoreFor(PlayerController(C));
            else
                S = BotScore(PRI);
        }
        GScore[n] = S;
    }
    return GCtrl.Length;
}

// Bots have no GUID: the history (moves, line-ups) knows them by name.
function string RosterKey(Controller C)
{
    if (PlayerController(C) == None && C.PlayerReplicationInfo != None)
        return "bot " $ C.PlayerReplicationInfo.PlayerName;
    return Super.RosterKey(C);
}

// ChangeTeam takes a bot out of its old team's squads but gives it no orders
// on the new team. Without a squad the bot wanders aimlessly and floods the
// log with "Accessed None 'Squad'". Players have no squad, so the real
// mutator doesn't need this.
function bool ExecuteMove(Controller C, int NewTeam, out string MovedText)
{
    local TeamGame TG;

    if (!Super.ExecuteMove(C, NewTeam, MovedText))
        return false;
    TG = TeamGame(Level.Game);
    if (Bot(C) != None && TG != None && TG.Teams[NewTeam].AI != None)
        TG.Teams[NewTeam].AI.SetBotOrders(Bot(C), None);
    return true;
}

function float BotScore(PlayerReplicationInfo PRI)
{
    local int i;
    local float S;

    if (BotScores.Length == 0)
        return DefaultUnknownRating;
    for (i = 0; i < BotID.Length; i++)
        if (BotID[i] == PRI.PlayerID)
            break;
    if (i == BotID.Length)
    {
        BotID[i] = PRI.PlayerID;
        if (i < NearHumanBots && HumanScore(S))
            Log("[TeamBalanceTest] bot " $ PRI.PlayerName $ " gets the human's score "
                $ Fmt1(S) $ " + " $ Fmt1(NearOffset(i)));
        else
            Log("[TeamBalanceTest] bot " $ PRI.PlayerName $ " gets score " $ Fmt1(BotScores[i % BotScores.Length]));
    }
    if (i < NearHumanBots && HumanScore(S))
        return S + NearOffset(i);
    return BotScores[i % BotScores.Length];
}

// NearHumanBots: +0.5, -0.5, +0.5 ...
function float NearOffset(int i)
{
    if (i % 2 == 0)
        return 0.5;
    return -0.5;
}

// The first human's score now (their rating; "mutate tbscore" counts).
function bool HumanScore(out float S)
{
    local Controller C;

    for (C = Level.ControllerList; C != None; C = C.NextController)
    {
        if (PlayerController(C) == None || C.PlayerReplicationInfo == None
            || C.PlayerReplicationInfo.bOnlySpectator)
            continue;
        if (!OverrideScore(C.PlayerReplicationInfo.PlayerName, S))
            S = ScoreFor(PlayerController(C));
        return true;
    }
    return false;
}

function bool OverrideScore(string PlayerName, out float Score)
{
    local int i;

    for (i = 0; i < OvName.Length; i++)
    {
        if (OvName[i] ~= PlayerName)
        {
            Score = OvScore[i];
            return true;
        }
    }
    return false;
}

// Bots have no GUID: count only the humans.
function LogRatingCoverage()
{
    local int i, nHumans, nUnknown;
    local float Elo, Mu, Sg, Rt;

    for (i = 0; i < GCtrl.Length; i++)
    {
        if (PlayerController(GCtrl[i]) == None)
            continue;
        nHumans++;
        if (!LookupRating(Locs(PlayerController(GCtrl[i]).GetPlayerIDHash()), Elo, Mu, Sg, Rt))
            nUnknown++;
    }
    Log("[TeamBalance] ratings coverage: " $ (nHumans - nUnknown) $ " of " $ nHumans
        $ " players have ratings; " $ nUnknown $ " treated as unknown (test build: "
        $ (GCtrl.Length - nHumans) $ " bots use BotScores)");
}

// "mutate tbmove <name>" / "mutate tbmove me": switch that player to the other
// team now, the way SwapMode 1/2 does it - a living player is taken out
// without being killed and respawned. For checking the stats log.
function TestMove(string Who, PlayerController Sender)
{
    local int i, T;
    local string MovedText, S;
    local Controller C;

    BuildRoster();
    for (i = 0; i < GCtrl.Length; i++)
    {
        if (Who ~= "me")
        {
            if (GCtrl[i] == Sender)
                break;
        }
        else if (InStr(Caps(GCtrl[i].PlayerReplicationInfo.PlayerName), Caps(Who)) >= 0)
            break;
    }
    if (i == GCtrl.Length)
        S = "no player matching '" $ Who $ "'";
    else if (!CanTakeOut(GCtrl[i]))
        S = GCtrl[i].PlayerReplicationInfo.PlayerName $ " can't be taken out now (flag carrier or in a vehicle)";
    else
    {
        C = GCtrl[i];
        T = 1 - GTeam[i];
        if (SwitchNow(C, T, MovedText))
        {
            AnnounceMsg(MSG_MOVED + T, C.PlayerReplicationInfo, None, "", "");
            S = C.PlayerReplicationInfo.PlayerName $ " switched to " $ TeamName(T);
        }
        else
            S = "switching " $ C.PlayerReplicationInfo.PlayerName $ " failed";
    }
    Log("[TeamBalanceTest] tbmove: " $ S);
    TestTell(Sender, "tbmove: " $ S $ " (test).");    // not to be mistaken for the "moved to" line everyone gets
}

// A reply to a test command: a chat line with ChatPrefix, like the mutator's
// own. ClientMessage would put the player's own name in front, as if they had
// typed it.
function TestTell(PlayerController PC, string S)
{
    if (PC != None)
        SendChatLine(PC, Prefixed(S));
}

// The test build counts bots, so no "(bots not counted)".
function string PlayersNote()
{
    return "";
}

// "mutate tbvote <name> off|on": that player (or bot) votes balancing off, or
// takes the vote back, as if they had typed !voteoff / !voteon.
function TestVote(string Who, bool bOff, PlayerController Sender)
{
    local int i;
    local string S;

    BuildRoster();
    for (i = 0; i < GCtrl.Length; i++)
        if (InStr(Caps(GCtrl[i].PlayerReplicationInfo.PlayerName), Caps(Who)) >= 0)
            break;
    if (i == GCtrl.Length)
        S = "no player matching '" $ Who $ "'";
    else
    {
        SetVote(GCtrl[i], bOff);
        if (bOff) S = " voted off - ";
        else      S = " took their vote back - ";
        S = GCtrl[i].PlayerReplicationInfo.PlayerName $ S $ VoteText();
    }
    Log("[TeamBalanceTest] tbvote: " $ S);
    TestTell(Sender, S);
}

// "mutate tbcountry <name> <code>": that player (or bot) shows this country's
// flag on the team display (local addresses have no country; "" = none).
function TestCountry(string Who, string Code, PlayerController Sender)
{
    local int i, T;
    local string S;

    BuildRoster();
    for (i = 0; i < GCtrl.Length; i++)
        if (InStr(Caps(GCtrl[i].PlayerReplicationInfo.PlayerName), Caps(Who)) >= 0)
            break;
    if (i == GCtrl.Length)
        S = "no player matching '" $ Who $ "'";
    else
    {
        T = TrackIndex(GCtrl[i].PlayerReplicationInfo.PlayerID);
        TrkCountry[T] = Locs(Code);
        TrkCountryDone[T] = 1;
        S = GCtrl[i].PlayerReplicationInfo.PlayerName $ " now shows '" $ TrkCountry[T] $ "'";
    }
    TestTell(Sender, S);
}

// "mutate tbask <name>": that player (or bot) right-clicks on the team display.
function TestAsk(string Who, PlayerController Sender)
{
    local int i, T, nWith, nSame;
    local string S;

    PrepareRequests();
    for (i = 0; i < GCtrl.Length; i++)
        if (InStr(Caps(GCtrl[i].PlayerReplicationInfo.PlayerName), Caps(Who)) >= 0)
            break;
    if (i == GCtrl.Length)
        S = "no player matching '" $ Who $ "'";
    else if (!bDisplay)
        S = "the teams are not showing";
    else
    {
        T = TrackIndex(GCtrl[i].PlayerReplicationInfo.PlayerID);
        S = GCtrl[i].PlayerReplicationInfo.PlayerName;
        if (TrkAsk[T] != 0)
        {
            TrkAsk[T] = 0;
            S = S $ " no longer asks to switch";
        }
        else if (TrkChose[T] != 0 || ReqOK[i] == 0 || SwitchChance(i, nWith, nSame) == 0)
            S = S $ ": no switch could go through (a right-click would do nothing)";
        else
        {
            TrkAsk[T] = 1;
            S = S $ " asks to switch";
        }
        GrantRequests();
        bHintsDirty = true;
    }
    Log("[TeamBalanceTest] tbask: " $ S);
    TestTell(Sender, S);
}

// "mutate tbendgame [red|blue] [goal]": the match ends now, with that team
// (Red by default) one point ahead: as at the time limit (the clock goes to
// 0), or with "goal" as if the goal score was reached (the clock runs on).
function TestEndGame(string Team, PlayerController Sender)
{
    local TeamGame TG;
    local int Win;

    TG = TeamGame(Level.Game);
    if (TG == None || Level.Game.bWaitingToStartMatch || Level.Game.bGameEnded)
    {
        TestTell(Sender, "Only while a team match is running.");
        return;
    }
    if (Left(Team, 4) ~= "blue")
        Win = 1;
    if (TG.Teams[Win].Score <= TG.Teams[1 - Win].Score)
        TG.Teams[Win].Score = TG.Teams[1 - Win].Score + 1;
    if (InStr(Locs(Team), "goal") < 0)
    {
        TG.RemainingTime = 0;
        TG.GameReplicationInfo.RemainingTime = 0;
    }
    Log("[TeamBalanceTest] match ended by tbendgame, " $ TeamName(Win) $ " wins");
    TG.EndGame(None, "TimeLimit");
}

// Bots count as players here, on the match timeline too (joins, leaves,
// own switches).
function bool TimelinePlayer(PlayerReplicationInfo PRI)
{
    return true;
}

// Bots' pings show on the team display here (tbping gives them one).
function bool ShowBotPings()
{
    return true;
}

// "mutate tbping <name> <ms> [loss]": a bot's ping (and packet loss, %) as the
// scoreboard and the team display show it. The game never sets a bot's, so
// it stays; a human's own is measured again within seconds.
function TestPing(string Rest, PlayerController Sender)
{
    local Controller C;
    local string PlayerName, Value, Loss;

    if (!Divide(Rest, " ", PlayerName, Value))
        return;
    if (!Divide(Value, " ", Value, Loss))
        Loss = "0";
    for (C = Level.ControllerList; C != None; C = C.NextController)
        if (C.PlayerReplicationInfo != None && C.PlayerReplicationInfo.PlayerName ~= PlayerName)
            break;
    if (C == None)
    {
        TestTell(Sender, "No player " $ PlayerName $ ".");
        return;
    }
    C.PlayerReplicationInfo.Ping = Clamp(int(Value) / 4, 0, 255);
    C.PlayerReplicationInfo.PacketLoss = Clamp(int(Loss), 0, 100);
    C.PlayerReplicationInfo.NetUpdateTime = Level.TimeSeconds - 1;
    TestTell(Sender, C.PlayerReplicationInfo.PlayerName $ ": ping " $ (C.PlayerReplicationInfo.Ping * 4)
        $ " ms, packet loss " $ C.PlayerReplicationInfo.PacketLoss $ "%.");
}

// "mutate tbswitch <name>": that player (or bot) switches teams the way a
// player does it themselves (the game's ChangeTeam, not the balancer's
// move), for the timeline's hollow arrows. A live pawn dies, as in the game.
function TestSwitch(string PlayerName, PlayerController Sender)
{
    local Controller C;
    local TeamGame TG;
    local bool bOld;
    local int NewTeam;

    TG = TeamGame(Level.Game);
    if (TG == None)
        return;
    for (C = Level.ControllerList; C != None; C = C.NextController)
        if (C.PlayerReplicationInfo != None && C.PlayerReplicationInfo.Team != None
            && (C.PlayerReplicationInfo.PlayerName ~= PlayerName || (PlayerName ~= "me" && C == Sender)))
            break;
    if (C == None)
    {
        TestTell(Sender, "No player " $ PlayerName $ " on a team.");
        return;
    }
    NewTeam = 1 - C.PlayerReplicationInfo.Team.TeamIndex;
    bOld = TG.bPlayersBalanceTeams;
    TG.bPlayersBalanceTeams = false;    // as a switch to the bigger team would be refused
    if (TG.ChangeTeam(C, NewTeam, true) && C.Pawn != None)
        C.Pawn.PlayerChangedTeam();
    TG.bPlayersBalanceTeams = bOld;
    TestTell(Sender, C.PlayerReplicationInfo.PlayerName $ " switched to " $ TeamName(NewTeam) $ " (own switch, test).");
}

// "mutate tbleave <name>": that bot leaves the server, as a player who
// disconnects would (the leave check, bLeaveRebalance). The game's KillBot
// lowers MinPlayers, so no bot comes in its place.
function TestLeave(string PlayerName, PlayerController Sender)
{
    local Controller C;
    local string S;

    for (C = Level.ControllerList; C != None; C = C.NextController)
        if (Bot(C) != None && C.PlayerReplicationInfo != None && C.PlayerReplicationInfo.PlayerName ~= PlayerName)
            break;
    if (C == None || DeathMatch(Level.Game) == None)
    {
        TestTell(Sender, "No bot " $ PlayerName $ ". Players leave with disconnect or spectate.");
        return;
    }
    S = C.PlayerReplicationInfo.PlayerName;
    if (C.PlayerReplicationInfo.Team != None)
        S = S $ " left " $ TeamName(C.PlayerReplicationInfo.Team.TeamIndex);
    else
        S = S $ " left";
    DeathMatch(Level.Game).KillBot(C);
    TestTell(Sender, S $ " (test). The teams are checked in " $ LeaveWaitSeconds $ " s.");
}

// "mutate tbcap red|blue [name]" or "mutate tbcap <name>" (or "me"): a
// capture (the team's score, no goal check) credited to that player - with
// only a team, to the first player found on it - for their team (the game's
// own count, PRI.GoalsScored: the flags after the name, the hat from 3). The
// displays get it at once, and the reply says who has how many.
function TestCap(string Rest, PlayerController Sender)
{
    local TeamGame TG;
    local Controller C, Who;
    local string TeamWord, PlayerName;
    local int Team;

    TG = TeamGame(Level.Game);
    if (TG == None || Level.Game.bWaitingToStartMatch || Level.Game.bGameEnded)
    {
        TestTell(Sender, "Only while a team match is running.");
        return;
    }
    if (!Divide(Rest, " ", TeamWord, PlayerName))
        TeamWord = Rest;
    if (!(TeamWord ~= "red") && !(TeamWord ~= "blue") && TeamWord != "")
    {
        PlayerName = TeamWord;    // a name alone: that player's team
        Team = -1;
    }
    else if (TeamWord ~= "blue")
        Team = 1;
    for (C = Level.ControllerList; C != None; C = C.NextController)
    {
        if (C.PlayerReplicationInfo == None || C.PlayerReplicationInfo.Team == None
            || (Team >= 0 && C.PlayerReplicationInfo.Team.TeamIndex != Team))
            continue;
        if (PlayerName != "" && (C.PlayerReplicationInfo.PlayerName ~= PlayerName || (PlayerName ~= "me" && C == Sender)))
        {
            Who = C;
            break;
        }
        if (Who == None && Team >= 0)
            Who = C;
    }
    if (Who == None)
    {
        TestTell(Sender, "No player " $ PlayerName $ " on a team.");
        return;
    }
    Team = Who.PlayerReplicationInfo.Team.TeamIndex;
    TG.Teams[Team].Score += 1;
    TG.Teams[Team].NetUpdateTime = Level.TimeSeconds - 1;
    Who.PlayerReplicationInfo.GoalsScored++;
    UpdateLinks();
    TestTell(Sender, TeamName(Team) $ " scores: " $ Who.PlayerReplicationInfo.PlayerName $ " has "
        $ Who.PlayerReplicationInfo.GoalsScored $ " (test capture).");
}

// "mutate tbspree <name> <kills>" (Kind 0) / "mutate tbmulti <name> <kills>"
// (1): a spree / multi-kill of that many kills for that player (or "me"),
// counted the way NoteKill counts real ones, at the highest level it reached.
// "mutate tbheadshots <name> <n>" (2): n headshot kills. "mutate
// tbfirstblood <name>" (3): First Blood, if nobody has it yet.
function TestReward(string Rest, byte Kind, PlayerController Sender)
{
    local Controller C;
    local string PlayerName, Value;
    local int T, i, N;

    if (Level.Game.bWaitingToStartMatch || Level.Game.bGameEnded)
    {
        TestTell(Sender, "Only while a match is running.");
        return;
    }
    if (!Divide(Rest, " ", PlayerName, Value))
        return;
    for (C = Level.ControllerList; C != None; C = C.NextController)
        if (C.PlayerReplicationInfo != None && C.PlayerReplicationInfo.Team != None
            && (C.PlayerReplicationInfo.PlayerName ~= PlayerName || (PlayerName ~= "me" && C == Sender)))
            break;
    if (C == None)
    {
        TestTell(Sender, "No player " $ PlayerName $ " on a team.");
        return;
    }
    N = Clamp(int(Value), 1, 40);
    T = TrackIndex(C.PlayerReplicationInfo.PlayerID);
    if (Kind == 0)
    {
        TrkSpree[T] = 0;
        for (i = 0; i < N; i++)
            SpreeKill(T);
        TrkSpree[T] = 0;    // that spree is over: the next real kill starts another
    }
    else if (Kind == 1)
    {
        ChainKill(T, false);
        for (i = 1; i < N; i++)
            ChainKill(T, true);
        TrkChain[T] = 0;
    }
    else if (Kind == 2)
    {
        for (i = 0; i < N; i++)
            HeadshotKill(T);
    }
    else if (bFirstBloodDone)
    {
        TestTell(Sender, "Somebody has First Blood already.");
        return;
    }
    else
    {
        bFirstBloodDone = true;
        AddReward(T, 13, 1);
    }
    UpdateLinks();
    if (Kind == 0)
        TestTell(Sender, C.PlayerReplicationInfo.PlayerName $ ": a spree of " $ N $ " kills (test).");
    else if (Kind == 1)
        TestTell(Sender, C.PlayerReplicationInfo.PlayerName $ ": a multi-kill of " $ N $ " kills (test).");
    else if (Kind == 2)
        TestTell(Sender, C.PlayerReplicationInfo.PlayerName $ ": " $ TrkHeads[T] $ " headshots (test).");
    else
        TestTell(Sender, C.PlayerReplicationInfo.PlayerName $ ": First Blood (test).");
}

// "mutate tbname <name> <new name>" (or "me"): renames that player or bot
// through the game (GameInfo.ChangeName: colour codes out, cut to 20
// letters, spaces made "_"). "mutate tblongnames" (PlayerName "*"): every bot
// gets a 20-letter name of wide letters, numbered to keep them apart.
function TestName(string PlayerName, string NewName, PlayerController Sender)
{
    local Controller C;
    local int N;

    for (C = Level.ControllerList; C != None; C = C.NextController)
    {
        if (C.PlayerReplicationInfo == None)
            continue;
        if (PlayerName == "*" && Bot(C) != None)
        {
            N++;
            Level.Game.ChangeName(C, "WWWWWWWWWWWWWWWWWW" $ Right("0" $ N, 2), true);
        }
        else if (PlayerName != "*" && (C.PlayerReplicationInfo.PlayerName ~= PlayerName || (PlayerName ~= "me" && C == Sender)))
        {
            Level.Game.ChangeName(C, NewName, true);
            TestTell(Sender, "Now " $ C.PlayerReplicationInfo.PlayerName $ " (test).");
            return;
        }
    }
    if (PlayerName == "*")
        TestTell(Sender, N $ " bots renamed (test).");
    else
        TestTell(Sender, "No player " $ PlayerName $ ".");
}

function Mutate(string MutateString, PlayerController Sender)
{
    local string Cmd, Rest, PlayerName, Value;
    local int i;

    if (!Divide(MutateString, " ", Cmd, Rest))
    {
        Cmd = MutateString;
        Rest = "";
    }

    if (Cmd ~= "tblist" && Sender != None)
    {
        BuildRoster();
        for (i = 0; i < GCtrl.Length; i++)
            TestTell(Sender, TeamName(GTeam[i]) $ "  " $ GCtrl[i].PlayerReplicationInfo.PlayerName
                $ "  " $ Fmt1(GScore[i]));
        TestTell(Sender, TeamSummary());
    }
    else if (Cmd ~= "tbmove" && Rest != "")
        TestMove(Rest, Sender);
    else if (Cmd ~= "tbvote" && Divide(Rest, " ", PlayerName, Value))
        TestVote(PlayerName, Value ~= "off", Sender);
    else if (Cmd ~= "tbask" && Rest != "")
        TestAsk(Rest, Sender);
    else if (Cmd ~= "tbcountry" && Divide(Rest, " ", PlayerName, Value))
        TestCountry(PlayerName, Value, Sender);
    else if (Cmd ~= "tbgeo" && Rest != "")
    {
        if (Geo == None)
            TestTell(Sender, "No country table (TeamBalanceGeo.ini).");
        else
            TestTell(Sender, Rest $ " is in '" $ Geo.CountryOf(Rest) $ "' (DB-IP " $ Geo.Month $ ").");
    }
    else if (Cmd ~= "tbaddbot")
    {
        if (Level.Game.bWaitingToStartMatch)
        {
            AddPreStartBots(1);    // a player arriving while the teams show
            TestTell(Sender, "Bot added before the start.");
        }
        else
            TestTell(Sender, "The match is running: use admin addbots 1.");
    }
    else if (Cmd ~= "tbendgame")
        TestEndGame(Rest, Sender);
    else if (Cmd ~= "tbcap")
        TestCap(Rest, Sender);
    else if (Cmd ~= "tbswitch" && Rest != "")
        TestSwitch(Rest, Sender);
    else if (Cmd ~= "tbleave" && Rest != "")
        TestLeave(Rest, Sender);
    else if (Cmd ~= "tbping" && Rest != "")
        TestPing(Rest, Sender);
    else if (Cmd ~= "tbspree" && Rest != "")
        TestReward(Rest, 0, Sender);
    else if (Cmd ~= "tbmulti" && Rest != "")
        TestReward(Rest, 1, Sender);
    else if (Cmd ~= "tbheadshots" && Rest != "")
        TestReward(Rest, 2, Sender);
    else if (Cmd ~= "tbfirstblood" && Rest != "")
        TestReward(Rest $ " 1", 3, Sender);
    else if (Cmd ~= "tbname" && Divide(Rest, " ", PlayerName, Value))
        TestName(PlayerName, Value, Sender);
    else if (Cmd ~= "tblongnames")
        TestName("*", "", Sender);
    else if (Cmd ~= "tbovertime" && !Level.Game.bWaitingToStartMatch && !Level.Game.bGameEnded)
    {
        // as if the time ran out with the scores level (the clock keeps running)
        Level.Game.bOverTime = true;
        TestTell(Sender, "Overtime (test): the next capture wins, or use tbendgame.");
    }
    else if (Cmd ~= "tbscore" && Divide(Rest, " ", PlayerName, Value))
    {
        for (i = 0; i < OvName.Length; i++)
            if (OvName[i] ~= PlayerName)
                break;
        OvName[i]  = PlayerName;
        OvScore[i] = float(Value);
        Log("[TeamBalanceTest] score of " $ PlayerName $ " set to " $ Fmt1(OvScore[i]));
        TestTell(Sender, "Score of " $ PlayerName $ " set to " $ Fmt1(OvScore[i]) $ ".");
    }

    Super.Mutate(MutateString, Sender);
}

defaultproperties
{
    FriendlyName="Team Balance (TEST: bots count as players)"
    Description="TEST BUILD of Team Balance: bots are balanced like players, with scores from BotScores. Never use on a live server."
    BotScores(0)=60.0
    BotScores(1)=55.0
    BotScores(2)=50.0
    BotScores(3)=10.0
    BotScores(4)=5.0
    BotScores(5)=0.0
    PreStartBots=6
    NearHumanBots=2
}
