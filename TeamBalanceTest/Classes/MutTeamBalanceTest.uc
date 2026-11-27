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
//     "mutate tbidle <name>" makes a bot act idle (IdleSeconds), or stop:
//     it is watched as a player is, and leaves when moved to spectators.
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
//   * SelfTestRed / SelfTestBlue (scores, one line per bot): a mixing check
//     with no human at all. Bots are added, Red's get SelfTestRed's scores
//     and Blue's SelfTestBlue's, their teams are saved as last map's, and
//     the pre-start and match-start passes run; the "self-test" lines show
//     the teams before and after. Use with ToleranceMode=1 for fixed limits.
//   * SelfTestSwitched (scores): with SelfTestRed / SelfTestBlue, the
//     pre-match plans checked instead (SelfTestPlan): bots with these scores
//     count as switched by the balancer in this warm-up, then the pass for a
//     player who arrives while the teams show runs. The "self-test" lines
//     show what each plan ends at and the teams after the pass.
//   * bSelfTestNoPreStart: with SelfTestRed / SelfTestBlue, only the
//     match-start pass runs, on the teams as given (as with no countdown).
//   * bSelfTestLateSwitch: with SelfTestRed / SelfTestBlue, Red's first bot
//     switches to Blue after the pre-start pass, so the match-start pass
//     acts; without it the match-start pass leaves the teams (PreMatchSig).
//   * bSelfTestSwitch: own switches (bRefuseUnfairSwitches) checked with no
//     human. 9 bots, the match started by hand, scores set by team, then five
//     switches the way a player makes them (TestSwitch), one per tick; the
//     "self-test" lines say what each should do and what it did.
//   * bSelfTestIdle: idle players (IdleSeconds) checked with no human: a
//     bot acts idle; the warning, an admin check that must leave it alone,
//     its leave, and the leave check LeaveWaitSeconds later (SelfTestIdle).
//   * "mutate tbremove <name>" makes a bot count as kicked or banned while it
//     stays in the game, as a player does until their connection closes
//     (BeingRemoved); "mutate tbleave <name>" then makes it leave.
//   * "mutate tbkickme" (not logged in as admin) kicks the player who typed
//     it, as WebAdmin's Kick does, and logs what is left of their controller
//     right after it: destroyed (bDeleteMe), or kept while the connection
//     closes (bPendingDestroy), and whether the balancer counts them as gone.
//   * bSelfTestRemove: that checked with no human (SelfTestRemove): a swap
//     is queued, its partner is "kicked", and the swap must be cancelled,
//     the leave noted at once and only once.
//   * bSelfTestJoin: a join that escalates, with no human (SelfTestJoin):
//     a bot joins an uneven 3 v 3 and makes it 4 v 3; the check after the
//     join must switch an established bot, once.
//   * bSelfTestNames: name protection's matching checked with no human, at
//     the map start, against System\TeamBalanceNames.ini as written for it
//     (see SelfTestNames): names, escapes, GUIDs, the download address. The
//     "self-test names" lines list each case that failed and the count.
//   * NameCheckName (% escapes) / NameCheckGuid: after each names load (the
//     server's file, a download), the "name check" line says whether that
//     GUID would be renamed for that name, and whether every GUID the file
//     lists for it keeps it. For a real names file: set them in the local
//     ini only (never in the repository), with LiveNamesURL pointing at it.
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
var config array<float> SelfTestRed;   // mixing self-test without a human (SelfTestMix): Red's scores...
var config array<float> SelfTestBlue;  // ...and Blue's (both empty = off)
var config array<float> SelfTestSwitched; // ...with these: the pre-match plans instead (SelfTestPlan): these bots count as switched
var config bool         bSelfTestNoPreStart; // ...only the match-start pass, on the teams as given
var config bool         bSelfTestLateSwitch; // ...a bot switches between the pre-start and the match-start pass
var int                 SelfStage;     // ...0 = bots not added yet, 1 = waiting for them, 2 = done
var config bool         bSelfTestSwitch; // own-switch self-test without a human (SelfTestSwitch)
var array<Controller>   SelfBig, SelfSmall; // ...the bots of the team with 5 and of the one with 4
var float               SelfWait;      // ...until when the next switch waits for its bot to spawn (0 = not waiting)
var config bool         bSelfTestIdle; // idle self-test without a human (SelfTestIdle)
var Controller          SelfIdle;      // ...its idle bot
var array<string>       IdleBots;      // bots that act idle ("mutate tbidle", SelfTestIdle)
var config bool         bSelfTestRemove; // a kicked or banned player, without a human (SelfTestRemove)
var config bool         bSelfTestJoin;   // a join that escalates, without a human (SelfTestJoin)
var Controller          SelfBot;       // ...the bot "kicked" / the bot that joins
var array<string>       RemovedBots;   // bots that count as kicked or banned ("mutate tbremove", SelfTestRemove)
var config bool         bSelfTestNames; // name protection's matching, no human needed (SelfTestNames)
var int                 NamesOk, NamesRun; // ...cases passed and run
var int                 GapOk, GapRun;  // the gap self-test's cases passed and run (SelfTestGap)
var config string       NameCheckName;  // after each names load: is this name (% escapes) taken from...
var config string       NameCheckGuid;  // ...this GUID, and do all GUIDs listed for it keep it? (NameCheck)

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
    if (bSelfTestNames)
    {
        // The names cases are for the test file (System\TeamBalanceNames.ini).
        // From the second map on the names are an earlier map's download.
        if (class'TeamBalanceNames'.default.LoadedFrom == "")
            SelfTestNames();
        else
            Log("[TeamBalanceTest] self-test names skipped: the names are from "
                $ class'TeamBalanceNames'.default.LoadedFrom $ ", not the test file");
        SelfTestGap();
    }
}

// The own-switch self-test's gaps (SelfTestSwitch) are worked out without
// the extra player's points.
function UpdateGapLimits()
{
    Super.UpdateGapLimits();
    if (bSelfTestSwitch)
        ExtraPts = 0.0;
}

