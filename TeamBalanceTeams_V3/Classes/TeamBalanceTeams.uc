//=============================================================================
// TeamBalanceTeams  (package TeamBalanceTeams_V3)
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
// Requests); the mutator decides. A left-click is the game's own Ready; once
// ready, another left-click hides the teams for this player until the match
// starts (!teams brings them back), and the mutator is told
// (ServerTeamsHidden: a request to switch is then dropped). A pin
// or unpin is reported (ServerPinned), and the mutator tells the player.
// Whether the player's spectator view is on is reported too (ServerSpecView),
// so the mutator's hint on spectating says how to show it, or how to hide it,
// or nothing (the player turned the reminders off).
//
// V3 (TeamBalance 1.3.0): the balancer's notices come through here
// (ClientNotice, in order, none lost), as soon as the view is there and has
// said where this player wants them (ServerNoticePlace, again at each
// change); TeamBalanceNotice puts them at the top or lower down, as the
// player picked (else the server's NoticePlace), with the server's sizes and
// times. Chat only: none on screen, the chat lines alone (the server then
// sends the chat line for the notices that have only a notice, the join and
// leave ones). A notice for a player waiting to be switched is
// kept up until the switch (KeepUp; ClientUnpinNotice). V2 had one notice
// text (NoticeText, Notices) for the join and leave notices only.
//
// Clients keep the version they downloaded: once live, this package is
// frozen, and a change needs a new one (TeamBalanceTeams_V4).
//=============================================================================
class TeamBalanceTeams extends ReplicationInfo;

const KeepInterval = 0.5;    // a notice kept up is shown again this often (KeepUp)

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
var byte   NoticePlace;  // the server's place for the notices (NoticePlace): 1 at the top, 2 lower down, 3 chat only (a player's own pick goes first)
var int    NoticeBottomY;    // ...lower down: how far, in percent of the screen height
var int    NoticeSizes[4];   // ...their font sizes: at the top for everyone, for the player concerned; lower down the same
var int    NoticeSeconds;    // ...how long they stay up: for everyone
var int    YouNoticeSeconds; // ...for the player concerned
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
var bool   bNoticesOK;   // server: the client has its view: notices go through here (ClientNotice), no longer TeamBalanceMsg_V3
var byte   NoticeChoice; // server: ...and where the player has them (ServerNoticePlace): 1 at the top, 2 lower down, 3 chat only
var bool   bTeamsHidden; // server: before the match, the player hid the teams after Ready (ServerTeamsHidden)
var bool   bHiddenSeen;  // server: ...the mutator has seen that (a request dropped, logged)
var TeamBalanceTeamsView View;   // client: the drawing
var string KeepText;     // client: the notice kept up while the player waits to be switched (KeepUp; "" = none)
var float  KeepUntil;    // ...until then at most
var float  NextKeep;     // ...shown again then
var bool   bNotOurs;     // client: another player's link (logged once, no view)
var int    Received;     // client: updates from the server so far (PostNetReceive): the view reads its lists again only after one

replication
{
    reliable if (bNetDirty && Role == ROLE_Authority)
        OwnerPRI, bShow, bRequests, SecondsLeft, Moved, Asked, Switched, Hint, Note, Version, ChatPrefix, TalkSeconds, bFlags, Countries,
        Avg0, Avg1, Ratings, CapCounts, Rewards, KillCounts, VotedOff, bBotPings, bBalancingOff, Peeks, Pins, PeekSeconds,
        NoticePlace, NoticeBottomY, NoticeSizes, NoticeSeconds, YouNoticeSeconds,
        TLNow, TLDuration, TLStrength, TLMoves, TLCaps, TLNote, TLEven, bTLTimeUp,
        TLTol, TLSizes, TLOvertime, TLPeakTime, TLGap, TLSwitches, TLJoins, TLLeaves, TLOnOff;
    reliable if (Role == ROLE_Authority)
        ClientNotice, ClientUnpinNotice;
    reliable if (Role < ROLE_Authority)
        ServerRequest, ServerPinned, ServerSpecView, ServerNoticePlace, ServerTeamsHidden;
}

function ServerRequest()
{
    Requests++;
}

// Where the player has the notices (PlaceNow), told by their view when it
// starts and at each change: from the first time on the mutator sends its
// notices here (none on screen for chat only).
function ServerNoticePlace(byte Place)
{
    NoticeChoice = Place;
    bNoticesOK = true;
}

