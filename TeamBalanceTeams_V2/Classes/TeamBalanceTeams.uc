//=============================================================================
// TeamBalanceTeams  (package TeamBalanceTeams_V2)
// The team display before the match. One per player, owned by their
// PlayerController and replicated only to them. While the mutator holds the
// countdown before the match it sets bShow, and the client draws the teams
// (Red left, Blue right) through a TeamBalanceTeamsView that this actor adds
// to the player's screen.
//
// Names, teams and Ready flags come from the game's own player list
// (GameReplicationInfo.PRIArray), so a switch shows at once. The mutator
// sends only what the game doesn't: the time left, who was moved or asked to
// switch, this player's own line (Hint) and lines for everyone (Note).
//
// A right-click while the teams show asks to switch (ServerRequest, counted in
// Requests); the mutator decides. A left-click is the game's own Ready. A pin
// or unpin is reported (ServerPinned), and the mutator tells the player.
// Whether the player's spectator view is on is reported too (ServerSpecView),
// so the mutator's hint on spectating says how to show it, or how to hide it,
// or nothing (the player turned the reminders off).
//
// Clients keep the version they downloaded: once live, this package is
// frozen, and a change needs a new one (TeamBalanceTeams_V3).
//=============================================================================
class TeamBalanceTeams extends ReplicationInfo;

var PlayerReplicationInfo OwnerPRI;   // the player this link is for (the server sets it): only their client adds a view
var bool   bShow;        // the teams are on screen
var bool   bRequests;    // a right-click asks to switch (bSwitchRequests)
var int    SecondsLeft;  // until the match starts
var string Moved;        // PlayerIDs moved by the balancer for this match: ",3,7," ("," = none)
var string Asked;        // ...who asked to switch
var string Switched;     // ...who switched at their own request
var string Hint;         // this player's own line(s), split by Chr(10)
var string Note;         // line(s) for everyone, shown in grey under the player's own (e.g. mid-match balancing)
var string Version;      // the mutator's version ("v1.1.2"), small in the lower right corner
var string ChatPrefix;   // the server's chat prefix ("[TB]"; "" = none): the spectator view groups its lines
var int    TalkSeconds;  // ...and how long its talk (say, team say) stays there, in seconds (the server's SpecTalkSeconds)
var bool   bFlags;       // a country flag before each name (the server has its country table)
var string Countries;    // PlayerID=code: ",3=us,7=de," (anyone not in it: the UT2004 logo)
var string Avg0, Avg1;   // the team averages for the column headers ("" = not shown)
var string Ratings;      // PlayerID=score: ",3=33.7," ("" = not shown, bDisplayRatings)
var string CapCounts;    // PlayerID=captures this match: ",3=2," (a small flag each after the name)
var string Rewards;      // PlayerID=the rewards they have, each which (0..14: sprees of 5..30 kills, multi-kills of 2..8+, First Blood, Head Hunter) and how many, in TLChars: ",3=BBHC," (one Rampage, two Multi Kills)
var string KillCounts;   // PlayerID=enemy kills this match: ",3=12," (the spectator view; the game keeps it on the server; sent to spectators only)
var string VotedOff;     // who voted balancing off (!voteoff): ",3,7," (a red sign after the name)
var bool   bBotPings;    // bots' pings show too (the test build, which can give them one)
var bool   bBalancingOff;    // balancing is off (any reason): the logos in the corners show the "no" sign
var int    Peeks;        // raised by the server for !teams: the player's view opens or closes
var int    Pins;         // ...for !teams pin: it stays up (while dead or spectating), or closes
var int    PeekSeconds;  // during the match, !teams shows the teams this long (TeamDisplayPeekSeconds)
var string NoticeText;   // a notice at the top that TeamBalanceMsg_V3 has none for ("Sam left Red - Teams checked in 30s"; colour codes included)
var int    Notices;      // ...raised by the server for each one: the view shows it (TeamBalanceNotice)
// The match timeline, sent during the match as it grows (TLNow > 0), and once
// more when it is over (TLDuration > 0):
var int    TLNow;        // during the match: the match clock in seconds at the server's last update (every 2 s)
var int    TLDuration;   // the match's length in seconds
var string TLStrength;   // the gap where it changed: 3-character records, the second (2 TLChars) and the value (TLChars index - 32 = half points, + Red stronger; "." none)
var string TLMoves;      // ",312r,330b,": balancer moves, second of the match and the new team
var string TLCaps;       // ",95r,410b,": flag captures
var string TLSwitches;   // ",312r,": players who switched teams themselves (to that team)
var string TLJoins;      // ",95b,": players who joined a team during the match
var string TLLeaves;     // ",95b,": ...and who left one
var string TLOnOff;      // ",0f,312n,": balancing turned off (f) or on (n); "0f" = off from the start
var string TLNote;       // the line under it
var int    TLEven;       // a gap of at most this many half points counts as even (purple)
var bool   bTLTimeUp;    // the match ran out of time (a checkered flag at the end)
var int    TLTol;        // the balancer's tolerance in half points (dotted lines)
var string TLSizes;      // ",0=EE,95=FE,": team sizes when they changed (TLChars indexes, Red then Blue)
var int    TLOvertime;   // when overtime began, in seconds (0: none)
var int    TLPeakTime;   // the sample with the biggest gap, in seconds (-1: stayed even)
var int    TLGap;        // the gap now (at the line's end) in tenths of a point, + Red stronger: the number shown there