// The gap with sizes one apart (ExtraPts, SignedGap) and a join swap undone
// when the joiner leaves (NoteJoinerLeft), no human needed; run with the
// names self-test. 4 v 3: totals 98.4 (avg 24.6) v 95.1 (avg 31.7). Then
// no gap with an empty team, the leave check's wait, when a check
// escalates, and nobody counting as removed.
function SelfTestGap()
{
    local float OldExtra, OldTol, OldFactor;
    local bool bOldTotals, bOldLeave;
    local int A, B;

    OldExtra = ExtraPts;
    bOldTotals = bUnevenTotals;
    bUnevenTotals = true;
    ExtraPts = 0.0;
    GapCase("4 v 3, totals only", SignedGap(98.4, 4, 95.1, 3), 0.943);
    ExtraPts = 16.0;
    GapCase("4 v 3, 16 per extra player", SignedGap(98.4, 4, 95.1, 3), 5.514);
    GapCase("3 v 4, the bigger team Blue", SignedGap(95.1, 3, 98.4, 4), -5.514);
    GapCase("5 v 4, totals 180 v 180", SignedGap(180.0, 5, 180.0, 4), 3.556);
    GapCase("3 v 3: no extra player", SignedGap(90.0, 3, 81.0, 3), 3.0);
    bUnevenTotals = false;
    GapCase("averages (bUnevenTotals off)", SignedGap(98.4, 4, 95.1, 3), -7.1);
    ExtraPts = OldExtra;
    bUnevenTotals = bOldTotals;

    // a player swapped for joiner 9001, who leaves: the move no longer counts
    A = TrackIndex(9002);
    TrkMoves[A] = 1;
    TrkSwapFor[A] = 9001;
    TrkSwapAt[A] = Level.TimeSeconds;
    NoteJoinerLeft(9001, "Tester");
    GapCase("joiner left at once: moves", TrkMoves[A], 0.0);
    GapCase("joiner left at once: link cleared", TrkSwapFor[A], -1.0);
    // ...and one whose joiner leaves after JoinGraceSeconds: it still counts
    B = TrackIndex(9004);
    TrkMoves[B] = 1;
    TrkSwapFor[B] = 9003;
    TrkSwapAt[B] = Level.TimeSeconds - JoinGraceSeconds - 1.0;
    NoteJoinerLeft(9003, "Tester");
    GapCase("joiner left later: moves", TrkMoves[B], 1.0);
    NoteJoinerLeft(9005, "Tester");
    GapCase("another player left: moves", TrkMoves[A], 0.0);

    // an empty team: no gap (TeamSummary works on GTeam / GScore)
    GTeam.Length = 1;
    GScore.Length = 1;
    GTeam[0] = 0;
    GScore[0] = 15.4;
    TextCase("1 v 0: no gap", TeamSummary(true), "Red (1) avg 15.4 | Blue (0) | Gap n/a");
    GTeam[1] = 1;
    GScore[1] = 10.5;
    TextCase("1 v 1: the gap", string(InStr(TeamSummary(true), "| Blue (1) avg 10.5 | Gap 4.9 |") > 0), "True");
    GTeam.Length = 0;
    GScore.Length = 0;

    // any leave, an idle move too: the leave check LeaveWaitSeconds later
    bOldLeave = bLeaveRebalance;
    bLeaveRebalance = true;
    NoteLeave("Tester", 0);
    GapCase("leave check due after LeaveWaitSeconds", LeaveDue - Level.TimeSeconds, LeaveWaitSeconds);
    EndLeavePasses();
    bLeaveRebalance = bOldLeave;

    // escalation over Tolerance x EscalationFactor; a joiner pass once per join
    OldTol = TolPts;
    OldFactor = EscalationFactor;
    TolPts = 2.0;
    EscalationFactor = 1.5;
    GapCase("escalates at 3.5 (limit 3.0)", byte(EscalatesAt(3.5)), 1.0);
    GapCase("not at 2.9", byte(EscalatesAt(2.9)), 0.0);
    bJoinerPass = true;
    JoinEscalations = 0;
    GapCase("joiner pass, no join to escalate for", byte(EscalatesAt(3.5)), 0.0);
    JoinEscalations = 1;
    GapCase("joiner pass after a join", byte(EscalatesAt(3.5)), 1.0);
    EscalationFactor = 0.0;
    GapCase("EscalationFactor 0: never", byte(EscalatesAt(9.0)), 0.0);
    bJoinerPass = false;
    JoinEscalations = 0;
    TolPts = OldTol;
    EscalationFactor = OldFactor;
    GapCase("nobody: counts as removed", byte(BeingRemoved(None)), 1.0);
    Log("[TeamBalanceTest] self-test gap: " $ GapOk $ " of " $ GapRun $ " cases ok");
}

function GapCase(string What, float Got, float Want)
{
    GapRun++;
    if (Abs(Got - Want) < 0.01)
        GapOk++;
    else
        Log("[TeamBalanceTest] self-test gap FAILED: " $ What $ ": got " $ Got $ ", want " $ Want);
}

function TextCase(string What, string Got, string Want)
{
    GapRun++;
    if (Got == Want)
        GapOk++;
    else
        Log("[TeamBalanceTest] self-test gap FAILED: " $ What $ ": got '" $ Got $ "', want '" $ Want $ "'");
}