// On the client: where this player has the notices, 1 at the top, 2 lower
// down, 3 chat only: their own pick (the settings window), else the server's.
simulated function byte PlaceNow()
{
    if (View != None && View.Settings != None && View.Settings.NoticePlace != 0)
        return View.Settings.NoticePlace;
    return NoticePlace;
}

// On the client: how far down the notices go when lower down, in percent of
// the screen height: their own pick (70, 75 or 80), else the server's.
simulated function int BottomNow()
{
    if (View != None && View.Settings != None && View.Settings.NoticeHeight >= 70 && View.Settings.NoticeHeight <= 80)
        return View.Settings.NoticeHeight;
    return NoticeBottomY;
}

// Before the match, the player hid the teams after Ready (another left-click),
// or brought them back (!teams, the key).
function ServerTeamsHidden(bool bHidden)
{
    bTeamsHidden = bHidden;
}

// On the owning client: a notice (S: colour codes included; Kind: 0 for
// everyone, 1 for this player, 2 for this player while they wait to be
// switched, kept up for KeepSeconds or until ClientUnpinNotice).
simulated function ClientNotice(string S, byte Kind, optional int KeepSeconds)
{
    local PlayerController PC;

    PC = Level.GetLocalPlayerController();
    if (PC == None || PC.myHUD == None || S == "")
        return;
    if (PlaceNow() == 3)    // chat only (just picked: the server may not know yet)
    {
        KeepUp(PC, true);
        return;
    }
    if (Kind >= 2)
    {
        KeepText  = S;
        KeepUntil = Level.TimeSeconds + Max(KeepSeconds, 1);
        NextKeep  = Level.TimeSeconds + KeepInterval;
        KeepUp(PC, false);    // in the place of an older one
        return;
    }
    class'TeamBalanceNotice'.static.Setup(self);
    PC.myHUD.LocalizedMessage(class'TeamBalanceNotice', Kind, None, None, None,
        class'TeamBalanceNotice'.static.Padded(S));
}

// The switch is done or cancelled: the kept-up notice goes now.
simulated function ClientUnpinNotice()
{
    KeepUp(Level.GetLocalPlayerController(), true);
}

// The kept-up notice shown again in the same place with a fresh life (the
// HUD fades a notice over its whole life, so a long life alone would make it
// faint), or with almost none (bRemove: it goes). The HUD replaces the one
// it has: the class is "partially unique" for this call only.
simulated function KeepUp(PlayerController PC, bool bRemove)
{
    if (KeepText == "" || PC == None || PC.myHUD == None)
        return;
    class'TeamBalanceNotice'.static.Setup(self);
    class'TeamBalanceNotice'.default.bIsPartiallyUnique = true;
    class'TeamBalanceNotice'.default.bExpireNow = bRemove;
    PC.myHUD.LocalizedMessage(class'TeamBalanceNotice', 2, None, None, None,
        class'TeamBalanceNotice'.static.Padded(KeepText));
    class'TeamBalanceNotice'.default.bIsPartiallyUnique = false;
    class'TeamBalanceNotice'.default.bExpireNow = false;
    if (bRemove)
        KeepText = "";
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
// Then (V3): a notice kept up (KeepText) is shown again every KeepInterval,
// or taken down if the player has just picked chat only.
simulated event Tick(float DeltaTime)
{
    local PlayerController PC;

    if (KeepText != "" && Level.TimeSeconds >= NextKeep)
    {
        NextKeep = Level.TimeSeconds + KeepInterval;
        if (Level.TimeSeconds > KeepUntil)
            KeepText = "";    // left to fade out as usual
        else
            KeepUp(Level.GetLocalPlayerController(), PlaceNow() == 3);
    }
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
        "TeamBalanceTeams_V3.TeamBalanceTeamsView", PC.Player));
    if (View != None)
        View.Link = self;    // it tells the server where the notices go (ServerNoticePlace)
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
    NoticePlace=2
    NoticeBottomY=70
    NoticeSizes(0)=0
    NoticeSizes(1)=1
    NoticeSizes(2)=-1
    NoticeSizes(3)=0
    NoticeSeconds=6
    YouNoticeSeconds=6
}
