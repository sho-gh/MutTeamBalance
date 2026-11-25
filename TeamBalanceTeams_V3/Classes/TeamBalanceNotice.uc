//=============================================================================
// TeamBalanceNotice  (package TeamBalanceTeams_V3)
// Every notice of the balancer on screen, once the player's link is there
// (before that, and on servers without the team display, TeamBalanceMsg_V3
// draws them at the top, as before). The server sends each one ready, colour
// codes included, through the player's link (TeamBalanceTeams.ClientNotice),
// and the link hands it to the HUD with this class.
//
// Where: the player's own choice in the settings window (TeamBalanceMenu,
// saved as TeamBalanceDisplaySettings.NoticePlace), else the server's
// (NoticePlace); with "chat only" none reach this class (the link drops
// them). At the top they stack with the game's own notices (the flag
// messages), as TeamBalanceMsg_V3's did; lower down (BottomY: the player's
// 70, 75 or 80%, else the server's) they have a stack of their own, a size
// smaller (the server's sizes), so players never take them for the game's
// events. While the team window shows, they start just below it (WindowBottom,
// from TeamBalanceTeamsView): it reaches 78% down and would cover them. The
// HUD places a notice when it arrives. Either way the logo goes before each
// line (RenderComplexMessage).
//
// Switch: 0 a notice for everyone, 1 one for this player ("You ..."), 2 the
// same while they wait to be switched (kept up: the link shows it again
// every half second until the switch, KeepUp).
// V2 had this class for the join and leave notices only, sized and timed
// from TeamBalanceMsg_V3.
//=============================================================================
class TeamBalanceNotice extends LocalMessage;

const STY_Alpha = 5;        // Actor.ERenderStyle.STY_Alpha
const TopY      = 0.10;     // at the top: the game's own notices' place (CTFMessage), as TeamBalanceMsg_V3's
const Pad       = "      "; // room for the logo before the text (RenderComplexMessage)
const WindowGap = 0.025;    // lower down while the team window shows: the first notice's middle this far under its bottom

var bool    bBottom;        // lower down (Setup), else at the top
var float   BottomY;        // ...there, as a part of the screen height (the player's, else the server's)
var float   WindowBottom;   // the team window's bottom this frame, as a part of the screen height (0 = not showing; TeamBalanceTeamsView)
var int     TopSize, TopYouSize, BottomSize, BottomYouSize;    // font sizes (the server's): for everyone, for this player
var int     Seconds, YouSeconds;    // ...how long they stay up
var bool    bExpireNow;     // GetLifeTime: almost none (removing a kept-up notice)
var Texture LogoTex;        // Logo: its left half

// The server's place, sizes and times (from the link), and the player's own
// place if they picked one. Before each notice, and when the settings change.
static function Setup(TeamBalanceTeams L)
{
    if (L == None)
        return;
    default.bBottom       = (L.PlaceNow() == 2);
    default.BottomY       = FClamp(L.BottomNow() / 100.0, 0.3, 0.95);
    default.TopSize       = L.NoticeSizes[0];
    default.TopYouSize    = L.NoticeSizes[1];
    default.BottomSize    = L.NoticeSizes[2];
    default.BottomYouSize = L.NoticeSizes[3];
    default.Seconds       = Max(L.NoticeSeconds, 1);
    default.YouSeconds    = Max(L.YouNoticeSeconds, 1);
}

// The notice as the HUD keeps it: room for the logo first.
static function string Padded(string S)
{
    return Pad $ S;
}

static function GetPos(int Switch, out EDrawPivot OutDrawPivot, out EStackMode OutStackMode, out float OutPosX, out float OutPosY)
{
    OutDrawPivot = DP_MiddleMiddle;
    OutStackMode = SM_Down;
    OutPosX = 0.5;
    if (default.bBottom)
        OutPosY = FMax(default.BottomY, default.WindowBottom + WindowGap);
    else
        OutPosY = TopY;
}

// Higher = bigger, as TeamBalanceMsg_V3's (1 = 29 pt at 1600 pixels wide or
// more, the flag messages; 0 = 24 pt; -1 = 21 pt); the player's own HUD
// message size is added on top.
static function int GetFontSize(int Switch, PlayerReplicationInfo RelatedPRI1, PlayerReplicationInfo RelatedPRI2, PlayerReplicationInfo LocalPlayer)
{
    if (default.bBottom && Switch >= 1)
        return default.BottomYouSize;
    if (default.bBottom)
        return default.BottomSize;
    if (Switch >= 1)
        return default.TopYouSize;
    return default.TopSize;
}

static function float GetLifeTime(int Switch)
{
    if (default.bExpireNow)
        return 0.01;
    if (Switch >= 1)
        return default.YouSeconds;
    return default.Seconds;
}

// The logo in the room before the text, as faded as the text, then the
// text itself (colour codes and all) as the HUD would draw it.
static function RenderComplexMessage(Canvas C, out float XL, out float YL, optional string MessageString,
    optional int Switch, optional PlayerReplicationInfo RelatedPRI_1, optional PlayerReplicationInfo RelatedPRI_2,
    optional Object OptionalObject)
{
    local float X, Y, PadW, PadH, S;
    local color Col;
    local byte OldStyle;

    X = C.CurX;
    Y = C.CurY;
    C.TextSize(Pad, PadW, PadH);
    S = FMin(YL * 0.9, PadW * 0.8);
    if (default.LogoTex != None && S > 0)
    {
        Col = C.DrawColor;
        OldStyle = C.Style;
        C.Style = STY_Alpha;
        C.DrawColor.R = 255;
        C.DrawColor.G = 255;
        C.DrawColor.B = 255;
        C.SetPos(X + (PadW - S) * 0.5, Y + (YL - S) * 0.5);
        C.DrawTile(default.LogoTex, S, S, 0, 0, 128, 128);
        C.DrawColor = Col;
        C.Style = OldStyle;
    }
    C.SetPos(X, Y);
    C.DrawTextClipped(MessageString, false);
}

defaultproperties
{
    bComplexString=True
    bIsSpecial=True
    bIsConsoleMessage=False
    bFadeMessage=True
    Lifetime=6
    DrawColor=(R=255,G=255,B=255,A=255)
    DrawPivot=DP_MiddleMiddle
    StackMode=SM_Down
    PosY=0.100000
    FontSize=0
    bBottom=True
    BottomY=0.70
    TopSize=0
    TopYouSize=1
    BottomSize=-1
    BottomYouSize=0
    Seconds=6
    YouSeconds=6
    LogoTex=Texture'TeamBalanceTeams_V3.Logo'
}