// Name protection's matching, against the test TeamBalanceNames.ini
// written for it: Hawk>>[X] for GUIDs 1...1 and 2...2, Jorn>>Bass>> (with
// accents) for 3...3, the reserved name Admin (NoOwnerGuid) also listed for
// 6...6, plus two lines that must be ignored (a 2-letter name, a bad GUID).
function SelfTestNames()
{
    local string G1, G2, G3, G5, G6, Jorn;

    G1 = "11111111111111111111111111111111";
    G2 = "22222222222222222222222222222222";
    G3 = "33333333333333333333333333333333";
    G5 = "55555555555555555555555555555555";
    G6 = "66666666666666666666666666666666";
    Jorn = "J" $ Chr(248) $ "rn" $ Chr(187) $ "B" $ Chr(226) $ "ss" $ Chr(187);
    NameCase("pairs loaded (2 lines ignored)", string(ProtKey.Length), "5");
    NameCase("key of Hawk>>[X]", NameKey("Hawk" $ Chr(187) $ "[X]"), "hawkx");
    NameCase("unescaped Jorn>>Bass>>", Unescape("J%00F8rn%00bbB%00e2ss%00bb"), Jorn);
    NameCase("key of Jorn>>Bass>>", NameKey(Jorn), "jornbass");
    NameCase("100% stays", Unescape("100%"), "100%");
    NameCase("bad escape stays", Unescape("a%zz12b"), "a%zz12b");
    NameCase("%0025 is %", Unescape("%0025x"), "%x");
    NameCase("Hawk_[X], own GUID", string(NameTakenFrom("Hawk_[X]", G1)), "-1");
    NameCase("HaWk(X), own second GUID", string(NameTakenFrom("HaWk(X)", G2)), "-1");
    NameCase("Hawk>>[X], another GUID", string(NameTakenFrom("Hawk" $ Chr(187) $ "[X]", G5) >= 0), "True");
    NameCase("JoRn_BaSS, Hawk's GUID", string(NameTakenFrom("JoRn_BaSS", G1) >= 0), "True");
    NameCase("JoRn_BaSS, own GUID", string(NameTakenFrom("JoRn_BaSS", G3)), "-1");
    NameCase("Hawk (no tag), another GUID", string(NameTakenFrom("Hawk", G5)), "-1");
    NameCase("Xy (too short, ignored)", string(NameTakenFrom("Xy", G5)), "-1");
    NameCase("Yew (bad GUID, ignored)", string(NameTakenFrom("Yew", G5)), "-1");
    NameCase("[ADMIN] (reserved), another GUID", string(NameTakenFrom("[ADMIN]", G5) >= 0), "True");
    NameCase("A.d.m.i.n (reserved), a GUID listed for it", string(NameTakenFrom("A.d.m.i.n", G6)), "-1");
    NameCase("[ADMIN] is reserved", string(IsReservedName("[ADMIN]")), "True");
    NameCase("Hawk_[X] is not reserved", string(IsReservedName("Hawk_[X]")), "False");
    NameCase("Admin2 (another name), another GUID", string(NameTakenFrom("Admin2", G5)), "-1");
    NameCase("Player12 is a default name", string(IsDefaultName(NameKey("Player12"))), "True");
    NameCase("names address", SiblingURL("http://h/x/TeamBalanceRatings.ini?k=1", "TeamBalanceNames.ini"),
        "http://h/x/TeamBalanceNames.ini?k=1");
    NameCase("names address, no path", SiblingURL("http://h", "TeamBalanceNames.ini"), "http://h/TeamBalanceNames.ini");
    Log("[TeamBalanceTest] self-test names: " $ NamesOk $ " of " $ NamesRun $ " cases ok");
}

// A real names file checked without a human (NameCheckName, NameCheckGuid in
// the local ini only): would NameCheckGuid be renamed for NameCheckName, and
// do all the GUIDs the file lists for that name keep it? GUIDs not logged.
function LoadNames(string From)
{
    local int i, nOwn, nKeep;
    local string N;

    Super.LoadNames(From);
    if (NameCheckName == "")
        return;
    N = Unescape(NameCheckName);
    for (i = 0; i < ProtKey.Length; i++)
        if (ProtKey[i] == NameKey(N))
        {
            nOwn++;
            if (NameTakenFrom(N, ProtGuid[i]) < 0)
                nKeep++;
        }
    Log("[TeamBalanceTest] name check (" $ From $ "): " $ N $ " (key " $ NameKey(N) $ ") is listed for "
        $ nOwn $ " GUIDs, " $ nKeep $ " of them keep it; GUID " $ Left(NameCheckGuid, 4) $ "... would be "
        $ Eval(NameTakenFrom(N, Locs(NameCheckGuid)) >= 0, "RENAMED", "left alone"));
}

function NameCase(string What, string Got, string Want)
{
    NamesRun++;
    if (Got == Want)
        NamesOk++;
    else
        Log("[TeamBalanceTest] self-test names FAILED: " $ What $ ": got '" $ Got $ "', want '" $ Want $ "'");
}

function Timer()
{
    if (!bBotsAdded && PreStartBots > 0 && Level.Game.bWaitingToStartMatch && Level.Game.NumPlayers > 0)
    {
        bBotsAdded = true;
        AddPreStartBots(PreStartBots);
    }
    if (bSelfTestSwitch)
        SelfTestSwitch();
    else if (bSelfTestIdle)
        SelfTestIdle();
    else if (bSelfTestRemove)
        SelfTestRemove();
    else if (bSelfTestJoin)
        SelfTestJoin();
    else if (SelfTestRed.Length > 0 && SelfTestBlue.Length > 0 && Level.Game.bWaitingToStartMatch)
        SelfTestMix();
    Super.Timer();
}

