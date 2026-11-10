//=============================================================================
// TeamBalanceMessage  (package TeamBalanceMsg_V3)
// Client-side message for MutTeamBalance. Draws at the top of the screen in
// the same stack as the CTF notices ("You have the flag, return to base!"),
// so messages never overlap: each gets its own line, in arrival order.
//
// V2 (replaces TeamBalanceMsg_V1): the wording, the two font sizes and the
// two display times come from the server (TeamBalanceSettings), so admins can
// change them in WebAdmin without a new client package. Until the server's
// settings arrive, the built-in values below are used.
//
// V3 (replaces V2; this class is unchanged): adds TeamBalanceChat and
// TeamBalanceChatLine, so the mutator's chat lines stay on screen as long as
// the server says (ChatSeconds) instead of the game's 3 seconds.
//
// The mutator adds this package to the package map itself (AddToPackageMap).
// Every rebuild gives the package a new GUID and clients holding an old copy
// cannot join, so a changed build MUST be released under a new package name
// (TeamBalanceMsg_V4, ...) and the mutator's references updated.
//
// Placeholders in the text (any upper/lower case): %player% and %player2%
// are the players' names, %team% the team name. On screen the text is white
// and only the team name is in team colour. GetString (used by the server for
// the chat line and the log) returns the same text without colours. In the
// queued move and swap notices the names are in the colour of each player's
// current team.
//
// Switches (unchanged from V1)        Text index
//   0- 1  %player% will switch to Red/Blue    0
//   2- 3  %player% moved to Red/Blue          1
//   4- 5  %player% stays on Red/Blue          2
//   6     %player% and %player2% will swap    3
//   7     %player% and %player2% swapped      4
//   8-11  balanced / even / ON / OFF          5-8
//  12-13  new player %player% put on Red/Blue 13
//  20-27  "you" versions of 0-6, per team     9-12 (the player concerned)
//  28-29  you (a new player) were put on R/B  14
//  30-31  you are now on R/B, swapped with    15
//         new player %player2%
//=============================================================================
class TeamBalanceMessage extends LocalMessage;

var string Text[16];          // current wording (the server's, once received)
var string DefaultText[16];   // built-in wording, never changed
var int    PublicFontSize;    // font size for notices everyone sees
var int    YouFontSize;       // font size for "you" notices
var int    PublicSeconds;     // how long notices everyone sees stay on screen
var int    YouSeconds;        // how long "you" notices stay on screen
var string TeamNames[2];
var color  TeamColors[2], TextColor;

// The last "you will switch" notice this player got (client side), so
// TeamBalanceChat can show it again (kept up) or replace it (removed). The
// HUD replaces a notice of the same class and switch when the class is
// "partially unique"; that is switched on only for those calls.
var int    WaitSwitch;        // -1 = none
var PlayerReplicationInfo WaitPRI1, WaitPRI2;
var bool   bExpireNow;        // GetLifeTime: almost none (removing the notice)

static function int TextIndex(int Switch)
{
    if (Switch >= 0 && Switch <= 5)
        return Switch / 2;
    if (Switch >= 6 && Switch <= 11)
        return Switch - 3;
    if (Switch >= 12 && Switch <= 13)
        return 13;
    if (Switch >= 20 && Switch <= 27)
        return 9 + (Switch - 20) / 2;
    if (Switch >= 28 && Switch <= 31)
        return 14 + (Switch - 28) / 2;
    return -1;
}

// True for the notices to a player waiting to be switched ("You switch to
// Red at your next death", "You will swap to Blue with X"): TeamBalanceChat
// keeps them on screen until the switch.
static function bool IsWaitSwitch(int Switch)
{
    return (Switch >= 20 && Switch <= 21) || (Switch >= 26 && Switch <= 27);
}

// True for switches whose text names a team (even = Red, odd = Blue).
static function bool HasTeam(int Switch)
{
    return (Switch >= 0 && Switch <= 5) || (Switch >= 12 && Switch <= 13) || (Switch >= 20 && Switch <= 31);
}

// Called with the server's settings: on clients when they arrive, and on the
// server at map start (for the chat line and the log). An empty text keeps
// the built-in wording.
static function SetText(int i, string S)
{
    if (i < 0 || i >= ArrayCount(default.Text))
        return;
    if (S == "")
        S = default.DefaultText[i];
    default.Text[i] = S;
}