var int    Requests;     // server: right-clicks so far (the mutator counts them)
var int    PinReports;   // server: pins and unpins reported so far (ServerPinned; the mutator tells the player)
var bool   bPinnedNow;   // server: ...and whether the display is pinned now
var bool   bSpecKnown;   // server: the client has said whether its spectator view is on (ServerSpecView)
var bool   bSpecViewOn;  // server: ...and it is on
var bool   bNoReminders; // server: ...and the player turned the reminders off (no spectator hint)
var TeamBalanceTeamsView View;   // client: the drawing
var bool   bNotOurs;     // client: another player's link (logged once, no view)
var int    Received;     // client: updates from the server so far (PostNetReceive): the view reads its lists again only after one

replication
{
    reliable if (bNetDirty && Role == ROLE_Authority)
        OwnerPRI, bShow, bRequests, SecondsLeft, Moved, Asked, Switched, Hint, Note, Version, ChatPrefix, TalkSeconds, bFlags, Countries,
        Avg0, Avg1, Ratings, CapCounts, Rewards, KillCounts, VotedOff, bBotPings, bBalancingOff, Peeks, Pins, PeekSeconds,
        NoticeText, Notices,
        TLNow, TLDuration, TLStrength, TLMoves, TLCaps, TLNote, TLEven, bTLTimeUp,
        TLTol, TLSizes, TLOvertime, TLPeakTime, TLGap, TLSwitches, TLJoins, TLLeaves, TLOnOff;
    reliable if (Role < ROLE_Authority)
        ServerRequest, ServerPinned, ServerSpecView;
}

function ServerRequest()
{
    Requests++;
}

// The player pinned or unpinned their team display (!teams pin, a key bound
// to "TeamsDisplay pin", or !teams while pinned): the client keeps the pin,
// the mutator says which it is now.
function ServerPinned(bool bOn)
{
    bPinnedNow = bOn;
    PinReports++;
}

// The player's spectator view setting (on or off), and whether they turned
// the reminders off, as the view starts and whenever they change (!teams
// while spectating, the settings window).
function ServerSpecView(bool bOn, bool bNoHints)
{
    bSpecViewOn = bOn;
    bNoReminders = bNoHints;
    bSpecKnown = true;
}

// On the owning client: add the view as soon as this arrives. It draws while
// the teams show before the match, and on request during it.
// Only for the local player's own link. A spectator's client gets the link of
// the player they watch as well: the game treats the watched player as the
// spectator's view target, which makes their owner-only actors relevant to
// the spectator (as their weapon). A view for that link drew a second,
// out-of-date copy under the spectator's own (V1: a 0 behind the kill
// counts, old rewards, the chat split between the two). The link says whose
// it is (OwnerPRI). Not the engine's Owner: in the first local test of V2
// (2026-11-12) the player's own link drew nothing with an Owner check.
simulated event Tick(float DeltaTime)
{
    local PlayerController PC;

    if (View != None || bNotOurs || Level.NetMode == NM_DedicatedServer)
        return;
    PC = Level.GetLocalPlayerController();
    if (PC == None || PC.Player == None || PC.Player.InteractionMaster == None
        || PC.PlayerReplicationInfo == None || OwnerPRI == None)
        return;    // not all here yet
    if (OwnerPRI != PC.PlayerReplicationInfo)
    {
        bNotOurs = true;    // a watched player's link, or another player's on a listen server
        Log("TeamBalanceTeams: " $ OwnerPRI.PlayerName $ "'s link, no view for it");
        return;
    }
    View = TeamBalanceTeamsView(PC.Player.InteractionMaster.AddInteraction(
        "TeamBalanceTeams_V2.TeamBalanceTeamsView", PC.Player));
    if (View != None)
        View.Link = self;
    Log("TeamBalanceTeams: view " $ Eval(View != None, "added", "FAILED"));
}

// The match has started (the mutator destroys the links) or the player left.
simulated event Destroyed()
{
    if (View != None)
        View.Remove();
    View = None;
    Super.Destroyed();
}

// On the client, after each update from the server: the view reads the
// lists again (ReadLists, ReadStrength, ReadEvents) only then, not every
// frame. (Simulated: on a client, the engine skips a non-simulated function
// of this server-made actor.)
simulated event PostNetReceive()
{
    Received++;
}

defaultproperties
{
    bAlwaysRelevant=False
    bOnlyRelevantToOwner=True
    RemoteRole=ROLE_SimulatedProxy
    NetUpdateFrequency=4.0
    bNetNotify=True
    Moved=","
    Asked=","
    Switched=","
    VotedOff=","
    Rewards=","
    KillCounts=","
    TLPeakTime=-1
    TalkSeconds=30
}