// Own switches checked without a human (bSelfTestSwitch, Tolerance 4 and
// MinPlayersForBalance 3 or less). All bots score 30 until the match runs,
// so the match-start pass queues nothing. Then the team with 5 gets 60 50 40
// 25 5 and the one with 4 gets 45 each (totals 180 v 180, gap 0), and these
// switches follow, at most one per tick so the mutator sees each team change:
// 25 to the 4 (gap 11.1: refused), a 45 to the 5 (6 v 3: refused), 5 to the
// 4 (gap 2.2: goes through), a 45 back to the 5 (gap 17.8: refused), 5 back
// (gap 0: goes through).
function SelfTestSwitch()
{
    local int i;

    if (SelfStage == 0)
    {
        SelfStage = 1;
        AddPreStartBots(9);
        return;
    }
    if (SelfStage == 1)
    {
        if (BuildRoster() < 9)
            return;
        for (i = 0; i < GCtrl.Length; i++)
        {
            OvName[i] = GCtrl[i].PlayerReplicationInfo.PlayerName;
            OvScore[i] = 30;
        }
        SelfStage = 2;
        Level.Game.StartMatch();
        return;
    }
    if (SelfStage == 2)
    {
        if (Level.Game.bWaitingToStartMatch || !bTeamsNoted)
            return;
        BuildRoster();
        for (i = 0; i < GCtrl.Length; i++)
        {
            if (GTeam[i] == 0)
                SelfBig[SelfBig.Length] = GCtrl[i];
            else
                SelfSmall[SelfSmall.Length] = GCtrl[i];
        }
        if (SelfBig.Length < SelfSmall.Length)
        {
            SelfBig = SelfSmall;
            SelfSmall.Length = 0;
            for (i = 0; i < GCtrl.Length; i++)
                if (GTeam[i] == 0)
                    SelfSmall[SelfSmall.Length] = GCtrl[i];
        }
        if (SelfBig.Length != 5 || SelfSmall.Length != 4)
        {
            Log("[TeamBalanceTest] self-test: the game made " $ SelfBig.Length $ " v " $ SelfSmall.Length $ ", not 5 v 4");
            SelfStage = 99;
            return;
        }
        OvName.Length = 0;
        OvScore.Length = 0;
        for (i = 0; i < 5; i++)
        {
            OvName[i] = SelfBig[i].PlayerReplicationInfo.PlayerName;
            OvScore[i] = 60 - 10 * i;    // 60 50 40 30 20, then 25 and 5 below
        }
        OvScore[3] = 25;
        OvScore[4] = 5;
        for (i = 0; i < 4; i++)
        {
            OvName[5 + i] = SelfSmall[i].PlayerReplicationInfo.PlayerName;
            OvScore[5 + i] = 45;
        }
        SelfStage = 3;
        Log("[TeamBalanceTest] self-test: start " $ SelfTestTeams() $ " | tolerance " $ Fmt2(TolPts));
        return;
    }
    if (SelfStage == 3)
        SelfSwitch(SelfBig[3], "25 to the team with 4: gap 11.1, refused");
    else if (SelfStage == 4)
        SelfSwitch(SelfSmall[0], "a 45 to the team with 5: 6 v 3, refused");
    else if (SelfStage == 5)
        SelfSwitch(SelfBig[4], "5 to the team with 4: gap 2.2, goes through");
    else if (SelfStage == 6)
        SelfSwitch(SelfSmall[1], "a 45 to the other team: gap 17.8, refused");
    else if (SelfStage == 7)
        SelfSwitch(SelfBig[4], "5 back: gap 0.0, goes through");
    else if (SelfStage == 8)
    {
        // an admin's !balance (no asker here: bots can't type)
        SelfStage = 9;
        SelfWait = Level.TimeSeconds + 15;
        Log("[TeamBalanceTest] self-test: admin check at " $ SelfTestTeams());
        bAdminCheck = true;
        RunBalance(false, None);
        bAdminCheck = false;
        Log("[TeamBalanceTest] self-test: admin check queued " $ PendCtrl.Length);
    }
    else if (SelfStage == 9 && (PendCtrl.Length == 0 || Level.TimeSeconds >= SelfWait))
    {
        SelfStage = 10;
        Log("[TeamBalanceTest] self-test: after the admin check " $ SelfTestTeams() $ ", still waiting " $ PendCtrl.Length);
    }
}

// Idle players checked without a human (bSelfTestIdle, IdleSeconds 30,
// ToleranceMode 1, MinPlayersForBalance 3 or less). 8 bots score 30 until the
// match runs; then Red gets 40 33 31 31 and Blue 30 each (gap 3.75: within
// the tolerance, over the target), and Red's 40 acts idle. Expected: its
// warning 15 s later; an admin check then (best swap: the idle bot, gap 1.25)
// takes 33 instead; at 30 s it goes (a bot leaves); the leave check comes
// LeaveWaitSeconds later, as after any leave (since 1.3.2; the cooldown only
// before).
function SelfTestIdle()
{
    local int i, k;
    local string S;

    if (SelfStage == 0)
    {
        SelfStage = 1;
        AddPreStartBots(8);
        return;
    }
    if (SelfStage == 1)
    {
        if (BuildRoster() < 8)
            return;
        for (i = 0; i < GCtrl.Length; i++)
        {
            OvName[i] = GCtrl[i].PlayerReplicationInfo.PlayerName;
            OvScore[i] = 30;
        }
        SelfStage = 2;
        Level.Game.StartMatch();
        return;
    }
    if (SelfStage == 2)
    {
        if (Level.Game.bWaitingToStartMatch || !bTeamsNoted || MatchStartTime <= 0.0)
            return;    // MatchStartTime: the match-start pass is done (with everyone at 30)
        BuildRoster();
        if (N0 != 4 || N1 != 4)
        {
            Log("[TeamBalanceTest] self-test: the game made " $ N0 $ " v " $ N1 $ ", not 4 v 4");
            SelfStage = 99;
            return;
        }
        OvName.Length = 0;
        OvScore.Length = 0;
        for (i = 0; i < GCtrl.Length; i++)
        {
            OvName[i] = GCtrl[i].PlayerReplicationInfo.PlayerName;
            OvScore[i] = 30;
            if (GTeam[i] != 0)
                continue;
            if (k == 0)
            {
                OvScore[i] = 40;
                SelfIdle = GCtrl[i];
            }
            else if (k == 1)
                OvScore[i] = 33;
            else
                OvScore[i] = 31;
            k++;
        }
        IdleBots[0] = SelfIdle.PlayerReplicationInfo.PlayerName;
        SelfStage = 3;
        SelfWait = Level.TimeSeconds;
        Log("[TeamBalanceTest] self-test: start " $ SelfTestTeams() $ " | idle: " $ IdleBots[0]
            $ " | tolerance " $ Fmt2(TolPts) $ ", target " $ Fmt2(TargetPts));
        return;
    }
    if (SelfStage == 3)
    {
        if (TrkIdleWarned[TrackIndex(SelfIdle.PlayerReplicationInfo.PlayerID)] == 0)
            return;
        SelfStage = 4;
        Log("[TeamBalanceTest] self-test: warned after " $ Fmt1(Level.TimeSeconds - SelfWait) $ " s (expected 15)");
        bAdminCheck = true;
        RunBalance(false, None);
        bAdminCheck = false;
        for (i = 0; i < PendCtrl.Length; i++)
        {
            S = S $ " " $ PendCtrl[i].PlayerReplicationInfo.PlayerName;
            if (PendPartner[i] != None)
                S = S $ "+" $ PendPartner[i].PlayerReplicationInfo.PlayerName;
        }
        Log("[TeamBalanceTest] self-test: admin check queued:" $ S $ " | idle bot in it: " $ IsPending(SelfIdle)
            $ " (expected False)");
        return;
    }
    if (SelfStage == 4)
    {
        if (SelfIdle != None && !SelfIdle.bDeleteMe)
            return;
        SelfStage = 5;
        Log("[TeamBalanceTest] self-test: idle bot gone after " $ Fmt1(Level.TimeSeconds - SelfWait)
            $ " s (expected 30) | " $ SelfTestTeams() $ " | leave check due in "
            $ Fmt1(FMax(LeaveDue - Level.TimeSeconds, 0)) $ " s (expected " $ LeaveWaitSeconds $ "), cooldown "
            $ CooldownLeft() $ " s");
        SelfWait = Level.TimeSeconds;
        return;
    }
    if (SelfStage == 5 && (LeaveDue <= 0.0 || Level.TimeSeconds - SelfWait >= 40))
    {
        SelfStage = 6;
        Log("[TeamBalanceTest] self-test: leave check done " $ Fmt1(Level.TimeSeconds - SelfWait)
            $ " s after the leave | " $ SelfTestTeams() $ ", waiting " $ PendCtrl.Length);
    }
}