static function SetFontSizes(int PublicSize, int YouSize)
{
    default.PublicFontSize = PublicSize;
    default.YouFontSize    = YouSize;
}

static function SetLifetimes(int PublicSecs, int YouSecs)
{
    default.PublicSeconds = Max(PublicSecs, 1);
    default.YouSeconds    = Max(YouSecs, 1);
}

// How long a notice stays on screen (it fades out over that time).
static function float GetLifeTime(int Switch)
{
    if (default.bExpireNow)
        return 0.01;    // RefreshWait removing a notice
    if (Switch >= 20)
        return default.YouSeconds;
    return default.PublicSeconds;
}

// Replaces every Tag in S, ignoring upper/lower case.
static function string ReplaceTag(string S, string Tag, string With)
{
    local int i;
    local string Out;

    Tag = Caps(Tag);
    i = InStr(Caps(S), Tag);
    while (i >= 0)
    {
        Out = Out $ Left(S, i) $ With;
        S = Mid(S, i + Len(Tag));
        i = InStr(Caps(S), Tag);
    }
    return Out $ S;
}

// Plain text: chat line and server log.
static function string GetString(
    optional int Switch,
    optional PlayerReplicationInfo RelatedPRI_1,
    optional PlayerReplicationInfo RelatedPRI_2,
    optional Object OptionalObject
    )
{
    return BuildString(Switch, RelatedPRI_1, RelatedPRI_2, false);
}

static function string BuildString(int Switch, PlayerReplicationInfo P1, PlayerReplicationInfo P2, bool bColored)
{
    local string S, White;
    local int k;

    k = TextIndex(Switch);
    if (k < 0)
        return "";
    S = default.Text[k];
    if (bColored)
        White = class'GameInfo'.static.MakeColorCode(default.TextColor);
    // Team first and names last, so a name can't be mistaken for a placeholder.
    if (HasTeam(Switch))
    {
        if (bColored)
            S = ReplaceTag(S, "%team%", class'GameInfo'.static.MakeColorCode(default.TeamColors[Switch & 1])
                $ default.TeamNames[Switch & 1] $ White);
        else
            S = ReplaceTag(S, "%team%", default.TeamNames[Switch & 1]);
    }
    // A player who has just joined may not know the other player yet (their
    // details arrive a moment later): a placeholder must never show.
    if (P2 != None)
        S = ReplaceTag(S, "%player2%", NameText(P2, Switch, bColored, White));
    else
        S = ReplaceTag(S, "%player2%", "another player");
    if (P1 != None)
        S = ReplaceTag(S, "%player%", NameText(P1, Switch, bColored, White));
    else
        S = ReplaceTag(S, "%player%", "a player");
    return S;
}

// A player's name for the text. In queued move and swap notices it is shown
// in the colour of the team the player is on now, so it's clear who goes
// which way. Not after a move: the team is changing, and a client could
// still have the old one for a moment.
// White after each name: a name may carry its own colour codes.
static function string NameText(PlayerReplicationInfo PRI, int Switch, bool bColored, string White)
{
    if (bColored && (Switch == 0 || Switch == 1 || Switch == 6 || (Switch >= 20 && Switch <= 21) || (Switch >= 26 && Switch <= 27))
        && PRI.Team != None && PRI.Team.TeamIndex < 2)
        return class'GameInfo'.static.MakeColorCode(default.TeamColors[PRI.Team.TeamIndex]) $ PRI.PlayerName $ White;
    return PRI.PlayerName $ White;
}

// On screen: hand the HUD the coloured text instead of GetString's plain one.
static function ClientReceive(
    PlayerController P,
    optional int Switch,
    optional PlayerReplicationInfo RelatedPRI_1,
    optional PlayerReplicationInfo RelatedPRI_2,
    optional Object OptionalObject
    )
{
    local string S;

    if (IsWaitSwitch(Switch))
    {
        default.WaitSwitch = Switch;
        default.WaitPRI1   = RelatedPRI_1;
        default.WaitPRI2   = RelatedPRI_2;
    }
    S = BuildString(Switch, RelatedPRI_1, RelatedPRI_2, true);
    if (P.myHUD != None)
        P.myHUD.LocalizedMessage(default.Class, Switch, RelatedPRI_1, RelatedPRI_2, OptionalObject, S);
    if (P.DemoViewer != None)
        P.DemoViewer.myHUD.LocalizedMessage(default.Class, Switch, RelatedPRI_1, RelatedPRI_2, OptionalObject, S);
}