// A kicked or banned player checked without a human (bSelfTestRemove,
// MinPlayersForBalance 3 or less). 8 bots score 30 until the match runs; then
// Red gets 45 40 30 30 and Blue 30 each (gap 6.25), an admin check queues a
// swap (gap 1.25 after it), and its Blue bot counts as kicked but stays in
// the game (RemovedBots, BeingRemoved). Expected a tick later: the swap
// cancelled, the bot off the roster and not watched for idling, its leave
// noted, the leave check LeaveWaitSeconds later; then it really leaves (the
// connection closes), and no second leave is noted.
function SelfTestRemove()
{
    local int i, k;

    if (SelfStage == 0)
    {
        SelfStage = 1;
        AddPreStartBots(8);
        return;
    }
    if (SelfStage == 1)
    {
        if (BuildRoster() < 8)
            return;
        for (i = 0; i < GCtrl.Length; i++)
        {
            OvName[i] = GCtrl[i].PlayerReplicationInfo.PlayerName;
            OvScore[i] = 30;
        }
        SelfStage = 2;
        Level.Game.StartMatch();
        return;
    }
    if (SelfStage == 2)
    {
        if (Level.Game.bWaitingToStartMatch || !bTeamsNoted || MatchStartTime <= 0.0)
            return;    // MatchStartTime: the match-start pass is done (with everyone at 30)
        BuildRoster();
        Recompute();
        if (N0 != 4 || N1 != 4)
        {
            Log("[TeamBalanceTest] self-test: the game made " $ N0 $ " v " $ N1 $ ", not 4 v 4");
            SelfStage = 99;
            return;
        }
        OvName.Length = 0;
        OvScore.Length = 0;
        for (i = 0; i < GCtrl.Length; i++)
        {
            OvName[i] = GCtrl[i].PlayerReplicationInfo.PlayerName;
            OvScore[i] = 30;
            if (GTeam[i] == 0 && k < 2)
            {
                OvScore[i] = 45 - 5 * k;
                k++;
            }
        }
        bAdminCheck = true;
        RunBalance(false, None);
        bAdminCheck = false;
        if (PendCtrl.Length == 0 || PendPartner[0] == None)
        {
            Log("[TeamBalanceTest] self-test: the admin check queued no swap | " $ SelfTestTeams());
            SelfStage = 99;
            return;
        }
        SelfBot = PendPartner[0];
        Log("[TeamBalanceTest] self-test: swap queued: " $ PendCtrl[0].PlayerReplicationInfo.PlayerName $ "+"
            $ SelfBot.PlayerReplicationInfo.PlayerName $ " | " $ SelfTestTeams() $ " | now "
            $ SelfBot.PlayerReplicationInfo.PlayerName $ " counts as kicked, still in the game");
        RemovedBots[RemovedBots.Length] = SelfBot.PlayerReplicationInfo.PlayerName;
        SelfStage = 3;
        return;
    }
    if (SelfStage == 3)
    {
        // a tick later: ProcessDeferred and WatchTeams have run
        BuildRoster();
        Log("[TeamBalanceTest] self-test: swap cancelled " $ (PendCtrl.Length == 0) $ " (expected True) | off the roster "
            $ (RosterIndexOf(SelfBot) < 0) $ " (expected True) | watched for idling " $ IdleWatched(SelfBot)
            $ " (expected False) | leaves noted " $ LeaveCount $ " (expected 1), leave check due in "
            $ Fmt1(FMax(LeaveDue - Level.TimeSeconds, 0)) $ " s (expected " $ LeaveWaitSeconds $ ") | " $ SelfTestTeams());
        DeathMatch(Level.Game).KillBot(SelfBot);    // its connection closes
        SelfStage = 4;
        return;
    }
    if (SelfStage == 4)
    {
        SelfStage = 5;
        Log("[TeamBalanceTest] self-test: after it left: leaves noted " $ LeaveCount $ " (expected 1) | " $ SelfTestTeams());
    }
}

// A join that escalates, checked without a human (bSelfTestJoin, bJoinSwaps
// on, bMidMatchBalance off, MinPlayersForBalance 3 or less). 6 bots score 30
// until the match runs; then Red gets 50 40 30 and Blue 20 each, and a bot
// scoring 10 joins Red: 4 v 3. No swap with the joiner helps, so before 1.3.2
// the check after the join switched nobody ("swaps with them only"); now,
// with the gap over Tolerance x EscalationFactor, it escalates once and
// switches an established bot, and no escalation is left for the next check.
function SelfTestJoin()
{
    local DeathMatch DM;
    local Bot B;
    local int i, k;
    local string S;

    if (SelfStage == 0)
    {
        SelfStage = 1;
        DeathMatch(Level.Game).MinPlayers = 6;    // else the game adds a 7th bot at the start (this map only)
        AddPreStartBots(6);
        return;
    }
    if (SelfStage == 1)
    {
        if (BuildRoster() < 6)
            return;
        for (i = 0; i < GCtrl.Length; i++)
        {
            OvName[i] = GCtrl[i].PlayerReplicationInfo.PlayerName;
            OvScore[i] = 30;
        }
        SelfStage = 2;
        Level.Game.StartMatch();
        return;
    }
    if (SelfStage == 2)
    {
        if (Level.Game.bWaitingToStartMatch || !bTeamsNoted || MatchStartTime <= 0.0)
            return;
        BuildRoster();
        Recompute();
        if (N0 != 3 || N1 != 3)
        {
            Log("[TeamBalanceTest] self-test: the game made " $ N0 $ " v " $ N1 $ ", not 3 v 3");
            SelfStage = 99;
            return;
        }
        OvName.Length = 0;
        OvScore.Length = 0;
        for (i = 0; i < GCtrl.Length; i++)
        {
            OvName[i] = GCtrl[i].PlayerReplicationInfo.PlayerName;
            OvScore[i] = 20;
            if (GTeam[i] == 0)
            {
                OvScore[i] = 50 - 10 * k;
                k++;
            }
        }
        // the joiner, as DeathMatch.AddBot adds a bot during the match, on Red
        DM = DeathMatch(Level.Game);
        if (DM.NumPlayers + DM.NumBots + 1 > DM.MinPlayers)
            DM.MinPlayers = DM.NumPlayers + DM.NumBots + 1;    // else it leaves at once (TooManyBots)
        B = DM.SpawnBot();
        if (B == None)
        {
            Log("[TeamBalanceTest] self-test: no bot could join");
            SelfStage = 99;
            return;
        }
        B.PlayerReplicationInfo.PlayerID = DM.CurrentID++;
        DM.NumBots++;
        if (B.PlayerReplicationInfo.Team == None || B.PlayerReplicationInfo.Team.TeamIndex != 0)
        {
            TeamGame(Level.Game).ChangeTeam(B, 0, true);
            TeamGame(Level.Game).Teams[0].AI.SetBotOrders(B, None);
        }
        B.GotoState('Dead', 'MPStart');
        OvName[OvName.Length] = B.PlayerReplicationInfo.PlayerName;
        OvScore[OvScore.Length] = 10;
        SelfBot = B;
        SelfWait = Level.TimeSeconds;
        Log("[TeamBalanceTest] self-test: " $ B.PlayerReplicationInfo.PlayerName $ " (10) joins Red | " $ SelfTestTeams()
            $ " | tolerance " $ Fmt2(TolPts) $ ", escalates over " $ Fmt2(TolPts * EscalationFactor)
            $ ", extra player " $ Fmt1(ExtraPts));
        SelfStage = 3;
        return;
    }
    if (SelfStage == 3)
    {
        // the check after the join (SlowTimer's joiner pass) queues a switch, or finds none in 20 s
        if (PendCtrl.Length == 0 && Level.TimeSeconds - SelfWait < 20)
            return;
        for (i = 0; i < PendCtrl.Length; i++)
        {
            S = S $ " " $ PendCtrl[i].PlayerReplicationInfo.PlayerName;
            if (PendPartner[i] != None)
                S = S $ "+" $ PendPartner[i].PlayerReplicationInfo.PlayerName;
            if (PendCtrl[i] != SelfBot && PendPartner[i] != SelfBot)
                k++;
        }
        Log("[TeamBalanceTest] self-test: after the join, queued:" $ S $ " | an established bot switches " $ (k > 0)
            $ " (expected True) | escalations left " $ JoinEscalations $ " (expected 0) | " $ SelfTestTeams());
        SelfWait = Level.TimeSeconds;
        SelfStage = 4;
        return;
    }
    if (SelfStage == 4 && (PendCtrl.Length == 0 || Level.TimeSeconds - SelfWait >= 60))
    {
        SelfStage = 5;
        Log("[TeamBalanceTest] self-test: switched (still waiting " $ PendCtrl.Length $ ") | " $ SelfTestTeams()
            $ " (expected within the tolerance)");
    }
}

// One switch of the self-test, once C has a pawn (at most 5 s' wait), so a
// refused switch shows the player kept it.
function SelfSwitch(Controller C, string Expect)
{
    local TeamInfo OldTeam;
    local bool bAlive;

    if (SelfWait == 0)
        SelfWait = Level.TimeSeconds + 5;
    if (C.Pawn == None && Level.TimeSeconds < SelfWait)
        return;
    SelfWait = 0;
    SelfStage++;
    OldTeam = C.PlayerReplicationInfo.Team;
    bAlive = C.Pawn != None;
    TestSwitch(C.PlayerReplicationInfo.PlayerName, None);
    Log("[TeamBalanceTest] self-test: " $ Expect $ " -> " $ Eval(C.PlayerReplicationInfo.Team == OldTeam, "refused", "went through")
        $ ", alive " $ bAlive $ " -> " $ (C.Pawn != None) $ " | " $ SelfTestTeams());
}