// Shows the last "you will switch" notice again in the same place, with a
// fresh life (so it doesn't fade while kept up), or with almost none
// (bRemove: it disappears).
static function RefreshWait(PlayerController P, bool bRemove)
{
    local int Sw;    // not "Switch": a statement can't start with that keyword

    Sw = default.WaitSwitch;
    if (Sw < 0 || P == None || P.myHUD == None)
        return;
    default.bIsPartiallyUnique = true;    // replace the old one instead of adding a line
    default.bExpireNow = bRemove;
    P.myHUD.LocalizedMessage(default.Class, Sw, default.WaitPRI1, default.WaitPRI2, None,
        BuildString(Sw, default.WaitPRI1, default.WaitPRI2, true));
    default.bIsPartiallyUnique = false;
    default.bExpireNow = false;
    if (bRemove)
        default.WaitSwitch = -1;
}

static function color GetColor(
    optional int Switch,
    optional PlayerReplicationInfo RelatedPRI_1,
    optional PlayerReplicationInfo RelatedPRI_2
    )
{
    return default.TextColor;
}

// Higher = bigger. At 1600 px wide or more: 2 = 37 pt, 1 = 29 pt (the CTF
// flag alerts), 0 = 24 pt, -1 = 21 pt, -2 = 17 pt; one step smaller on
// narrower screens. The player's own HUD message size is added on top.
static function int GetFontSize(int Switch, PlayerReplicationInfo RelatedPRI1, PlayerReplicationInfo RelatedPRI2, PlayerReplicationInfo LocalPlayer)
{
    if (Switch >= 20)
        return default.YouFontSize;
    return default.PublicFontSize;
}

defaultproperties
{
    DefaultText(0)="%player% switches to %team% at next death"
    DefaultText(1)="%player% moved to %team%"
    DefaultText(2)="%player% stays on %team%"
    DefaultText(3)="%player% and %player2% will swap teams"
    DefaultText(4)="%player% and %player2% swapped teams"
    DefaultText(5)="Teams balanced"
    DefaultText(6)="Teams are even"
    DefaultText(7)="Team balancing ON"
    DefaultText(8)="Team balancing OFF"
    DefaultText(9)="You switch to %team% at your next death"
    DefaultText(10)="You are now on %team%"
    DefaultText(11)="Switch cancelled - you stay on %team%"
    DefaultText(12)="You will swap to %team% with %player2%"
    DefaultText(13)="New player %player% put on %team%"
    DefaultText(14)="You were put on %team% to balance the teams"
    DefaultText(15)="You are now on %team% - swapped with new player %player2%"
    Text(0)="%player% switches to %team% at next death"
    Text(1)="%player% moved to %team%"
    Text(2)="%player% stays on %team%"
    Text(3)="%player% and %player2% will swap teams"
    Text(4)="%player% and %player2% swapped teams"
    Text(5)="Teams balanced"
    Text(6)="Teams are even"
    Text(7)="Team balancing ON"
    Text(8)="Team balancing OFF"
    Text(9)="You switch to %team% at your next death"
    Text(10)="You are now on %team%"
    Text(11)="Switch cancelled - you stay on %team%"
    Text(12)="You will swap to %team% with %player2%"
    Text(13)="New player %player% put on %team%"
    Text(14)="You were put on %team% to balance the teams"
    Text(15)="You are now on %team% - swapped with new player %player2%"
    PublicFontSize=0
    YouFontSize=1
    PublicSeconds=6
    YouSeconds=6
    TeamNames(0)="Red"
    TeamNames(1)="Blue"

    TeamColors(0)=(R=255,G=64,B=64,A=255)
    TeamColors(1)=(R=80,G=140,B=255,A=255)
    TextColor=(R=255,G=255,B=255,A=255)

    WaitSwitch=-1
    bIsSpecial=True
    bIsConsoleMessage=False
    bFadeMessage=True
    Lifetime=6
    DrawColor=(R=255,G=255,B=255,A=255)
    StackMode=SM_Down
    PosY=0.100000
    FontSize=0
}