// Mixing checked without a human (the match never starts, so the passes are
// called here): bots are added, get SelfTestRed's scores on Red and
// SelfTestBlue's on Blue, their teams are saved as last map's line-up, and
// the pre-start pass and then the match-start pass (no team display) run.
// Read the "self-test" lines and the [TeamBalance] mixing line between them.
function SelfTestMix()
{
    local int i, nRed, r, b;
    local array<float> Red, Blue;

    if (SelfStage == 0)
    {
        SelfStage = 1;
        AddPreStartBots(SelfTestRed.Length + SelfTestBlue.Length);
        return;
    }
    if (SelfStage != 1 || BuildRoster() < SelfTestRed.Length + SelfTestBlue.Length)
        return;
    SelfStage = 2;
    for (i = 0; i < GCtrl.Length; i++)
        if (GTeam[i] == 0)
            nRed++;
    Red  = SelfTestRed;
    Blue = SelfTestBlue;
    if (nRed != Red.Length)    // the game put the bigger team on the other side
    {
        Red  = SelfTestBlue;
        Blue = SelfTestRed;
    }
    if (nRed != Red.Length)
    {
        Log("[TeamBalanceTest] self-test: the game made " $ nRed $ " v " $ (GCtrl.Length - nRed) $ ", not the sizes given");
        return;
    }
    for (i = 0; i < GCtrl.Length; i++)
    {
        OvName[OvName.Length] = GCtrl[i].PlayerReplicationInfo.PlayerName;
        if (GTeam[i] == 0)
            OvScore[OvScore.Length] = Red[r++];
        else
            OvScore[OvScore.Length] = Blue[b++];
    }
    BuildRoster();
    if (SelfTestSwitched.Length > 0)
    {
        SelfTestPlan();
        return;
    }
    History.AddLineup(GKey, GTeam, HistoryMaps, NowMinute());
    Log("[TeamBalanceTest] self-test: last map's teams " $ SelfTestTeams() $ " | target " $ Fmt2(TargetPts)
        $ ", tolerance " $ Fmt2(TolPts) $ ", spread margin " $ Fmt2(SpreadPts));
    if (!bSelfTestNoPreStart)
    {
        RunBalance(false, None, true);
        NotePreMatchPass();
        Log("[TeamBalanceTest] self-test: after the pre-start pass " $ SelfTestTeams());
    }
    if (bSelfTestLateSwitch)
    {
        BuildRoster();
        for (i = 0; i < GCtrl.Length; i++)
            if (GTeam[i] == 0)
            {
                Log("[TeamBalanceTest] self-test: " $ int(GScore[i]) $ " switches to Blue");
                TestSwitch(GCtrl[i].PlayerReplicationInfo.PlayerName, None);
                break;
            }
        Log("[TeamBalanceTest] self-test: after the switch " $ SelfTestTeams());
    }
    RunBalance(true, None);
    Log("[TeamBalanceTest] self-test: after the match-start pass " $ SelfTestTeams());
}

// The pre-match plans checked without a human (SelfTestSwitched): the bots
// with those scores count as switched by the balancer in this warm-up (as
// MovePlayer marks them), then the pass BalanceArrivals runs for a player who
// arrives while the teams show. Expect the second plan when it ends more than
// the spread margin lower.
function SelfTestPlan()
{
    local int i, j, T;
    local float G1, G2;
    local string Marked;

    for (i = 0; i < GCtrl.Length; i++)
        for (j = 0; j < SelfTestSwitched.Length; j++)
            if (Abs(GScore[i] - SelfTestSwitched[j]) < 0.01)
            {
                T = TrackIndex(GCtrl[i].PlayerReplicationInfo.PlayerID);
                TrkMoves[T] = 1;
                TrkWarm[T] = 1;
                if (HistoryReady())
                    History.AddMove(RosterKey(GCtrl[i]), NowMinute());
                Marked = Marked $ " " $ int(GScore[i]);
                break;
            }
    Log("[TeamBalanceTest] self-test: teams " $ SelfTestTeams() $ " | switched in this warm-up:" $ Marked
        $ " | target " $ Fmt2(TargetPts) $ ", tolerance " $ Fmt2(TolPts) $ ", spread margin " $ Fmt2(SpreadPts));
    PassMoved.Length = 0;
    G1 = PlanPass(MaxMovesPerPass, false);
    G2 = PlanPass(MaxMovesPerPass, true);
    Log("[TeamBalanceTest] self-test: the plans end at gap " $ Fmt2(G1) $ " (leaving them alone first) and "
        $ Fmt2(G2) $ " (switching them again)");
    bNoMix = true;
    RunBalance(false, None, true);
    bNoMix = false;
    Log("[TeamBalanceTest] self-test: after the pass " $ SelfTestTeams());
}

// "Red 85 55 48 | Blue 83 63 46 | gap 1.33"
function string SelfTestTeams()
{
    local int i, t;
    local string S;

    BuildRoster();
    for (t = 0; t < 2; t++)
    {
        S = S $ Eval(t == 0, "Red", " | Blue");
        for (i = 0; i < GCtrl.Length; i++)
            if (GTeam[i] == t)
                S = S $ " " $ int(GScore[i]);
    }
    return S $ " | gap " $ Fmt2(Gap());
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
        if (PRI == None || PRI.bOnlySpectator || PRI.Team == None || BeingRemoved(C))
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
// move), for the timeline's hollow arrows. A live pawn dies, as in the game,
// unless the switch was refused (bRefuseUnfairSwitches).
function TestSwitch(string PlayerName, PlayerController Sender)
{
    local Controller C;
    local TeamGame TG;
    local TeamInfo OldTeam;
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
    OldTeam = C.PlayerReplicationInfo.Team;
    NewTeam = 1 - OldTeam.TeamIndex;
    bOld = TG.bPlayersBalanceTeams;
    TG.bPlayersBalanceTeams = false;    // as a switch to the bigger team would be refused
    if (TG.ChangeTeam(C, NewTeam, true) && C.PlayerReplicationInfo.Team != OldTeam && C.Pawn != None)
        C.Pawn.PlayerChangedTeam();
    TG.bPlayersBalanceTeams = bOld;
    // a bot loses its squad either way (see ExecuteMove)
    if (Bot(C) != None && Bot(C).Squad == None && UnrealTeamInfo(C.PlayerReplicationInfo.Team).AI != None)
        UnrealTeamInfo(C.PlayerReplicationInfo.Team).AI.SetBotOrders(Bot(C), None);
    if (C.PlayerReplicationInfo.Team == OldTeam)
        TestTell(Sender, C.PlayerReplicationInfo.PlayerName $ " stays on " $ TeamName(1 - NewTeam) $ " (own switch refused, test).");
    else
        TestTell(Sender, C.PlayerReplicationInfo.PlayerName $ " switched to " $ TeamName(NewTeam) $ " (own switch, test).");
}

// "mutate tbidle <name>": that bot acts idle (IdleSeconds), or stops.
function TestIdle(string PlayerName, PlayerController Sender)
{
    local int i;

    for (i = 0; i < IdleBots.Length; i++)
        if (IdleBots[i] ~= PlayerName)
        {
            IdleBots.Remove(i, 1);
            TestTell(Sender, PlayerName $ " stops acting idle (test).");
            return;
        }
    IdleBots[i] = PlayerName;
    TestTell(Sender, PlayerName $ " acts idle (test): to spectators after " $ Max(IdleSeconds, MinIdleSeconds) $ " s.");
}

function bool IsIdleBot(Controller C)
{
    local int i;

    for (i = 0; i < IdleBots.Length; i++)
        if (IdleBots[i] ~= C.PlayerReplicationInfo.PlayerName)
            return true;
    return false;
}

// Bots are watched too: those acting idle (tbidle) never do anything, the
// others always do.
function bool IdleWatched(Controller C)
{
    return Super.IdleWatched(C) || (Bot(C) != None && C.PlayerReplicationInfo != None
        && C.PlayerReplicationInfo.Team != None && !BeingRemoved(C));
}

// A bot marked with "mutate tbremove" (or by SelfTestRemove) counts as kicked
// or banned while it stays in the game, as a player does until the
// connection closes.
function bool BeingRemoved(Controller C)
{
    local int i;

    if (Super.BeingRemoved(C))
        return true;
    if (C.PlayerReplicationInfo == None)
        return false;
    for (i = 0; i < RemovedBots.Length; i++)
        if (RemovedBots[i] ~= C.PlayerReplicationInfo.PlayerName)
            return true;
    return false;
}

// "mutate tbkickme": the server kicks the player who typed it, as WebAdmin's
// Kick does (AccessControl.KickPlayer: the message, then Destroy), and logs
// what is left of their controller right after it. The engine keeps a
// connected player's controller until the connection has closed: if it marks
// it bPendingDestroy, the balancer counts them as gone at once (BeingRemoved).
function TestKickMe(PlayerController Sender)
{
    local string Who;
    local bool bKicked;

    if (Sender == None || Sender.PlayerReplicationInfo == None || Level.Game.AccessControl == None)
        return;
    Who = Sender.PlayerReplicationInfo.PlayerName;
    bKicked = Level.Game.AccessControl.KickPlayer(Sender);
    if (!bKicked)
    {
        TestTell(Sender, "Not kicked: an admin is never kicked. Use adminlogout first.");
        Log("[TeamBalanceTest] tbkickme: " $ Who $ " not kicked (an admin)");
        return;
    }
    BuildRoster();
    Log("[TeamBalanceTest] tbkickme: " $ Who $ " kicked | right after it: bDeleteMe " $ Sender.bDeleteMe
        $ ", bPendingDestroy " $ Sender.bPendingDestroy $ ", counts as removed " $ BeingRemoved(Sender)
        $ ", on the roster " $ (RosterIndexOf(Sender) >= 0) $ " (expected: removed True, on the roster False)");
}

// "mutate tbremove <name>": that bot counts as kicked or banned from now on
// (BeingRemoved) but stays in the game; "mutate tbleave <name>" ends it.
function TestRemove(string PlayerName, PlayerController Sender)
{
    local Controller C;

    for (C = Level.ControllerList; C != None; C = C.NextController)
        if (Bot(C) != None && C.PlayerReplicationInfo != None && C.PlayerReplicationInfo.PlayerName ~= PlayerName)
            break;
    if (C == None)
    {
        TestTell(Sender, "No bot " $ PlayerName $ ".");
        return;
    }
    RemovedBots[RemovedBots.Length] = C.PlayerReplicationInfo.PlayerName;
    TestTell(Sender, C.PlayerReplicationInfo.PlayerName $ " counts as kicked (test): gone for the balancer,"
        $ " still in the game. tbleave makes it leave.");
}

function bool IdleActive(Controller C, int T)
{
    local bool bActive;

    bActive = Super.IdleActive(C, T);
    if (Bot(C) == None)
        return bActive;
    return !IsIdleBot(C);
}

// A bot can't spectate: it leaves, as an idle player who is kicked does.
function MoveIdle(Controller C, int Limit)
{
    local string Who, From;

    if (Bot(C) == None || DeathMatch(Level.Game) == None)
    {
        Super.MoveIdle(C, Limit);
        return;
    }
    Who = C.PlayerReplicationInfo.PlayerName;
    From = TeamName(C.PlayerReplicationInfo.Team.TeamIndex);
    DeathMatch(Level.Game).KillBot(C);
    Log("[TeamBalance] idle: " $ Who $ " moved from " $ From $ " to spectators after " $ Limit $ " s (test: the bot left)");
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
    else if (Cmd ~= "tbremove" && Rest != "")
        TestRemove(Rest, Sender);
    else if (Cmd ~= "tbkickme")
        TestKickMe(Sender);
    else if (Cmd ~= "tbidle" && Rest != "")
        TestIdle(Rest, Sender);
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
