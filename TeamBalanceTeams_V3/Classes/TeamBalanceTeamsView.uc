//=============================================================================
// TeamBalanceTeamsView  (package TeamBalanceTeams_V3)
// Draws the team display of its TeamBalanceTeams (Link): Red on the left,
// Blue on the right, names in alphabetical order (not by rating: ratings are
// private), "Ready?" in grey that turns into "Ready" in green once a player has
// clicked Ready, a
// country flag (from the server's country table; the UT2004 logo for no
// known country and bots; only while the server sends bFlags), a note
// for players who were moved or asked to switch, the time left, and this
// player's own line at the bottom. A dark box with a thin white frame, a
// faint team tint behind each column, team-coloured lines under the team
// names, a divider between the columns and above the bottom lines, text with
// a dark shadow, and the mutator's version in the lower right corner. It
// shows at once (no fade-in).
//
// While the teams show, the player's AltFire key (a right-click by default)
// asks to switch (Link.ServerRequest). It is taken here, before the game
// sees it: on the waiting screen the game counts AltFire as Ready, like Fire
// (PlayerWaiting.AltFire). Fire stays the game's Ready. Both keys are read
// from the player's own settings (ReadKeys) and shown in the lines: the
// server writes "[AltFire]", and this puts the player's key there.
//
// During the match it shows on request: !teams in chat (the server raises
// Link.Peeks), or a key bound to TeamsDisplay (this class's exec function;
// "mutate teamsdisplay" also works), with the match timeline up to now under
// a "Match Timeline" title. The same again closes it, and it closes by itself
// after Link.PeekSeconds, or at the player's first shot (Fire or AltFire),
// unless the player presses K while it counts down: then it stays up
// (bHeld) until K, the key or !teams closes it. Before the match the teams
// show (the countdown, Ready and the switch lines are there) until the player
// hides them after Ready (see V3 below): the same brings them back, else it
// does nothing; the "Match Timeline Section" is there, as big as the timeline,
// with its legend.
// Spectating during the match, the spectator view instead (off until the
// player turns it on: !teams or the key shows or hides it, bSpecHidden,
// saved): the teams in the top
// corners by score, with score, kills and deaths, and the timeline along the
// bottom, above the game's spectator bar. Each player's rewards (Link.Rewards:
// sprees, multi-kills, First Blood, Head Hunter; a Hat Trick from their
// captures) show after their name in every view, fitted to the row: the
// lowest left out first, with "+N" for how many (RewardBadges).
//
// V2 (TeamBalance 1.2.0): only the local player's own link adds a view
// (TeamBalanceTeams.Tick). A spectator's client also gets the link of the
// player being watched, and V1 drew a second, out-of-date view from it under
// the spectator's own. And the rewards are fitted to the room they have, the
// packet loss goes before the ping (DrawPing), every 3 captures are a Hat
// Trick ("HTx2", CapFlags), and the window picks its fonts by the screen's
// height (FitSize: 1080p a size smaller, 4K bigger). The player can turn
// the reminders of !teams off (bNoReminders, the settings window): the line
// "!teams displays this window during the match." before the match, and
// the server's spectator hint (told with ServerSpecView).
// The player can also leave out the "Match Timeline Section" before the
// match (bNoLegend, "Hide icon legend at match start").
// The country flags are a little bigger (0.72 of the line high, V1 0.62).
// The "Now viewing" tab adds the player's country ("Faraleth [IS]").
//
// V3 (TeamBalance 1.3.0): before the match, once the player is ready,
// another left-click (their Fire key) hides the teams until the match starts
// (bReadyHidden; the ready line says so: "[Left-Click] to hide the teams.").
// Hidden, the AltFire key no longer asks to switch; !teams or the key brings
// the teams back as they were. The balancer's notices all come through the
// link now (TeamBalanceTeams.ClientNotice, TeamBalanceNotice), at the top or
// lower down as the player picks in the settings window (NoticePlace), or
// none on screen (chat only); the view tells the server which.
// Pinned (!teams pin, Link.Pins; or a key bound to "TeamsDisplay pin"), the
// teams stay up, but only while the player is dead or spectating, so they
// never cover the screen in a fight. The same again, or !teams, unpins them.
// The pin is saved in the player's User.ini (bPinned, in
// TeamBalanceDisplaySettings: later versions keep it), so it holds for the
// next maps and on other servers until unpinned; a gold pin after the
// player's own name shows it. Each pin and
// unpin is reported to the server (Link.ServerPinned), which says in chat
// "Team display pinning is on." / "... is off.".
//
// When the match ends the teams open by themselves until the next map
// ("Final teams for ...", the result instead of the time), unless the player
// closes them (right-click - the AltFire key -, !teams or the key; !teams or
// the key reopens them). A scoreboard covers them (UTComp shows its own at
// once), unless the player chose the final teams instead (bEndTeams): then
// the scoreboard stays away until the player's scoreboard key (F1) asks for
// it. A screenshot of the final teams (bEndShot) is taken a moment after the
// end, with the scoreboard out of the way for those few frames and the teams
// drawn by the HUD then (EndShot, HudPostRender). UTComp's own screenshot of
// its scoreboard comes first: until it is taken the scoreboard stays
// (UTCompWatch).
//
// The player's settings (pin, spectator view, text shadows, the final teams
// and the screenshot, and the keys) are in a small window,
// TeamBalanceMenu: "TeamsDisplay menu", !teams menu or "mutate tbmenu".
//
// Added to the player's screen by the link, for the whole map. It removes
// itself when the link goes or the map changes, and keeps no pointer to a
// player from one frame to the next, so it never points into an old level.
//=============================================================================
class TeamBalanceTeamsView extends Interaction;

// All country flags and the UT2004 logo in one picture (Tools\BuildFlagAtlas.ps1;
// which is where: TeamBalanceFlags). An interface texture: no mipmaps, and
// never made coarser by the player's texture detail setting.
#exec TEXTURE IMPORT NAME=FlagAtlas FILE=Textures\FlagAtlas.tga MIPS=OFF LODSET=5
// The mutator's logo, top left of the display (Tools\BuildLogo.ps1). Mipmaps:
// it is drawn smaller than its 128x128.
#exec TEXTURE IMPORT NAME=Logo FILE=Textures\Logo.tga MIPS=ON LODSET=5
// The timeline's flags (Tools\BuildLogo.ps1; DrawIcon), drawn small too.
#exec TEXTURE IMPORT NAME=Icons FILE=Textures\Icons.tga MIPS=ON LODSET=5
// The timeline's dashed and dotted lines, repeated along them (DashLine).
#exec TEXTURE IMPORT NAME=Dashes FILE=Textures\Dashes.tga MIPS=OFF LODSET=5

const STY_Alpha   = 5;      // Actor.ERenderStyle.STY_Alpha
const TopY        = 0.20;   // panel top, as a part of the screen height: below the top notices (from 0.10)
const BottomY     = 0.78;   // ...and its lowest bottom: the game's "Press Fire!" line is at 0.83
const WinMaxSize  = 2;      // ...its biggest fonts (PostRender's Size), where the screen has room
const WinBaseSize = -1;     // ...its fonts up to this size always (Eurostile 14 names at 1600 pixels wide and more)
const WinMaxRowH  = 0.024;  // ...bigger ones only while a row is at most this part of the screen height: Eurostile 17 names at 1440p (as before), 14 at 1080p, 24 at 4K
const WarnSeconds = 10;     // the time left turns yellow from here
const ReadyHideDelay = 0.5; // ...a left-click hides the teams once the player has been ready this long (KeyEvent)
const OpenSeconds = 12;     // during the match, the teams close by themselves after this, until the server's Link.PeekSeconds arrives
const ChartRows   = 4.2;    // the strength chart's height, in event rows (0.9 of a row each)
const TimeRows    = 0.55;   // the rows for the capture times, above Red's flags and below Blue's, in rows
const StripRows   = 7.5;    // the timeline's height in rows: two time rows, event rows and chart 0.9 x (ChartRows + 2), the clock
const NormalRows  = 8;      // the timeline keeps the size it has with this many players a team: more make only the names smaller
const SpecShadowRows = 8;   // the spectator view: text shadows up to this many players a team; more (smaller names, many rows): none, as they cost frame rate
const MinLiveSpan = 120;    // during the match the timeline runs to now, but spans at least this many seconds
const LegendRowH  = 1.0;    // before the match, a legend cell's height, in rows
const LegendRaise = 0.3;    // ...the room the section has to spare: this much of it above the title, the rest under the legend
const LegendItems = 19;     // ...the legend's items (LegendText)
const LegendRows  = 5;      // ...in rows of 4
const LegendScale = 0.85;   // ...their texts: this much of the small font
const SpecTopY    = 0.08;   // spectator view: the team panels' top, as a part of the screen height
const SpecMaxSize = 3;      // ...its biggest fonts (as PostRender's Size), where the screen has room
const SpecBaseSize = -1;    // ...the panels' fonts up to this size always (Eurostile 14 names at 1600 pixels wide and more)
const SpecMaxRowH = 0.0185; // ...bigger ones only while a row is at most this part of the screen height (about 1/54: 4K)
const SpecStripMaxH = 0.22; // ...the timeline strip's height at most, the same way
const SpecChatMin = 8;      // ...the chat lines it keeps room for under Red's panel (else the fonts get smaller)
const SpecChatLines = 20;   // ...the chat lines it shows at most (the HUD keeps 8 at most)
const VersusLogoScale = 0.24;   // ...the logo in the "VS" spot: its size (the game's VS: 0.4 of a 73 x 31 picture), about the team score discs
const VersusLogoOffsetY = 21;   // ...and its top, in the game's units (scaled like the size), centred on the discs
const SpecChatExtra = 3.0;  // ...each for this many seconds longer than in the game
const KindEvent   = 0;      // ...its groups, from the top (ChatKind): kills and other events,
const KindTB      = 1;      // ...the mutator's own lines ("[TB] ..."),
const KindTalk    = 2;      // ...and the talk, at the bottom
const SpecTalkBack = 6.0;   // ...and the talk it kept, given back to the HUD when it hides, this many seconds more at most (the game's for talk; also the least it keeps talk)
const RewardScale = 0.85;   // the rewards' short names after a name: this much of the small font
const HatTrickCaps = 3;     // captures for a Hat Trick, as the game's own award
const SpecPanelW  = 0.27;   // ...each team panel's width, as a part of the screen width (at most a 16:9 screen's)
const SpecMargin  = 0.01;   // ...the panels' distance from the screen's sides
const CapTimeScale = 0.75;  // the green capture times: this much of the smallest font
const EventRun    = 2;      // joins (or leaves) in a run, each within an icon of the one before, from which they show as one icon and "x5"
const VersionScale = 0.7;   // the version in the corner: this much of the smallest font
const ShotDelay   = 2.0;    // the screenshot of the final teams: this many seconds after the end at the soonest,
const ShotWait    = 8.0;    // ...waiting for the final timeline (Link.TLDuration) this long at most,
const ShotGiveUp  = 30.0;   // ...and for a menu to close this long (then none)
const ShotFrames  = 3;      // ...the frames after the "shot" command that are still kept free of the scoreboard
const UTCompWait  = 1.0;    // UTComp's own screenshot of its scoreboard (0.5 s into its GameEnded state): waited for this long into the state at most (it's off: none comes),
const UTCompStateWait = 3.0;    // ...and for the state this long after the end
const MenuClass   = "TeamBalanceTeams_V3.TeamBalanceMenu";    // the settings window
const TLChars     = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";

var TeamBalanceTeams Link;
var array<PlayerReplicationInfo> Team0, Team1;   // this frame's teams, by name
var bool        bKeysRead;      // the player's keys looked up (ReadKeys)
var string      FireKey;        // the Fire key as shown: "Left-Click", "Right-Click", or the game's key name
var string      AltFireKey;     // ...the AltFire key
var array<byte> AltFireKeys;    // every key bound to AltFire
var array<byte> FireKeys;       // ...and to Fire
var string      ToggleKey;      // a key bound to TeamsDisplay ("" = none)
var string      PinKey;         // ...to "TeamsDisplay pin"
var bool        bPinned;        // the teams stay up while this player is dead or spectating; kept in the player's User.ini (SaveSettings), so it holds from map to map and server to server
var bool        bSpecHidden;    // spectating during the match: the spectator view is off (!teams), kept the same way
var bool        bSpecSent;      // the server has been told bSpecHidden and bNoReminders (Link.ServerSpecView)...
var bool        bSpecSentHidden; // ...as this
var bool        bSentNoReminders; // ...and this
var byte        SentPlace;      // the notices' place last told to the server (Link.ServerNoticePlace; 0: not yet)
var bool        bNoReminders;   // no reminders of !teams (the server's spectator hint, the line before the match), kept the same way
var bool        bNoLegend;      // before the match, no "Match Timeline Section" (the icon legend), kept the same way
var bool        bNoShadows;     // ...text without its shadow (TeamsDisplay shadows, the settings window)
var bool        bEndTeams;      // ...when the match ends, the final teams instead of the scoreboard
var bool        bEndShot;       // ...and a screenshot of them
var TeamBalanceDisplaySettings Settings;    // ...where they are saved (Initialized, SaveSettings; the settings window too)
var array<byte> ScoreKeys;      // every key bound to ShowScores (F1): after the match, it brings the scoreboard back (bEndTeams)
var bool        bScoresAsked;   // ...and since the match ended, the player has pressed one
var bool        bEndSeen;       // the match end has been seen (EndWatch),
var float       EndSeenAt;      // ...then (game time)
var byte        ShotStep;       // the screenshot (EndShot): 0 none, 1 waiting, 2 until a frame with the teams drawn (the command), 3 the frames after it, 9 done
var int         ShotFrame;      // ...frames waiting for it (2), then since the command (3)
var bool        bShotScores;    // ...the scoreboard was up before it (put back after)
var string      ShotName;       // ...its file name, without ".png"
var bool        bShotByHud;     // ...meanwhile the HUD draws the teams (HudPostRender), not PostRender
var bool        bHudDrew;       // ...and it has this frame (OldHudPostRender: the HUD's own OnPostRender, put back after)
var byte        UTCompStep;     // UTComp's own screenshot (UTCompWatch): 0 not looked yet, 1 waiting for it, 2 the frames after it, 9 past (or no UTComp)
var string      UTCompShots;    // ...its count (ScreenshotsTaken) when the match ended
var float       EndStateAt;     // ...when this player went into the GameEnded state (0: not yet)
var int         UTCompFrame;    // ...frames since it was taken
var bool        bChatTaken;     // the spectator view draws the chat itself, the HUD's out of sight (TakeChat)
var float       ChatPosY;       // ...where the HUD had its typing prompt (HUD.ConsoleMessagePosY)
var int         ListsReadAt;    // Link.Received when ReadLists last looked at the lists (-1: never)
var int         TLReadAt;       // ...and when DrawTimeline did
var bool        bLifted;        // ...and the killing-spree and First Blood messages show above it (LiftMessages)
var float       SpreePosY;      // ...where the game has them (their classes' PosY)
var float       BloodPosY;
var bool        bVersusSet;     // ...and the logo stands for the game's "VS" (ShowVersusLogo)
var HudBase.SpriteWidget SavedVersus;    // ...the game's own symbol, to put back
var array<string> ChatText;     // the spectator view's chat, oldest first (SpecChatLines at most),
var array<color>  ChatColor;    // ...each line's colour
var array<float>  ChatLife;     // ...the game time it goes in the HUD (MessageLife; here SpecChatExtra later), or talk here (Link.TalkSeconds)
var array<byte>   ChatKind;     // ...and its group (ChatKindOf): KindTalk (it stays longest), KindTB or KindEvent
var bool        bHeld;          // during the match: kept open with K (KeyEvent) until closed
var bool        bTimerOnScreen; // this frame: open during the match and counting down to close (Fire closes it, K holds it)
var bool        bHeldOnScreen;  // this frame: open during the match, held with K (K closes it)
var bool        bKDown;         // the K press that held it was taken: so is its release
var bool        bEndClosed;     // the match is over and this player closed the teams
var float       OpenUntil;      // during the match: open until then (game time)
var bool        bPeeksSeen;     // LastPeeks is set
var int         LastPeeks;      // Link.Peeks last seen
var int         LastPins;       // Link.Pins last seen
var float       ReadySince;     // before the match: this player has been ready since then (game time; 0: not ready)
var bool        bReadyHidden;   // ...and hid the teams with another left-click (the Fire key) until the match starts (!teams brings them back)
var float       Edge;           // this frame: line width and shadow offset in pixels
var bool        bSolidBack;     // ...drawing on a box the game doesn't show through (the spectator view's strip and tab, the window with the timeline): text without its shadow, which wouldn't show there (ShadowText)
var bool        bCrowded;       // ...the spectator view with more than SpecShadowRows players a team: text without its shadow too (ShadowText)
var Texture     White;          // this frame: the plain texture for boxes and lines
var Texture     FlagTex;        // FlagAtlas
var Texture     LogoTex;        // Logo
var Texture     IconTex;        // Icons
var Texture     DashTex;        // Dashes
var array<float> TimeL, TimeR;  // this frame: the times on the timeline (EventTime), left and right
var array<byte>  TimeRow;       // ...and their row (0 above Red's flags, 1 below Blue's)
var array<float> RowX, RowW;    // this frame: a timeline row's icons (AddRowIcon): where, how wide,
var array<int>   RowKind;       // ...which (0 capture, 1 move, 2 own switch, 3 join, 4 leave),
var array<int>   RowT, RowN;    // ...when, and how many (a run of joins or leaves)
var float       RateColW;       // this frame: the rating column at the rows' end (ColumnWidths)
var array<string> Key0, Key1;   // this frame: Team0's and Team1's names in capitals (sorting)
// The window's font sizes, worked out when what they depend on changes (PostRender)
var float       LayClipX, LayClipY;
var int         LayRows, LayLines, LaySize, LaySSize;
var bool        bLayStrip, bLayShow, bLayLegend, bLayNoLegend;
var float       LayH;
// ...the legend's mark slot and column widths for row height LegYL (DrawLegend)
var float       LegYL, LegMW, LegColW[4];
// ...and the spectator view's (DrawSpectatorView; again at least every second, for new names),
// with their fonts and heights
var float       SpecLayClipX, SpecLayClipY, SpecLayTime;
var int         SpecLayRows, SpecLaySize, SpecLaySSize;
var Font        SpecHeadFont, SpecRowFont, SpecSmallFont, SpecSRowFont, SpecSSmallFont, SpecSTinyFont;
var float       SpecHeadYL, SpecYL, SpecSYL, SpecPH, SpecStripHt;
var Font        PlainTitleFont;    // the strip's title font (PlainFont)...
var float       PlainTitleFor;     // ...and the line height it was picked for
// Drawings kept as lists of tiles and texts (TeamBalanceDrawList), drawn
// again as they are while what they were drawn from is the same: the
// timeline (it changes with an event, its clock every 2 s) and the spectator
// view's panels (with a kill, a capture, a join ...)
var TeamBalanceDrawList Keep;   // the one being drawn now: Box, ShadowText, Tile ... add to it (None: none)
var TeamBalanceDrawList TLDrawing, PanelDrawing, LegDrawing;    // ...and the legend before the match (DrawLegend)
struct TLSource                 // what the timeline was drawn from (DrawTimeline)
{
    var float X, Y, W, YL, H, Edge;
    var Font  F;
    var int   Lists, Now, Duration, Even, Tol, Overtime, PeakTime, Gap;
    var bool  bTimeUp, bShadows;
};
var TLSource    TLDrawnFrom;
var int         ListsRead;      // raised each time ReadStrength or ReadEvents reads changed lists
struct PanelSource              // ...and the panels (DrawSpecPanels), with their rows:
{
    var float ClipX, PW, Top, PH, YL, HeadYL, Pad, Edge, Score0, Score1;
    var Font  HeadF, RowF, SmallF;
    var int   Infos, Watched, N0, N1;
    var bool  bFlags, bShadows;
};
var PanelSource   PanelDrawnFrom;
struct LegendSource             // ...and the legend (DrawLegend)
{
    var float X, Y, W, YL, Edge;
    var Font  RowF, SmallF, TinyF;
    var bool  bShadows;
};
var LegendSource  LegDrawnFrom;
var array<int>    PanelID;      // ...each row's PlayerID (no player pointers kept between frames),
var array<float>  PanelScore;   // ...score,
var array<float>  PanelDeaths;  // ...deaths
var array<string> PanelName;    // ...and name
var int           InfoReads;    // raised each time ReadLists reads changed lists
// The server's lists as a table by player (ReadLists)
var string      ListSrc[9];     // the lists it was read from
var array<int>    InfoID;       // PlayerIDs in any of them
var array<string> InfoCountry;  // ...country code (Countries)
var array<int>    InfoCell;     // ...and its flag's cell in the atlas (TeamBalanceFlags)
var array<int>    InfoSortID, InfoSortE;    // ...the IDs in order and their places (InfoFind)
var array<string> InfoRating;   // ...rating as shown (Ratings)
var array<string> InfoRewards;  // ...reward counts (Rewards)
var array<int>    InfoCaps;     // ...captures (CapCounts)
var array<int>    InfoKills;    // ...enemy kills (KillCounts)
var array<byte>   InfoMarks;    // ...1 moved, 2 asked to switch, 4 switched, 8 voted balancing off
var array<byte>   InfoRewardN;  // ...the 15 reward counts as numbers, 15 for each (RewardBadges)
var array<byte>   InfoRewardAny;    // ...1 = any of them (RewardBadges)
var byte         RewKeep[13];   // RewardBadges, one row at a time: the sprees and multi-kills it shows (1)...
var float        RewLabelW[13]; // ...and each one's label width
// The timeline's gap line as numbers (ReadStrength)
var string      StrSrc;         // Link.TLStrength as last read
var array<int>  StrT, StrV;     // ...each change's second and gap (half points, + Red stronger)
var array<byte> StrOK;          // ...1 = a gap, 0 = nobody to compare
// ...and its events and team sizes (ReadEvents)
var string      EvSrc[6];       // the lists as last read: off / on, joins, leaves, captures, moves, own switches
var int         EvFirst[6], EvCount[6];    // ...each list's events in EvT / EvTeam
var array<int>  EvT;            // ...an event's second
var array<string> EvTeam;       // ...and its team or kind
var string      SzSrc;          // Link.TLSizes as last read
var array<int>  SzT, SzA, SzB;  // ...the changes: second, Red's size, Blue's
// The lines DrawWords had lately, in parts (HintParts), so each is taken
// apart once, not every frame
var array<string> HintKey;      // the lines
var array<int>    HintFirst;    // ...where their parts start in HintPart / HintCol
var array<int>    HintCount;    // ...and how many
var array<string> HintPart;
var array<byte>   HintCol;
// TeamsDisplay perf: frames by what they showed, in the game's log (PerfDone)
var bool        bPerf;
var float       PerfStart, PerfLast;
var int         PerfN[5];       // ...frames: hidden, before / during / after the match, spectator view
var float       PerfT[5];       // ...and their time

// The HUD's own OnPostRender while the screenshot has it draw the teams
// (HudDraws), called first and put back after.
delegate OldHudPostRender(HUD Sender, Canvas C);

// Console command and key binding: bind F6 TeamsDisplay
// (bind F7 "TeamsDisplay pin": pinned, see Pin; "TeamsDisplay menu": the
// settings window; "TeamsDisplay perf": the frame rate by view in the game's
// log every 5 seconds, on or off; "TeamsDisplay shadows": the text without
// its shadow, or with it again, saved)
exec function TeamsDisplay(optional string Mode)
{
    local int i;

    if (Mode ~= "pin")
        Pin();
    else if (Mode ~= "menu")
    {
        if (ViewportOwner != None && ViewportOwner.Actor != None)
            ViewportOwner.Actor.ClientOpenMenu(MenuClass);
    }
    else if (Mode ~= "shadows")
    {
        bNoShadows = !bNoShadows;
        SaveSettings();
        if (ViewportOwner != None && ViewportOwner.Actor != None)
            ViewportOwner.Actor.ClientMessage("Team display text shadows " $ Eval(bNoShadows, "off.", "on."));
    }
    else if (Mode ~= "perf")
    {
        bPerf = !bPerf;
        for (i = 0; i < 5; i++)
        {
            PerfN[i] = 0;
            PerfT[i] = 0;
        }
        if (ViewportOwner != None && ViewportOwner.Actor != None)
        {
            PerfStart = ViewportOwner.Actor.Level.TimeSeconds;
            PerfLast = PerfStart;
            ViewportOwner.Actor.ClientMessage("Team display timing " $ Eval(bPerf, "on (in the log every 5 seconds).", "off."));
        }
    }
    else
        Toggle();
}

// During the match: open for Link.PeekSeconds, or close. Before it the teams
// stay up; hidden after Ready, they come back (and the AltFire key asks to
// switch again). Held (K): close. Pinned: unpin (and close). After it: close, or
// open again. Spectating during the match: the spectator view off or on.
function Toggle()
{
    if (Link == None || ViewportOwner == None || ViewportOwner.Actor == None)
        return;
    if (Link.bShow && bReadyHidden)
    {
        bReadyHidden = false;
        ReadySince = ViewportOwner.Actor.Level.TimeSeconds;    // a left-click hides them again, not at once
        Link.ServerTeamsHidden(false);
        return;
    }
    if (MatchEnded(ViewportOwner.Actor))
    {
        bEndClosed = !bEndClosed;
        return;
    }
    if (SpectatorView(ViewportOwner.Actor))
    {
        bSpecHidden = !bSpecHidden;
        SaveSettings();
        return;
    }
    if (bHeld)
    {
        bHeld = false;
        OpenUntil = 0;
        return;
    }
    if (bPinned)
    {
        bPinned = false;
        SaveSettings();
        OpenUntil = 0;
        Link.ServerPinned(false);    // "Team display pinning is off."
        return;
    }
    if (Link.bShow)
        return;
    if (OpenUntil > ViewportOwner.Actor.Level.TimeSeconds)
        OpenUntil = 0;
    else if (Link.PeekSeconds > 0)
        OpenUntil = ViewportOwner.Actor.Level.TimeSeconds + Link.PeekSeconds;
    else
        OpenUntil = ViewportOwner.Actor.Level.TimeSeconds + OpenSeconds;
}

// Pin the teams for the map (shown while dead or spectating), or unpin them;
// the server says which in chat. After the match the teams are up anyway: the
// same as Toggle.
function Pin()
{
    if (Link == None)
        return;
    if (ViewportOwner != None && MatchEnded(ViewportOwner.Actor))
    {
        Toggle();
        return;
    }
    bPinned = !bPinned;
    SaveSettings();
    PinChanged();
}

// The pin changed (Pin, or the settings window): the teams close, and the
// server is told, which says which it is now in chat.
function PinChanged()
{
    OpenUntil = 0;
    bHeld = false;
    if (Link != None)
        Link.ServerPinned(bPinned);
}

// The player's settings, as they last saved them (TeamBalanceDisplaySettings:
// a User.ini section without this package's name, which later versions of
// the display read too). Each map's view starts from them.
event Initialized()
{
    Settings = class'TeamBalanceDisplaySettings'.static.Load();
    ReadSettings();
}

function ReadSettings()
{
    bPinned = Settings.bPinned;
    bSpecHidden = Settings.bSpecHidden;
    bNoShadows = Settings.bNoShadows;
    bEndTeams = Settings.bEndTeams;
    bEndShot = Settings.bEndShot;
    bNoReminders = Settings.bNoReminders;
    bNoLegend = Settings.bNoLegend;
}

// The settings window saved Settings: take them over. The keys are looked up
// again (it may have bound new ones).
function SettingsChanged()
{
    local bool bWasPinned;

    bWasPinned = bPinned;
    ReadSettings();
    bKeysRead = false;
    if (bPinned != bWasPinned)
        PinChanged();
}

// The settings into the player's User.ini ([TeamDisplay TeamBalanceDisplaySettings]).
function SaveSettings()
{
    if (Settings == None)
        Settings = class'TeamBalanceDisplaySettings'.static.Load();
    Settings.bPinned = bPinned;
    Settings.bSpecHidden = bSpecHidden;
    Settings.bNoShadows = bNoShadows;
    Settings.bEndTeams = bEndTeams;
    Settings.bEndShot = bEndShot;
    Settings.bNoReminders = bNoReminders;
    Settings.bNoLegend = bNoLegend;
    Settings.SaveConfig();
}

// Spectating while the match is on: the spectator view (DrawSpectatorView)
// instead of the window in the middle. Before the match (also while the
// server waits for players, with no teams to show) and after it, spectators
// see the window as everyone does.
function bool SpectatorView(PlayerController PC)
{
    return PC != None && Link != None && !Link.bShow && !MatchEnded(PC)
        && PC.GameReplicationInfo != None && PC.GameReplicationInfo.bMatchHasBegun
        && PC.PlayerReplicationInfo != None && PC.PlayerReplicationInfo.bOnlySpectator;
}

// The match is over (the game has a winner; this player waits for the next
// map). Not before the match: a new map's teams then show as usual.
function bool MatchEnded(PlayerController PC)
{
    if (PC == None || Link == None || Link.bShow)
        return false;
    return (PC.GameReplicationInfo != None && PC.GameReplicationInfo.Winner != None)
        || PC.IsInState('GameEnded');
}

// After the match, every frame (PostRender, before it decides whether the
// teams show): with the final teams instead of the scoreboard (bEndTeams),
// the scoreboard stays away until the player asks for it with its key
// (bScoresAsked, KeyEvent) or closes the teams; and the screenshot of them
// (bEndShot, EndShot). The game (UTComp: at once) or the player may have
// turned the scoreboard on: off again each frame, so whenever it was turned
// on, it never stays. Neither before UTComp's own screenshot of its
// scoreboard is past (UTCompWatch).
function EndWatch(PlayerController PC)
{
    if (!bEndSeen)
    {
        bEndSeen = true;
        EndSeenAt = PC.Level.TimeSeconds;
        if (bEndShot)
            ShotStep = 1;
    }
    if (UTCompStep != 9)
        UTCompWatch(PC);
    if (bEndTeams && !bScoresAsked && !bEndClosed && UTCompStep == 9)
        PC.myHUD.bShowScoreBoard = false;
    if (ShotStep >= 1 && ShotStep <= 3)
        EndShot(PC);
}

// UTComp (its player class counts ScreenshotsTaken; read by name, so no
// need for its package) shows its scoreboard as the player's GameEnded state
// begins and, 0.5 s later, takes its own screenshot of it, if the player has
// that on (bEnableAutoScreenshot, once a map). Until it is taken, and
// ShotFrames more frames (in case the shot is a frame later), the scoreboard
// stays: no final teams instead of it, no screenshot of ours. None taken (it's
// off): UTCompWait into the state, or UTCompStateWait after the end without
// the state. Each frame after the match until then (EndWatch).
function UTCompWatch(PlayerController PC)
{
    local float Now;

    Now = PC.Level.TimeSeconds;
    if (UTCompStep == 0)
    {
        UTCompShots = PC.GetPropertyText("ScreenshotsTaken");
        if (UTCompShots == "")
        {
            UTCompStep = 9;
            return;
        }
        UTCompStep = 1;
    }
    if (UTCompStep == 1)
    {
        if (EndStateAt == 0 && PC.IsInState('GameEnded'))
            EndStateAt = Now;
        if (PC.GetPropertyText("ScreenshotsTaken") != UTCompShots)
        {
            UTCompFrame = 0;
            UTCompStep = 2;
        }
        else if ((EndStateAt > 0 && Now - EndStateAt > UTCompWait)
            || (EndStateAt == 0 && Now - EndSeenAt > UTCompStateWait))
            UTCompStep = 9;
    }
    else if (++UTCompFrame > ShotFrames)
        UTCompStep = 9;
}

// The screenshot of the final teams, in steps. The scoreboard is drawn
// before the teams (the HUD comes first), so one set here is off from the
// next frame. The game's "shot" leaves out what was drawn after the HUD (the
// first try had the HUD but not the teams), so meanwhile the HUD draws the
// teams (HudDraws). 1) waiting, ShotDelay after the end at the soonest,
// until the final timeline is here (ShotWait at most) and no menu is open;
// then the scoreboard off, the HUD drawing; 2) the "shot" command at the end
// of the first frame with the teams drawn and no scoreboard (TakeShot, from
// DrawView); 3) ShotFrames more like that (in case the shot is a frame
// later), then all back as it was (ShotDone), and where the file is in chat.
// None if the player closed the teams, or a menu stays open ShotGiveUp.
function EndShot(PlayerController PC)
{
    local float Since;

    Since = PC.Level.TimeSeconds - EndSeenAt;
    if (ShotStep == 1)
    {
        if (bEndClosed || Since > ShotGiveUp)
        {
            ShotStep = 9;
            return;
        }
        if (Since < ShotDelay || (Link.TLDuration == 0 && Since < ShotWait) || UTCompStep != 9
            || (ViewportOwner.GUIController != None && ViewportOwner.GUIController.bActive))
            return;
        bShotScores = PC.myHUD.bShowScoreBoard;
        ShotName = ShotFileName(PC);
        HudDraws(PC, true);
        ShotFrame = 0;
        ShotStep = 2;
    }
    else if (ShotStep == 2)
    {
        if (bEndClosed || Since > ShotGiveUp)    // the teams were never drawn
        {
            ShotDone(PC);
            ShotStep = 9;
            return;
        }
        ShotFrame++;
    }
    else if (++ShotFrame > ShotFrames)
    {
        ShotDone(PC);
        PC.ClientMessage("Screenshot of the final teams saved: ScreenShots\\" $ ShotName $ ".png");
        ShotStep = 9;
        return;
    }
    PC.myHUD.bShowScoreBoard = false;
}

// The shot, at the end of a frame with the final teams drawn over no
// scoreboard (DrawView).
function TakeShot(PlayerController PC)
{
    PC.ConsoleCommand("shot" @ ShotName);
    ShotFrame = 0;
    ShotStep = 3;
}

// After the shot (or none): the scoreboard as it was (EndWatch keeps it off
// from the next frame with bEndTeams), the HUD's own OnPostRender back.
function ShotDone(PlayerController PC)
{
    PC.myHUD.bShowScoreBoard = bShotScores;
    HudDraws(PC, false);
}

// The teams drawn by the HUD, at the end of its drawing (its OnPostRender:
// HudPostRender), or again here (PostRender).
function HudDraws(PlayerController PC, bool bOn)
{
    if (bOn == bShotByHud || PC == None || PC.myHUD == None)
        return;
    bShotByHud = bOn;
    if (bOn)
    {
        OldHudPostRender = PC.myHUD.OnPostRender;
        PC.myHUD.OnPostRender = HudPostRender;
    }
    else
    {
        PC.myHUD.OnPostRender = OldHudPostRender;
        OldHudPostRender = None;
    }
}

function HudPostRender(HUD Sender, Canvas C)
{
    OldHudPostRender(Sender, C);
    bHudDrew = true;
    DrawView(C);
}

// "TB-CTF-Maul-2026-11-09-23-15": the map's file name and the player's own
// date and time, with only letters, digits and "-" (no characters Windows
// refuses in a file name). The settings window shows one as a sample.
static function string ShotFileName(PlayerController PC)
{
    local string S, Ch, Out;
    local int i;

    S = "TB-" $ PC.GetURLMap() $ "-" $ PC.Level.Year $ "-" $ TwoDigits(PC.Level.Month) $ "-" $ TwoDigits(PC.Level.Day)
        $ "-" $ TwoDigits(PC.Level.Hour) $ "-" $ TwoDigits(PC.Level.Minute);
    for (i = 0; i < Len(S); i++)
    {
        Ch = Mid(S, i, 1);
        if ((Ch >= "0" && Ch <= "9") || (Caps(Ch) >= "A" && Caps(Ch) <= "Z") || Ch == "-" || Ch == "_")
            Out = Out $ Ch;
        else
            Out = Out $ "-";
    }
    return Out;
}

static function string TwoDigits(int N)
{
    if (N < 10)
        return "0" $ N;
    return string(N);
}

// The AltFire key (a right-click by default): before the match, while the
// teams show, it asks to switch (Link.ServerRequest); after the match, while
// they show, it closes them (!teams or the key brings them back). Taken
// here, so the game doesn't see it then: on the waiting screen it counts as
// Ready, after the match it does nothing. During the match it stays the
// game's.
// During the match, while the teams count down to close (!teams, or the
// key): Fire or AltFire closes them, and still fires (not taken). K keeps
// them up until closed (bHeld); kept up, K closes them. K is taken only
// then; otherwise it is the player's own (by default a taunt). Chat and
// menus get their keys first, so typing a K doesn't count.
// After the match, with the final teams instead of the scoreboard
// (bEndTeams): the first press of the scoreboard key (F1) is noted, and
// from then on that key works as usual (EndWatch). Not taken.
// Before the match, once this player is ready (ReadyHideDelay at least, so a
// double-click to ready up doesn't hide them too): the Fire key hides the
// teams until the match starts (!teams or the key brings them back, Toggle).
// Not taken: the game's Ready again, which changes nothing. Hidden, the
// AltFire key is the game's too (Ready as well).
function bool KeyEvent(out EInputKey Key, out EInputAction Action, float Delta)
{
    local int i;
    local PlayerController PC;
    local bool bEndOpen;

    if (Link == None || ViewportOwner == None || ViewportOwner.Actor == None)
        return false;
    PC = ViewportOwner.Actor;
    if (Link.bShow && !bReadyHidden && Action == IST_Press && ReadySince > 0
        && PC.Level.TimeSeconds - ReadySince >= ReadyHideDelay
        && PC.PlayerReplicationInfo != None && PC.PlayerReplicationInfo.bReadyToPlay
        && (ViewportOwner.GUIController == None || !ViewportOwner.GUIController.bActive))
    {
        if (!bKeysRead)
            ReadKeys(PC);
        if (KeyIn(Key, FireKeys))
        {
            bReadyHidden = true;
            Link.ServerTeamsHidden(true);
            return false;
        }
    }
    if (bEndSeen && bEndTeams && !bScoresAsked && Action == IST_Press)
    {
        if (!bKeysRead)
            ReadKeys(PC);
        if (KeyIn(Key, ScoreKeys))
            bScoresAsked = true;    // the scoreboard key works as usual from now on (EndWatch); not taken
    }
    if (bTimerOnScreen && Action == IST_Press && (KeyIn(Key, FireKeys) || KeyIn(Key, AltFireKeys)))
    {
        OpenUntil = 0;
        return false;    // the shot goes off as usual
    }
    if (Key == IK_K && (bTimerOnScreen || bHeldOnScreen || bKDown))
    {
        if (Action == IST_Press && !bKDown)
        {
            bHeld = bTimerOnScreen;    // counting down: keep; kept: close
            OpenUntil = 0;
            bKDown = true;
        }
        else if (Action == IST_Release)
            bKDown = false;
        return true;    // the release too, after the press was taken
    }
    bEndOpen = MatchEnded(PC) && !bEndClosed && PC.myHUD != None && !PC.myHUD.bShowScoreBoard;
    if (!bEndOpen && (!Link.bShow || !Link.bRequests || bReadyHidden))
        return false;
    if (!bKeysRead)
        ReadKeys(PC);
    for (i = 0; i < AltFireKeys.Length; i++)
        if (Key == AltFireKeys[i])
            break;
    if (i == AltFireKeys.Length)
        return false;
    if (Action == IST_Press)
    {
        if (bEndOpen)
            bEndClosed = true;
        else
            Link.ServerRequest();
    }
    return true;    // the game never sees this key
}

// Whether Key is one of Keys (a key bound to Fire or AltFire).
function bool KeyIn(EInputKey Key, array<byte> Keys)
{
    local int i;

    for (i = 0; i < Keys.Length; i++)
        if (Key == Keys[i])
            return true;
    return false;
}

// The player's own Fire and AltFire keys, read once, the way the game's own
// key hints do (GameInfo.GetKeyBindName). Without a Fire / AltFire key: the
// left / right mouse button.
function ReadKeys(PlayerController PC)
{
    local array<byte> Unused;

    if (PC == None)
        return;
    bKeysRead = true;
    FireKey = KeyLabel(PC, "Fire", FireKeys);
    if (FireKeys.Length == 0)
    {
        FireKeys[0] = 1;    // IK_LeftMouse
        FireKey = "Left-Click";
    }
    AltFireKey = KeyLabel(PC, "AltFire", AltFireKeys);
    if (AltFireKeys.Length == 0)
    {
        AltFireKeys[0] = 2;    // IK_RightMouse
        AltFireKey = "Right-Click";
    }
    ToggleKey = KeyLabel(PC, "TeamsDisplay", Unused);
    if (ToggleKey == "")
        ToggleKey = KeyLabel(PC, "mutate teamsdisplay", Unused);
    PinKey = KeyLabel(PC, "TeamsDisplay pin", Unused);
    if (PinKey == "")
        PinKey = KeyLabel(PC, "mutate teamsdisplay pin", Unused);
    KeyLabel(PC, "ShowScores", ScoreKeys);
    if (ScoreKeys.Length == 0)
        ScoreKeys[0] = 0x70;    // IK_F1
}

// The best key bound to Cmd, as shown ("" = none); Keys = all of them.
function string KeyLabel(PlayerController PC, string Cmd, out array<byte> Keys)
{
    local array<string> Names;
    local int i, Code, Best, W, BestWeight;

    Keys.Length = 0;
    Split(PC.ConsoleCommand("BINDINGTOKEY" @ "\"" $ Cmd $ "\""), ",", Names);
    Best = -1;
    for (i = 0; i < Names.Length; i++)
    {
        if (Names[i] == "")
            continue;
        Code = int(PC.ConsoleCommand("KEYNUMBER" @ Names[i]));
        if (Code <= 0 || Code > 255)
            continue;
        Keys[Keys.Length] = byte(Code);
        W = class'GameInfo'.static.GetBindWeight(byte(Code));
        if (Best < 0 || W > BestWeight)
        {
            Best = Code;
            BestWeight = W;
        }
    }
    if (Best < 0)
        return "";
    if (Best == 1)
        return "Left-Click";
    if (Best == 2)
        return "Right-Click";
    if (Best == 4)
        return "Middle-Click";
    return PC.ConsoleCommand("LOCALIZEDKEYNAME" @ Best);
}

event NotifyLevelChange()
{
    Remove();
}

function Remove()
{
    if (ViewportOwner != None)
    {
        RestoreChat(ViewportOwner.Actor);
        HideVersusLogo(ViewportOwner.Actor);
        HudDraws(ViewportOwner.Actor, false);
    }
    DropMessages();
    if (Link != None && Link.View == self)
        Link.View = None;
    Link = None;
    Team0.Length = 0;
    Team1.Length = 0;
    if (TLDrawing != None)
        TLDrawing.Clear();
    if (PanelDrawing != None)
        PanelDrawing.Clear();
    if (LegDrawing != None)
        LegDrawing.Clear();
    TLDrawing = None;
    PanelDrawing = None;
    LegDrawing = None;
    Keep = None;
    class'TeamBalanceNotice'.default.WindowBottom = 0;
    if (Master != None)
        Master.RemoveInteraction(self);
}

// Each frame, after the HUD; while the HUD draws the display (the
// screenshot: HudDraws), only where it didn't.
function PostRender(Canvas C)
{
    if (bHudDrew)
    {
        bHudDrew = false;
        return;
    }
    DrawView(C);
}

function DrawView(Canvas C)
{
    local PlayerController PC;
    local Font TitleFont, HeadFont, RowFont, SmallFont, TinyFont, SRowFont, SSmallFont, STinyFont;
    local float X0, W, Y, Pad, Gap, ColW, TitleYL, HeadYL, YL, SYL, XL, H, MaxXL, LineYL, Top, VXL, VYL;
    local float HeadTop, ColTop, ColBottom, MidX, LogoL, LogoU;
    local int i, Rows, Size, SSize, NEvents, NTB, NTalk;
    local bool bOpen, bEnded, bStrip, bLegend, bSpec, bSpecShows, bScoresDrawn;
    local byte Win;
    local string Result;
    local array<string> Lines;
    local array<byte> Kinds;

    bTimerOnScreen = false;    // until it is drawn this frame
    bHeldOnScreen = false;
    bSolidBack = false;
    bCrowded = false;
    class'TeamBalanceNotice'.default.WindowBottom = 0;    // ...and the window (notices at the bottom go under it)
    if (Link == None || ViewportOwner == None)
        return;
    // the server's hint on spectating says how to show the spectator view,
    // or how to hide it, or nothing (bNoReminders): it is told the settings
    // at the start and each change
    if (!bSpecSent || bSpecSentHidden != bSpecHidden || bSentNoReminders != bNoReminders)
    {
        bSpecSent = true;
        bSpecSentHidden = bSpecHidden;
        bSentNoReminders = bNoReminders;
        Link.ServerSpecView(!bSpecHidden, bNoReminders);
    }
    // where this player has the notices (their pick, else the server's), told
    // at the start and each change: from then on the server sends its
    // notices through the link (chat only: none on screen)
    if (Link.PlaceNow() != SentPlace)
    {
        SentPlace = Link.PlaceNow();
        Link.ServerNoticePlace(SentPlace);
    }
    PC = ViewportOwner.Actor;
    if (PC == None || PC.myHUD == None || PC.GameReplicationInfo == None)
        return;
    // the chat back to the HUD when the spectator view hides; while the
    // scoreboard covers it for a moment, the view keeps taking the chat (so
    // the talk it keeps isn't given back and dropped). The game's messages
    // back to their places whenever the view won't show this frame.
    bSpecShows = SpectatorView(PC) && !bSpecHidden;
    if (bChatTaken && !bSpecShows)
        RestoreChat(PC);
    else if (bChatTaken && PC.myHUD.bShowScoreBoard)
        CollectChat(PC, NEvents, NTB, NTalk);
    if ((bLifted || bVersusSet) && !(bSpecShows && !PC.myHUD.bShowScoreBoard))
    {
        DropMessages();
        HideVersusLogo(PC);
    }
    // !teams / !teams pin: the server raised Peeks / Pins (none of those
    // from before this player was here)
    if (!bPeeksSeen)
    {
        bPeeksSeen = true;
        LastPeeks = Link.Peeks;
        LastPins = Link.Pins;
    }
    // before the match: when this player became ready (a left-click after
    // that hides the teams, KeyEvent); after it nothing is hidden
    if (!Link.bShow)
    {
        bReadyHidden = false;
        ReadySince = 0;
    }
    else if (PC.PlayerReplicationInfo != None && PC.PlayerReplicationInfo.bReadyToPlay)
    {
        if (ReadySince == 0)
            ReadySince = PC.Level.TimeSeconds;
    }
    else
        ReadySince = 0;
    if (Link.Peeks != LastPeeks)
    {
        LastPeeks = Link.Peeks;
        Toggle();
    }
    if (Link.Pins != LastPins)
    {
        LastPins = Link.Pins;
        Pin();
    }
    bEnded = MatchEnded(PC);
    bScoresDrawn = PC.myHUD.bShowScoreBoard;    // the HUD drew it this frame (before EndWatch may turn it off)
    if (bEnded)
        EndWatch(PC);
    bSpec = SpectatorView(PC);
    if (Link.bShow)    // before the match, unless hidden after Ready
        bOpen = !bReadyHidden;
    else if (bSpec)    // spectating during the match: the spectator view, unless hidden
        bOpen = !bSpecHidden;
    else if (bEnded)    // up until the next map, unless closed
        bOpen = !bEndClosed;
    else    // held (K): until closed; pinned: while there is no pawn to play (dead)
        bOpen = bHeld || PC.Level.TimeSeconds < OpenUntil || (bPinned && PC.Pawn == None);
    if (!bOpen || PC.myHUD.bShowScoreBoard)
    {
        PerfDone(PC, 0);
        return;
    }
    // the server's lists as a table: only while the display shows, and only
    // after an update from the server (Link.Received; a listen server's own
    // link gets none: every frame there)
    if (Link.Role == ROLE_Authority || Link.Received != ListsReadAt)
    {
        ListsReadAt = Link.Received;
        ReadLists();
    }
    if (!bKeysRead)
        ReadKeys(PC);
    Edge  = FMax(1, int(C.ClipY / 720));
    White = PC.Level.WhiteSquareTexture;
    if (bSpec)
    {
        C.Style = STY_Alpha;
        DrawSpectatorView(C, PC);
        PerfDone(PC, 4);
        return;
    }
    bTimerOnScreen = !Link.bShow && !bEnded && !bHeld && PC.Level.TimeSeconds < OpenUntil;
    bHeldOnScreen = !Link.bShow && !bEnded && bHeld;

    SortTeams(PC.GameReplicationInfo);
    Rows = Max(Max(Team0.Length, Team1.Length), 1);
    FooterLines(PC, Lines, Kinds);
    // the timeline: after the match, and during it up to now
    bStrip = !Link.bShow && (Link.TLDuration > 0 || Link.TLNow > 0);

    // The biggest fonts that fit above the game's own line. The timeline (and
    // before the match the "Match Timeline Section") keeps the size it has
    // with NormalRows players a team (SSize): more players make only the
    // names smaller. Before the match the section is there where it fits
    // (FitSize). Still too tall at the smallest names (a small screen, full
    // teams): the timeline smaller too. Worked out again only when what it
    // depends on changes (the screen, the rows, the lines under them, which
    // section shows), not every frame.
    if (C.ClipX != LayClipX || C.ClipY != LayClipY || Rows != LayRows || Lines.Length != LayLines
        || bStrip != bLayStrip || Link.bShow != bLayShow || bNoLegend != bLayNoLegend)
    {
        LayClipX = C.ClipX;
        LayClipY = C.ClipY;
        LayRows = Rows;
        LayLines = Lines.Length;
        bLayStrip = bStrip;
        bLayShow = Link.bShow;
        bLayNoLegend = bNoLegend;
        SSize = FitSize(C, Min(Rows, NormalRows), Lines.Length, bStrip, -4);
        Size = FitSize(C, Rows, Lines.Length, bStrip, SSize);
        SSize = Max(Size, SSize);
        bLegend = Link.bShow && !bNoLegend && WindowHeight(C, Size, SSize, Rows, Lines.Length, true) <= C.ClipY * (BottomY - TopY);
        while (bStrip && SSize > Size && WindowHeight(C, Size, SSize, Rows, Lines.Length, true) > C.ClipY * (BottomY - TopY))
            SSize--;
        LaySize = Size;
        LaySSize = SSize;
        bLayLegend = bLegend;
        LayH = WindowHeight(C, Size, SSize, Rows, Lines.Length, bStrip || bLegend);
    }
    Size = LaySize;
    SSize = LaySSize;
    bLegend = bLayLegend;
    H = LayH;
    TitleFont = PC.myHUD.GetFontSizeIndex(C, Size);
    HeadFont  = PC.myHUD.GetFontSizeIndex(C, Size - 1);
    RowFont   = PC.myHUD.GetFontSizeIndex(C, Size - 2);
    SmallFont = PC.myHUD.GetFontSizeIndex(C, Size - 3);    // "(moved)": a size smaller
    TinyFont  = PC.myHUD.GetFontSizeIndex(C, Size - 4);    // the version in the corner
    SRowFont   = PC.myHUD.GetFontSizeIndex(C, SSize - 2);  // the timeline's (its title)
    SSmallFont = PC.myHUD.GetFontSizeIndex(C, SSize - 3);
    STinyFont  = PC.myHUD.GetFontSizeIndex(C, SSize - 4);  // (its labels and times)
    C.Font = TitleFont;
    C.TextSize("Wg", XL, TitleYL);
    C.Font = HeadFont;
    C.TextSize("Wg", XL, HeadYL);
    C.Font = RowFont;
    C.TextSize("Wg", XL, YL);
    C.Font = SRowFont;
    C.TextSize("Wg", XL, SYL);
    Pad = YL * 0.6;
    Gap = Pad * 0.3;
    if (Link.Version != "")
    {
        C.Font = TinyFont;
        C.TextSize(Link.Version, VXL, VYL);    // at full size, then scaled down
        VXL *= VersionScale;
        VYL *= VersionScale;
        H += VYL * 0.7;    // room under the last line
    }
    // 60% of the screen (on one wider than 16:9, as on a 16:9 one of its
    // height: not stretched on an ultra-wide screen), wider if a line under
    // the teams needs it (a long line stays one line), at most 96%.
    C.Font = RowFont;
    for (i = 0; i < Lines.Length; i++)
    {
        C.TextSize(Lines[i], XL, LineYL);
        MaxXL = FMax(MaxXL, XL);
    }
    W = FMax(FMin(C.ClipX * 0.6, C.ClipY * 0.6 * 16 / 9), FMin(MaxXL + Pad * 2, C.ClipX * 0.96));
    X0 = (C.ClipX - W) / 2;
    MidX = X0 + W / 2;
    ColW = W / 2 - Pad * 2;
    Top = C.ClipY * TopY;
    HeadTop = Top + Pad + TitleYL + YL + Pad;
    ColTop = HeadTop - Gap;
    ColBottom = HeadTop + HeadYL + Edge + Gap + Rows * YL + Gap;

    // box, team tints, frame
    C.Style = STY_Alpha;
    if (bEnded || bStrip)
    {
        SetColor(C, 0, 0, 0, 235);    // with the timeline: nearly solid, so it reads over the game,
        bSolidBack = true;            // ...and the text needs no shadows
    }
    else
        SetColor(C, 0, 0, 0, 170);
    Box(C, X0, Top, W, H);
    class'TeamBalanceNotice'.default.WindowBottom = (Top + H) / C.ClipY;    // notices at the bottom start below it
    SetColor(C, 255, 40, 40, 28);
    Box(C, X0 + Pad * 0.5, ColTop, MidX - X0 - Pad * 0.75, ColBottom - ColTop);
    SetColor(C, 40, 100, 255, 28);
    Box(C, MidX + Pad * 0.25, ColTop, X0 + W - MidX - Pad * 0.75, ColBottom - ColTop);
    SetColor(C, 255, 255, 255, 200);
    DrawFrame(C, X0, Top, W, H);

    // the logo, top left and top right, as tall as the title and the time
    // line; while balancing is off, the "no" sign instead (the texture's
    // right half)
    Y = Top + Pad;
    LogoL = TitleYL + YL;
    LogoU = 0;
    if (Link.bBalancingOff)
        LogoU = 128;
    SetColor(C, 255, 255, 255, 255);
    C.SetPos(X0 + Pad, Y);
    C.DrawTile(LogoTex, LogoL, LogoL, LogoU, 0, 128, 128);
    C.SetPos(X0 + W - Pad - LogoL, Y);
    C.DrawTile(LogoTex, LogoL, LogoL, LogoU, 0, 128, 128);

    // title and time left (yellow for the last seconds); after the match the
    // result, in the winner's colour. A long title stops short of the logo
    // (on both sides, so it stays centred).
    C.Font = TitleFont;
    SetColor(C, 255, 255, 255, 255);
    if (bEnded)
        DrawCentered(C, Fit(C, "Final teams for " $ MapName(PC), W - (Pad * 1.5 + LogoL) * 2), X0, W, Y);
    else
        DrawCentered(C, Fit(C, "Teams for " $ MapName(PC), W - (Pad * 1.5 + LogoL) * 2), X0, W, Y);
    Y += TitleYL;
    C.Font = RowFont;
    if (bEnded)
    {
        Result = ResultText(PC.GameReplicationInfo, Win);
        if (Win == 0)
            SetColor(C, 255, 80, 80, 255);
        else if (Win == 1)
            SetColor(C, 90, 150, 255, 255);
        else
            SetColor(C, 200, 200, 200, 255);
        DrawCentered(C, Result, X0, W, Y);
    }
    else
    {
        if (Link.bShow && Link.SecondsLeft <= WarnSeconds)
            SetColor(C, 255, 210, 60, 255);
        else
            SetColor(C, 200, 200, 200, 255);
        DrawCentered(C, TimeText(PC), X0, W, Y);
    }

    // team names and sizes, each underlined in its colour, with the team
    // average in the column's middle (from MinPlayersToShowRatings players)
    // and "Rating" over the ratings at its right end
    ColumnWidths(C, SmallFont);
    Y = HeadTop;
    C.Font = HeadFont;
    SetColor(C, 255, 80, 80, 255);
    ShadowText(C, "Red (" $ Team0.Length $ ")", X0 + Pad, Y);
    SetColor(C, 255, 80, 80, 220);
    Box(C, X0 + Pad, Y + HeadYL, ColW, Edge);
    SetColor(C, 90, 150, 255, 255);
    ShadowText(C, "Blue (" $ Team1.Length $ ")", MidX + Pad, Y);
    SetColor(C, 90, 150, 255, 220);
    Box(C, MidX + Pad, Y + HeadYL, ColW, Edge);
    if (Link.Avg0 != "" && Link.Avg1 != "")
    {
        C.Font = RowFont;
        SetColor(C, 255, 160, 160, 255);
        DrawCentered(C, "avg " $ Link.Avg0, X0 + Pad, ColW, Y + (HeadYL - YL) * 0.75);
        SetColor(C, 160, 195, 255, 255);
        DrawCentered(C, "avg " $ Link.Avg1, MidX + Pad, ColW, Y + (HeadYL - YL) * 0.75);
    }
    if (RateColW > 0)
    {
        C.Font = SmallFont;
        C.TextSize("Rating", XL, LineYL);
        SetColor(C, 150, 150, 150, 255);    // as the spectator view's column labels
        DrawRight(C, "Rating", X0 + Pad + ColW, Y + (HeadYL - LineYL) * 0.75);    // about on the team name's baseline
        DrawRight(C, "Rating", MidX + Pad + ColW, Y + (HeadYL - LineYL) * 0.75);
    }
    Y += HeadYL + Edge + Gap;

    // divider between the columns
    SetColor(C, 255, 255, 255, 60);
    Box(C, MidX - Edge / 2, ColTop, Edge, ColBottom - ColTop);

    // every other row a shade lighter, so a name and the score at the end of
    // its row are easy to match up (only where the column has a player)
    SetColor(C, 255, 255, 255, 14);
    for (i = 1; i < Rows; i += 2)
    {
        if (i < Team0.Length)
            Box(C, X0 + Pad * 0.5, Y + i * YL, MidX - X0 - Pad * 0.75, YL);
        if (i < Team1.Length)
            Box(C, MidX + Pad * 0.25, Y + i * YL, X0 + W - MidX - Pad * 0.75, YL);
    }

    // players
    for (i = 0; i < Rows; i++)
    {
        if (i < Team0.Length)
            DrawPlayer(C, PC, Team0[i], X0 + Pad, Y + i * YL, ColW, YL, RowFont, SmallFont);
        if (i < Team1.Length)
            DrawPlayer(C, PC, Team1[i], MidX + Pad, Y + i * YL, ColW, YL, RowFont, SmallFont);
    }

    // the timeline under its title (after the match; during it up to now),
    // between dividers; before the match, as big, the "Match Timeline
    // Section" there, with its legend
    Y = ColBottom + Pad * 0.35;
    if (bStrip)
    {
        SetColor(C, 255, 255, 255, 60);
        Box(C, X0 + Pad, Y, W - Pad * 2, Edge);
        Y += Edge + Pad * 0.35;
        SectionTitle(C, "Match Timeline", X0 + Pad, Y, W - Pad * 2, SRowFont);
        Y += SYL;
        DrawTimeline(C, X0 + Pad, Y, W - Pad * 2, SYL, STinyFont);
        Y += SYL * StripRows + Pad * 0.35;
    }
    else if (bLegend)
    {
        SetColor(C, 255, 255, 255, 60);
        Box(C, X0 + Pad, Y, W - Pad * 2, Edge);
        Y += Edge + Pad * 0.35;
        DrawLegend(C, X0 + Pad, Y, W - Pad * 2, SYL, SRowFont, SSmallFont, STinyFont);
        Y += SYL * (StripRows + 1) + Pad * 0.35;
    }

    // divider above the bottom lines
    SetColor(C, 255, 255, 255, 60);
    Box(C, X0 + Pad, Y, W - Pad * 2, Edge);
    Y += Edge + Pad * 0.35;

    // this player's line(s), the lines for everyone, then ready or not
    C.Font = RowFont;
    for (i = 0; i < Lines.Length; i++)
    {
        if ((Kinds[i] >= 2 && Kinds[i] <= 4) || Kinds[i] >= 6)
            DrawPartLine(C, PC, Kinds[i], X0, W, Y);
        else if (Kinds[i] == 0)
            DrawHintLine(C, Fit(C, Lines[i], W - Pad * 2), X0, W, Y);
        else
        {
            SetColor(C, 170, 170, 170, 255);    // the lines for everyone, the spectator line
            DrawCentered(C, Fit(C, Lines[i], W - Pad * 2), X0, W, Y);
        }
        Y += YL;
    }

    // the mutator's version, small, in the lower right corner
    if (Link.Version != "")
    {
        C.Font = TinyFont;
        SetColor(C, 180, 140, 255, 255);
        C.FontScaleX = VersionScale;
        C.FontScaleY = VersionScale;
        ShadowText(C, Link.Version, X0 + W - Pad * 0.5 - VXL, Top + H - VYL - Pad * 0.25);
        C.FontScaleX = 1.0;
        C.FontScaleY = 1.0;
    }

    // the screenshot of the final teams: now they are drawn (EndShot), by the
    // HUD (or here, if a HUD without OnPostRender never does)
    if (bEnded && ShotStep == 2 && !bScoresDrawn && (bHudDrew || ShotFrame > ShotFrames))
        TakeShot(PC);

    Team0.Length = 0;    // no player pointers kept between frames
    Team1.Length = 0;
    if (Link.bShow)
        PerfDone(PC, 1);
    else if (bEnded)
        PerfDone(PC, 3);
    else
        PerfDone(PC, 2);
}

// TeamsDisplay perf: at the end of each frame, the time since the last one
// (real time: game time over the game speed), added up by what the frame
// showed (Mode: 0 nothing, 1 the teams before the match, 2 during it, 3
// after it, 4 the spectator view), and written to the game's log every 5
// seconds as frames a second and milliseconds a frame for each. (The game's
// own script timer, Actor.Clock, gives nonsense on today's PCs.)
function PerfDone(PlayerController PC, byte Mode)
{
    local float DT;
    local string S;
    local int i;

    if (!bPerf)
        return;
    DT = (PC.Level.TimeSeconds - PerfLast) / FMax(PC.Level.TimeDilation, 0.01);
    PerfLast = PC.Level.TimeSeconds;
    if (DT <= 0 || DT > 1)    // the first frame, or a pause
        return;
    PerfN[Mode]++;
    PerfT[Mode] += DT;
    if (PC.Level.TimeSeconds - PerfStart < 5)
        return;
    for (i = 0; i < 5; i++)
    {
        if (PerfN[i] > 0 && PerfT[i] > 0)
        {
            if (S != "")
                S = S $ " | ";
            S = S $ PerfName(i) $ ": " $ int(PerfN[i] / PerfT[i]) $ " fps, " $ (PerfT[i] * 1000 / PerfN[i])
                $ " ms a frame (" $ PerfN[i] $ " frames)";
        }
        PerfN[i] = 0;
        PerfT[i] = 0;
    }
    if (bNoShadows)
        S = S $ " (text shadows off)";
    Log("TeamBalanceTeams: " $ S);
    PerfStart = PC.Level.TimeSeconds;
}

// What the frames of perf mode i showed (PerfDone).
static function string PerfName(int i)
{
    switch (i)
    {
    case 0:  return "hidden";
    case 1:  return "before the match";
    case 2:  return "during the match";
    case 3:  return "after the match";
    }
    return "spectator view";
}

// The server's lists on the link as a table by player (InfoID ...), read
// again only when one of them has changed: each row then finds its player by
// number, instead of searching the lists' text every frame.
function ReadLists()
{
    if (ListSrc[0] == Link.Countries && ListSrc[1] == Link.Ratings && ListSrc[2] == Link.Rewards
        && ListSrc[3] == Link.CapCounts && ListSrc[4] == Link.KillCounts && ListSrc[5] == Link.Moved
        && ListSrc[6] == Link.Asked && ListSrc[7] == Link.Switched && ListSrc[8] == Link.VotedOff)
        return;
    InfoReads++;    // the spectator view's panels are drawn anew (DrawSpecPanels)
    ListSrc[0] = Link.Countries;
    ListSrc[1] = Link.Ratings;
    ListSrc[2] = Link.Rewards;
    ListSrc[3] = Link.CapCounts;
    ListSrc[4] = Link.KillCounts;
    ListSrc[5] = Link.Moved;
    ListSrc[6] = Link.Asked;
    ListSrc[7] = Link.Switched;
    ListSrc[8] = Link.VotedOff;
    InfoID.Length = 0;
    InfoCountry.Length = 0;
    InfoCell.Length = 0;
    InfoRating.Length = 0;
    InfoRewards.Length = 0;
    InfoCaps.Length = 0;
    InfoKills.Length = 0;
    InfoMarks.Length = 0;
    InfoRewardN.Length = 0;
    InfoRewardAny.Length = 0;
    ReadValues(Link.Countries, 0);
    ReadValues(Link.Ratings, 1);
    ReadValues(Link.Rewards, 2);
    ReadValues(Link.CapCounts, 3);
    ReadValues(Link.KillCounts, 4);
    ReadMarks(Link.Moved, 1);
    ReadMarks(Link.Asked, 2);
    ReadMarks(Link.Switched, 4);
    ReadMarks(Link.VotedOff, 8);
    SortInfo();
}

// A list like ",3=us,7=de," into the table (Which: 0 countries, 1 ratings,
// 2 rewards, 3 captures, 4 kills).
function ReadValues(string List, int Which)
{
    local int i, E, k, R, N;
    local string Item;

    List = Mid(List, 1);
    while (List != "")
    {
        i = InStr(List, ",");
        if (i < 0)
            i = Len(List);
        Item = Left(List, i);
        List = Mid(List, i + 1);
        i = InStr(Item, "=");
        if (i <= 0)
            continue;
        E = InfoEntry(int(Left(Item, i)));
        Item = Mid(Item, i + 1);
        switch (Which)
        {
        case 0:
            InfoCountry[E] = Item;
            InfoCell[E] = class'TeamBalanceFlags'.static.CellOf(Item);
            break;
        case 1:  InfoRating[E] = Item; break;
        case 2:    // only the rewards they have: which (0 to 14) and how many, both in TLChars ("BBHC")
            InfoRewards[E] = Item;
            for (k = 0; k + 1 < Len(Item); k += 2)
            {
                R = InStr(TLChars, Mid(Item, k, 1));
                N = InStr(TLChars, Mid(Item, k + 1, 1));
                if (R < 0 || R > 14 || N <= 0)
                    continue;
                InfoRewardN[E * 15 + R] = byte(N);
                InfoRewardAny[E] = 1;
            }
            break;
        case 3:  InfoCaps[E] = int(Item); break;
        default: InfoKills[E] = int(Item);
        }
    }
}

// A list like ",3,7," into the table: those players get Mark (1 moved, 2
// asked to switch, 4 switched, 8 voted balancing off).
function ReadMarks(string List, byte Mark)
{
    local int i, E;

    List = Mid(List, 1);
    while (List != "")
    {
        i = InStr(List, ",");
        if (i < 0)
            i = Len(List);
        if (i > 0)
        {
            E = InfoEntry(int(Left(List, i)));
            InfoMarks[E] = InfoMarks[E] | Mark;
        }
        List = Mid(List, i + 1);
    }
}

// Player ID's place in the table, added (empty) if not there yet. Only while
// reading the lists: it looks through the table one by one.
function int InfoEntry(int ID)
{
    local int E;

    for (E = 0; E < InfoID.Length; E++)
        if (InfoID[E] == ID)
            return E;
    E = InfoID.Length;
    InfoID[E] = ID;
    InfoCountry[E] = "";
    InfoCell[E] = class'TeamBalanceFlags'.static.CellOf("");    // the UT2004 logo
    InfoRating[E] = "";
    InfoRewards[E] = "";
    InfoCaps[E] = 0;
    InfoKills[E] = 0;
    InfoMarks[E] = 0;
    InfoRewardN.Length = (E + 1) * 15;    // 15 counts of 0
    InfoRewardAny[E] = 0;
    return E;
}

// The table's PlayerIDs in order (InfoSortID) with their places
// (InfoSortE), for InfoFind - once the lists are read.
function SortInfo()
{
    local int i, j;

    InfoSortID.Length = 0;
    InfoSortE.Length = 0;
    for (i = 0; i < InfoID.Length; i++)
    {
        j = InfoSortID.Length;
        while (j > 0 && InfoSortID[j - 1] > InfoID[i])
            j--;
        InfoSortID.Insert(j, 1);
        InfoSortID[j] = InfoID[i];
        InfoSortE.Insert(j, 1);
        InfoSortE[j] = i;
    }
}

// Player ID's place in the table, or -1: halving the ordered IDs (a few
// steps for a full server), once for each row - each row then reads its
// player's entry (CellAt ...).
function int InfoFind(int ID)
{
    local int Lo, Hi, M;

    Lo = 0;
    Hi = InfoSortID.Length - 1;
    while (Lo <= Hi)
    {
        M = (Lo + Hi) / 2;
        if (InfoSortID[M] == ID)
            return InfoSortE[M];
        if (InfoSortID[M] < ID)
            Lo = M + 1;
        else
            Hi = M - 1;
    }
    return -1;
}

// From the table entry E (-1: none): the player's flag in the atlas (the
// UT2004 logo for none), rating as shown ("" = none), captures, enemy kills,
// and whether they have Mark (their reward counts: InfoRewardN).
function int CellAt(int E)
{
    if (E < 0)
        return class'TeamBalanceFlags'.static.CellOf("");
    return InfoCell[E];
}

function string RatingAt(int E)
{
    if (E < 0)
        return "";
    return InfoRating[E];
}

function int CapsAt(int E)
{
    if (E < 0)
        return 0;
    return InfoCaps[E];
}

function int KillsAt(int E)
{
    if (E < 0)
        return 0;
    return InfoKills[E];
}

function bool MarkAt(int E, byte Mark)
{
    return E >= 0 && (InfoMarks[E] & Mark) != 0;
}

// The biggest font size (WinMaxSize down to -4) at which the window fits
// above the game's own line with Rows rows of names and NLines lines under
// them; the timeline's fonts are those of MinStrip where that is bigger.
// Above WinBaseSize only while a row is at most WinMaxRowH of the screen's
// height: the game's fonts have fixed pixel sizes, the same from 1600 pixels
// wide up, so this keeps the text about the same part of any screen. Before
// the match the "Match Timeline Section" counts where it fits too (it never
// makes the names smaller: else it is left out).
function int FitSize(Canvas C, int Rows, int NLines, bool bStrip, int MinStrip)
{
    local int Size;
    local bool bLegend;

    for (Size = WinMaxSize; Size > -4; Size--)
    {
        if (Size > WinBaseSize && FontHeight(C, Size - 2) > C.ClipY * WinMaxRowH)
            continue;
        bLegend = Link.bShow && !bNoLegend && WindowHeight(C, Size, Max(Size, MinStrip), Rows, NLines, true) <= C.ClipY * (BottomY - TopY);
        if (WindowHeight(C, Size, Max(Size, MinStrip), Rows, NLines, bStrip || bLegend) <= C.ClipY * (BottomY - TopY))
            break;
    }
    return Size;
}

// The window's height with the fonts of Size, Rows rows of names and NLines
// lines under them, and with bStrip the timeline (or its section before the
// match) in the fonts of StripSize.
function float WindowHeight(Canvas C, int Size, int StripSize, int Rows, int NLines, bool bStrip)
{
    local float TitleYL, HeadYL, YL, Pad, Gap, H;

    TitleYL = FontHeight(C, Size);
    HeadYL = FontHeight(C, Size - 1);
    YL = FontHeight(C, Size - 2);
    Pad = YL * 0.6;
    Gap = Pad * 0.3;
    // title, time | names, underline | players | divider | bottom lines
    H = Pad + TitleYL + YL + Pad
      + HeadYL + Edge + Gap + Rows * YL + Gap
      + Pad * 0.7 + Edge
      + NLines * YL + Pad;
    if (bStrip)    // the timeline, its title and its divider
        H += FontHeight(C, StripSize - 2) * (StripRows + 1) + Pad * 0.7 + Edge;
    return H;
}

// A line's height in the HUD's font of Size (as GetFontSizeIndex picks it).
function float FontHeight(Canvas C, int Size)
{
    local float XL, YL;

    C.Font = ViewportOwner.Actor.myHUD.GetFontSizeIndex(C, Size);
    C.TextSize("Wg", XL, YL);
    return YL;
}

// The tallest of the game's menu fonts (2K4Fonts.Verdana8 to 34) no taller
// than H (the smallest if none; F if none loads): the HUD's fonts have a
// shadow drawn into their letters, which dark text on a light box shows as a
// smear; these have none.
function Font PlainFont(Canvas C, Font F, float H)
{
    local Font Try, Best;
    local float XL, YL;
    local int N;

    for (N = 8; N <= 34; N += 2)
    {
        Try = Font(DynamicLoadObject("2K4Fonts.Verdana" $ N, class'Font', true));
        if (Try == None)
            continue;
        C.Font = Try;
        C.TextSize("Wg", XL, YL);
        if (YL > H && Best != None)
            break;
        Best = Try;
    }
    C.Font = F;
    if (Best == None)
        return F;
    return Best;
}

// The colour for what comes next. (The display shows at once, no fade-in.)
function SetColor(Canvas C, byte R, byte G, byte B, byte A)
{
    C.SetDrawColor(R, G, B, A);
}

// A filled box in the current colour. (This, Tile and ShadowText also add
// what they draw to the drawing being kept, if any: Keep.)
function Box(Canvas C, float X, float Y, float W, float H)
{
    C.SetPos(X, Y);
    C.DrawTile(White, W, H, 0, 0, 8, 8);
    if (Keep != None)
        Keep.AddTile(C, White, X, Y, W, H, 0, 0, 8, 8);
}

// Part U, V (UL x VL) of picture M at X, Y, W x H, in the current colour.
function Tile(Canvas C, Material M, float X, float Y, float W, float H, float U, float V, float UL, float VL)
{
    C.SetPos(X, Y);
    C.DrawTile(M, W, H, U, V, UL, VL);
    if (Keep != None)
        Keep.AddTile(C, M, X, Y, W, H, U, V, UL, VL);
}

// A dashed line from X, W long and Edge thick, at Y, in the current colour:
// dashes Edge * 6 long every Edge * 10, or with bDots dots Edge * 2 long
// every Edge * 6 - as one tile of the repeating Dashes texture (rows 0-3
// the dashes, 4-7 the dots), not one box per dash.
function DashLine(Canvas C, float X, float Y, float W, bool bDots)
{
    if (W <= 0)
        return;
    if (bDots)
        Tile(C, DashTex, X, Y, W, Edge, 0, 5, W * 64 / (Edge * 6), 2);
    else
        Tile(C, DashTex, X, Y, W, Edge, 0, 1, W * 64 / (Edge * 10), 2);
}

// A frame Edge pixels wide just inside the box at X, Y (W x H).
function DrawFrame(Canvas C, float X, float Y, float W, float H)
{
    Box(C, X, Y, W, Edge);
    Box(C, X, Y + H - Edge, W, Edge);
    Box(C, X, Y + Edge, Edge, H - Edge * 2);
    Box(C, X + W - Edge, Y + Edge, Edge, H - Edge * 2);
}

// Text in the current colour, over a dark copy Edge pixels down and right,
// so it stays sharp over a bright map behind the see-through box - not on a
// box the game doesn't show through (bSolidBack), where it wouldn't show,
// nor in a crowded spectator view (bCrowded: many rows, smaller names, where
// the shadows cost more frame rate than they give), nor with bNoShadows (TeamsDisplay shadows, a test of what the shadows
// cost).
function ShadowText(Canvas C, string S, float X, float Y)
{
    local color Col;

    if (!bNoShadows && !bSolidBack && !bCrowded)
    {
        Col = C.DrawColor;
        C.SetDrawColor(0, 0, 0, byte(float(Col.A) * 0.8));
        C.SetPos(X + Edge, Y + Edge);
        C.DrawText(S);
        if (Keep != None)
            Keep.AddText(C, S, X + Edge, Y + Edge);
        C.DrawColor = Col;
    }
    C.SetPos(X, Y);
    C.DrawText(S);
    if (Keep != None)
        Keep.AddText(C, S, X, Y);
}

// Both teams from the game's player list, each by name (bByScore: by score,
// highest first, as the scoreboard has them - the spectator view - equal
// scores by name). Each name in capitals once (Key0, Key1), not at every
// comparison.
function SortTeams(GameReplicationInfo GRI, optional bool bByScore)
{
    local int i;
    local PlayerReplicationInfo PRI;

    Team0.Length = 0;
    Team1.Length = 0;
    Key0.Length = 0;
    Key1.Length = 0;
    for (i = 0; i < GRI.PRIArray.Length; i++)
    {
        PRI = GRI.PRIArray[i];
        if (PRI == None || PRI.bOnlySpectator || PRI.Team == None)
            continue;
        if (PRI.Team.TeamIndex == 0)
            AddSorted(Team0, Key0, PRI, bByScore);
        else if (PRI.Team.TeamIndex == 1)
            AddSorted(Team1, Key1, PRI, bByScore);
    }
}

function AddSorted(out array<PlayerReplicationInfo> List, out array<string> Keys, PlayerReplicationInfo PRI,
                   bool bByScore)
{
    local int i;
    local string Key;

    Key = Caps(PRI.PlayerName);
    for (i = 0; i < List.Length; i++)
    {
        if (bByScore && PRI.Score != List[i].Score)
        {
            if (PRI.Score > List[i].Score)
                break;
        }
        else if (Key < Keys[i])
            break;
    }
    List.Insert(i, 1);
    List[i] = PRI;
    Keys.Insert(i, 1);
    Keys[i] = Key;
}

// Spectating during the match (SpectatorView; off until shown with !teams):
// the teams in the top corners, Red left and Blue right (DrawSpecPanel), the
// match timeline along the bottom, just above the game's spectator bar
// (SpecBarTop), each on a box, so the game shows between them, and the chat
// between Red's panel and the timeline (TakeChat). Everything grows with the
// screen and shrinks with more players:
//   - the timeline: the biggest fonts with which it is at most SpecStripMaxH
//     of the screen's height and leaves room for the panels with NormalRows
//     players a team (more make only the panels smaller);
//   - the panels: the biggest fonts (up to SpecBaseSize, or bigger while a
//     row is at most SpecMaxRowH of the screen's height: only on screens
//     taller than 1440) with which the longest name fits the panel's width
//     and the panel leaves room above the timeline for SpecChatMin lines of
//     chat in the names' font. At the smallest, the timeline gets smaller
//     too.
function DrawSpectatorView(Canvas C, PlayerController PC)
{
    local float PW, PanelTop, StripW, StripTop, StripBottom, X, SPad;
    local int Size, SSize, Rows;

    SortTeams(PC.GameReplicationInfo, true);
    Rows = Max(Max(Team0.Length, Team1.Length), 1);
    PW = FMin(C.ClipX, C.ClipY * 16 / 9) * SpecPanelW;    // as on a 16:9 screen of this height at most (ultra-wide)
    PanelTop = C.ClipY * SpecTopY;
    StripBottom = SpecBarTop(C, PC) - Edge * 3;
    // the sizes, their fonts and heights: again when the screen or the rows
    // change, and every second (the names' widths), not every frame
    if (C.ClipX != SpecLayClipX || C.ClipY != SpecLayClipY || Rows != SpecLayRows
        || PC.Level.TimeSeconds - SpecLayTime > 1.0 || PC.Level.TimeSeconds < SpecLayTime)
    {
        SpecLayClipX = C.ClipX;
        SpecLayClipY = C.ClipY;
        SpecLayRows = Rows;
        SpecLayTime = PC.Level.TimeSeconds;
        for (SSize = SpecMaxSize; SSize > -5; SSize--)
            if (SpecStripH(C, SSize) <= C.ClipY * SpecStripMaxH
                && SpecFits(C, SSize, Min(Rows, NormalRows), StripBottom - SpecStripH(C, SSize) - PanelTop))
                break;
        for (Size = SpecMaxSize; Size > -5; Size--)
            if ((Size <= SpecBaseSize || FontHeight(C, Size - 2) <= C.ClipY * SpecMaxRowH) && SpecNamesFit(C, Size, PW)
                && SpecFits(C, Size, Rows, StripBottom - SpecStripH(C, SSize) - PanelTop))
                break;
        while (SSize > -5 && !SpecFits(C, Size, Rows, StripBottom - SpecStripH(C, SSize) - PanelTop))
            SSize--;
        SpecLaySize = Size;
        SpecLaySSize = SSize;
        SpecHeadFont   = PC.myHUD.GetFontSizeIndex(C, Size - 1);
        SpecRowFont    = PC.myHUD.GetFontSizeIndex(C, Size - 2);
        SpecSmallFont  = PC.myHUD.GetFontSizeIndex(C, Size - 3);
        SpecSRowFont   = PC.myHUD.GetFontSizeIndex(C, SSize - 2);    // the strip's
        SpecSSmallFont = PC.myHUD.GetFontSizeIndex(C, SSize - 3);
        SpecSTinyFont  = PC.myHUD.GetFontSizeIndex(C, SSize - 4);
        SpecHeadYL = FontHeight(C, Size - 1);
        SpecYL = FontHeight(C, Size - 2);
        SpecSYL = FontHeight(C, SSize - 2);
        SpecPH = SpecPanelH(C, Size, Rows);
        SpecStripHt = SpecStripH(C, SSize);
    }
    SPad = SpecSYL * 0.4;
    StripTop = StripBottom - SpecStripHt;

    bCrowded = Rows > SpecShadowRows;    // many players: no text shadows in the panels
    DrawSpecPanels(C, PC, PW, PanelTop);

    Team0.Length = 0;    // no player pointers kept between frames
    Team1.Length = 0;

    // the logo where the game shows "VS" between the team scores
    ShowVersusLogo(PC);

    // the timeline strip: its title, the timeline, on a solid box, from Red's
    // panel's left edge to Blue's right one (how to show or hide this view: the
    // server says in chat each time the player starts spectating:
    // MutTeamBalance.HintSpecView). Only
    // once the server has sent the timeline (within 2 s of the start): till
    // then no strip, and the chat and the game's messages stay where the HUD
    // puts them.
    if (Link.TLNow <= 0)
        return;
    X = C.ClipX * SpecMargin;
    StripW = C.ClipX * (1 - SpecMargin * 2);
    bSolidBack = true;    // the tab and the strip are solid: no text shadows
    if (HUDShowsViewing(PC))    // the game writes "Now viewing" at the right: a tab over it, on the strip
        DrawViewingTab(C, PC, StripTop, X + StripW, SPad, SpecSSmallFont);
    SetColor(C, 0, 0, 0, 255);
    Box(C, X, StripTop, StripW, SpecStripHt);
    SetColor(C, 255, 255, 255, 120);
    DrawFrame(C, X, StripTop, StripW, SpecStripHt);
    DrawTimeline(C, X + SPad, StripTop + SPad, StripW - SPad * 2, SpecSYL, SpecSTinyFont, SpecStripHt - SPad * 2);    // its title in its top line
    bSolidBack = false;
    // the chat from half a row under Red's panel down to the strip, in the
    // names' font: as many lines as fit there
    TakeChat(C, PC, StripTop - SPad, SpecRowFont,
        Clamp(int((StripTop - SPad - PanelTop - SpecPH - SpecYL * 0.5) / SpecYL) - 1, 1, SpecChatLines));
    LiftMessages(C, PC, StripTop - SPad);
}

// The height of a spectator view panel with the fonts of Size and Rows
// players: header, underline, the column labels, the players, padding.
function float SpecPanelH(Canvas C, int Size, int Rows)
{
    local float YL;

    YL = FontHeight(C, Size - 2);
    return YL * 0.4 + FontHeight(C, Size - 1) + Edge + YL * 0.8 + Rows * YL + YL * 0.4;
}

// The height of the spectator view's timeline strip with the fonts of Size:
// a row for its title (in the timeline's top line, the chart taller by
// what it leaves), the timeline, padding.
function float SpecStripH(Canvas C, int Size)
{
    return FontHeight(C, Size - 2) * (StripRows + 1.8);
}

// Whether a spectator view panel with the fonts of Size and Rows players
// fits in Room (from the panels' top to the strip's top) with the chat under
// it: half a row, SpecChatMin lines in the names' font, the typing line.
function bool SpecFits(Canvas C, int Size, int Rows, float Room)
{
    return SpecPanelH(C, Size, Rows) + FontHeight(C, Size - 2) * (SpecChatMin + 1.5) <= Room;
}

// Whether the longest name of this frame's players (Team0, Team1) fits a
// spectator view panel W wide with the fonts of Size: padding, the flag, the
// name, a gap and the score, kills and deaths columns, as DrawSpecPanel has
// them. (Rewards after a name are fitted into what the name leaves.)
function bool SpecNamesFit(Canvas C, int Size, float W)
{
    local float YL, NameW, NumW, XL, TL;
    local int i;

    YL = FontHeight(C, Size - 2);    // in the names' font from here
    for (i = 0; i < Team0.Length + Team1.Length; i++)
    {
        if (i < Team0.Length)
            C.TextSize(NoColors(Team0[i].PlayerName), XL, TL);
        else
            C.TextSize(NoColors(Team1[i - Team0.Length].PlayerName), XL, TL);
        NameW = FMax(NameW, XL);
    }
    C.Font = ViewportOwner.Actor.myHUD.GetFontSizeIndex(C, Size - 3);
    C.TextSize(" Score", NumW, TL);
    return YL * 0.8 + YL * 1.1 + NameW + NumW * 2.4 <= W;
}

// Whether the game draws the viewed player's own HUD this frame - following
// a player in first person (HUD.PostRender: else the spectator bar) - and
// with it "Now viewing" and their name at the right (HudCDeathMatch
// .DrawHudPassC).
function bool HUDShowsViewing(PlayerController PC)
{
    local HUD H;

    H = PC.myHUD;
    return H.PawnOwner != None && H.PawnOwnerPRI != None && H.PawnOwner != PC.Pawn
        && !(PC.IsSpectating() && PC.bBehindView);
}

// Following a player in first person, the game writes "Now viewing" at the
// right of the screen, the player's name under it in its medium font, from
// 0.68 of the screen's height, ending at 79/80 of its width, at least 0.15
// of it wide (HudCDeathMatch.DrawHudPassC) - where the strip would be. A tab
// of this view covers it, standing on the strip's right end (Right, Bottom:
// the strip's top), with "Now viewing" small and grey and the name in gold
// (as the player's row in the panels), in the game's medium font as before,
// then their country in grey if it is known ("Faraleth [IS]"; the tab grows
// to the left for it): drawn before the strip, which covers whatever of the
// game's text is lower down.
function DrawViewingTab(Canvas C, PlayerController PC, float Bottom, float Right, float Pad, Font SmallFont)
{
    local float XL, SH, NH, NXL, CXL, Left, Top, NX;
    local string Name, Code;
    local Font NameFont;
    local int E;

    Name = PC.myHUD.PawnOwnerPRI.PlayerName;
    E = InfoFind(PC.myHUD.PawnOwnerPRI.PlayerID);
    if (E >= 0 && InfoCountry[E] != "")    // the server sends only known countries
        Code = " [" $ Caps(InfoCountry[E]) $ "]";
    NameFont = PC.myHUD.GetMediumFontFor(C);    // the game's, as it writes the name
    C.Font = NameFont;
    C.TextSize(NoColors(Name), NXL, NH);
    if (Code != "")
        C.TextSize(Code, CXL, XL);
    C.Font = SmallFont;
    C.TextSize("Now viewing", XL, SH);
    Left = FMin(C.ClipX * 79 / 80 - FMax(NXL + CXL, C.ClipX * 0.15), Right - FMax(XL, NXL + CXL) - Pad * 2) - Pad;
    Top = FMin(C.ClipY * 0.68 - Pad, Bottom - SH - NH - Pad * 2);
    SetColor(C, 0, 0, 0, 255);
    Box(C, Left, Top, Right - Left, Bottom - Top + Edge);
    SetColor(C, 255, 255, 255, 120);
    DrawFrame(C, Left, Top, Right - Left, Bottom - Top + Edge);
    // both centred in the tab (the name with its country)
    C.Font = SmallFont;
    SetColor(C, 150, 150, 150, 255);
    ShadowText(C, "Now viewing", (Left + Right - XL) / 2, Top + (Bottom - Top - SH - NH) / 2);
    C.Font = NameFont;
    NX = (Left + Right - NXL - CXL) / 2;
    SetColor(C, 240, 180, 30, 255);    // gold, as the player's row
    ShadowText(C, NoColors(Name), NX, Top + (Bottom - Top - SH - NH) / 2 + SH);
    if (Code != "")
    {
        SetColor(C, 150, 150, 150, 255);
        ShadowText(C, Code, NX + NXL, Top + (Bottom - Top - SH - NH) / 2 + SH);
    }
}

// While the spectator view shows: the logo (while balancing is off, the
// "no" sign, as in the window's corners) where the game shows "VS" between
// the team scores - its own symbol (HudCTeamDeathMatch.VersusSymbol), given
// the logo's picture, so the game places and sizes it with its HUD. Put back
// when the view hides (HideVersusLogo).
function ShowVersusLogo(PlayerController PC)
{
    local HudCTeamDeathMatch H;

    H = HudCTeamDeathMatch(PC.myHUD);
    if (H == None)
        return;
    if (!bVersusSet)
    {
        SavedVersus = H.VersusSymbol;
        bVersusSet = true;
    }
    H.VersusSymbol.WidgetTexture = LogoTex;
    H.VersusSymbol.TextureCoords.X1 = 0;
    if (Link.bBalancingOff)
        H.VersusSymbol.TextureCoords.X1 = 128;
    H.VersusSymbol.TextureCoords.X2 = H.VersusSymbol.TextureCoords.X1 + 128;
    H.VersusSymbol.TextureCoords.Y1 = 0;
    H.VersusSymbol.TextureCoords.Y2 = 128;
    H.VersusSymbol.TextureScale = VersusLogoScale;
    H.VersusSymbol.OffsetY = VersusLogoOffsetY;
}

// The game's "VS" back (ShowVersusLogo).
function HideVersusLogo(PlayerController PC)
{
    if (!bVersusSet)
        return;
    bVersusSet = false;
    if (PC != None && HudCTeamDeathMatch(PC.myHUD) != None)
        HudCTeamDeathMatch(PC.myHUD).VersusSymbol = SavedVersus;
}

// The top of what the game draws at the bottom of a spectator's screen
// (HudCDeathMatch.DrawSpectatingHud): its bar, 8 pixels up from the bottom
// and as high as a line of its medium font and one of its console font, and
// above it, while following a player, a line in the console font, 3 pixels
// up.
function float SpecBarTop(Canvas C, PlayerController PC)
{
    local float XL, MedH, ConH;

    C.Font = PC.myHUD.GetMediumFontFor(C);
    C.StrLen("W", XL, MedH);
    C.Font = PC.myHUD.GetConsoleFont(C);
    C.StrLen("W", XL, ConH);
    return C.ClipY - 8 - MedH - ConH - 3 - ConH;
}

// While the spectator view shows: the game's killing-spree and First Blood
// messages, centred at 0.83 of the screen's height (LocalMessage.PosY),
// behind the timeline strip, centred just above it instead, their bottom at
// Bottom even in their biggest font (2: the player being watched, plus the
// HUD's MessageFontOffset, as HudBase.LayoutMessage picks it). Their
// classes' own place is moved while the view shows, and put back when it
// hides (DropMessages); a message already up stays where it is.
function LiftMessages(Canvas C, PlayerController PC, float Bottom)
{
    local float S, XL, YL, PosY;

    if (!bLifted)
    {
        SpreePosY = class'KillingSpreeMessage'.default.PosY;
        BloodPosY = class'FirstBloodMessage'.default.PosY;
        bLifted = true;
    }
    S = PC.myHUD.HudCanvasScale;    // as HudBase.GetScreenCoords places it
    C.Font = PC.myHUD.GetFontSizeIndex(C, 2 + PC.myHUD.MessageFontOffset);
    C.TextSize("Wg", XL, YL);
    PosY = (Bottom - YL / 2 - (1 - S) / 2 * C.ClipY) / (S * C.ClipY);
    class'KillingSpreeMessage'.default.PosY = FMin(SpreePosY, PosY);
    class'FirstBloodMessage'.default.PosY = FMin(BloodPosY, PosY);
}

// The killing-spree and First Blood messages' own place back (LiftMessages).
function DropMessages()
{
    if (!bLifted)
        return;
    class'KillingSpreeMessage'.default.PosY = SpreePosY;
    class'FirstBloodMessage'.default.PosY = BloodPosY;
    bLifted = false;
}

// While the spectator view shows, it draws the chat and kill messages
// itself, MaxLines at most (up to SpecChatLines) in ChatFont, ending just
// above Bottom (the timeline), with the typing prompt under them as the HUD
// draws it, in three groups (ChatKindOf): at the bottom the talk, the newest
// up to half the lines, which stays for the server's TalkSeconds (30) unless
// newer talk pushes it out first; over it
// the mutator's own lines ("[TB] ..."), the newest in the rest; at the top
// the kills and other events in what is left, the newest. Those two last
// SpecChatExtra longer than in the game. The lines come from the HUD
// (CollectChat). RestoreChat gives them back when the view hides; nothing is
// saved.
function TakeChat(Canvas C, PlayerController PC, float Bottom, Font ChatFont, int MaxLines)
{
    local HUD H;
    local Console Con;
    local int i, Kind, NEvents, NTB, NTalk, ShowEvents, ShowTB, ShowTalk, Skip[3];
    local float X, Y, XL, YL;

    if (!CollectChat(PC, NEvents, NTB, NTalk))
        return;
    H = PC.myHUD;

    // shown: the newest talk at the bottom, up to half the lines, the newest
    // [TB] lines over it in the rest, the newest events over them in what is
    // left, each group oldest first, from the HUD's left edge; a line under
    // them for the typing prompt
    ShowTalk = Min(NTalk, Max(MaxLines / 2, 1));
    ShowTB = Min(NTB, Max(MaxLines - ShowTalk, 0));
    ShowEvents = Min(NEvents, Max(MaxLines - ShowTalk - ShowTB, 0));
    Skip[KindEvent] = NEvents - ShowEvents;
    Skip[KindTB] = NTB - ShowTB;
    Skip[KindTalk] = NTalk - ShowTalk;
    C.Font = ChatFont;
    C.TextSize("A", XL, YL);
    X = ChatPosXOf(C, H);
    Y = Bottom - YL * (ShowEvents + ShowTB + ShowTalk + 1);
    for (Kind = 0; Kind < 3; Kind++)    // the groups from the top: KindEvent, KindTB, KindTalk
        for (i = 0; i < ChatText.Length; i++)
        {
            if (ChatKind[i] != Kind)
                continue;
            if (Skip[Kind] > 0)
            {
                Skip[Kind]--;
                continue;
            }
            C.SetPos(X, Y);
            C.DrawColor = ChatColor[i];
            C.DrawText(ChatText[i], false);
            Y += YL;
        }
    Con = PC.Player.Console;
    if (Con != None && Con.bTyping)    // as HUD.DrawTypingPrompt
    {
        C.DrawColor = H.ConsoleColor;
        C.SetPos(X, Bottom - YL);
        C.DrawTextClipped("(>" @ Left(Con.TypedStr, Con.TypedStrPos) $ Chr(4)
            $ Eval(Con.TypedStrPos < Len(Con.TypedStr), Mid(Con.TypedStr, Con.TypedStrPos), "_"), true);
    }
}

// The HUD's new chat lines into the view's list (also while the scoreboard
// hides the view for a moment, so none is lost or given back): the HUD
// keeps collecting them in its slots (as many as the player's chat lines,
// HUD.ConsoleMessageCount, which the view leaves alone: it is saved with the
// HUD's settings, and the chat window sets it to 0 while open), and each new
// one is taken from there - copied here once, with its colour and its time
// to go, and its slot emptied - so the HUD has nothing to draw (its typing
// prompt is out of sight above the screen: ConsoleMessagePosY, which is not
// saved) and nothing is compared every frame. Then the list is trimmed to
// the newest talk (SpecChatLines / 2 lines, for TalkSeconds) and the [TB]
// lines and events still in the game, or a little longer (SpecChatLines of
// each at most),
// counted in NEvents, NTB and NTalk. False without a HUD.
function bool CollectChat(PlayerController PC, out int NEvents, out int NTB, out int NTalk)
{
    local HUD H;
    local int i, j;

    H = PC.myHUD;
    if (H == None)
        return false;
    if (!bChatTaken)
    {
        ChatPosY = H.ConsoleMessagePosY;
        bChatTaken = true;
    }
    H.ConsoleMessagePosY = -1.0;    // its typing prompt above the screen

    // the HUD's new lines, oldest first (a taken slot has no time left: 0;
    // one the HUD emptied itself has no text)
    for (i = 0; i < 8; i++)
    {
        if (H.TextMessages[i].MessageLife <= 0 || H.TextMessages[i].Text == "")
            continue;
        j = ChatText.Length;
        ChatText[j] = H.TextMessages[i].Text;
        ChatColor[j] = H.TextMessages[i].TextColor;
        ChatLife[j] = H.TextMessages[i].MessageLife;
        ChatKind[j] = ChatKindOf(ChatText[j], H.TextMessages[i].PRI);
        if (ChatKind[j] == KindTalk)    // talk: the server's time for it here (at least the game's)
            ChatLife[j] = PC.Level.TimeSeconds + FMax(Link.TalkSeconds, SpecTalkBack);
        H.TextMessages[i].Text = "";
        H.TextMessages[i].MessageLife = 0;
    }
    NEvents = 0;
    NTB = 0;
    NTalk = 0;
    for (i = ChatText.Length - 1; i >= 0; i--)    // newest first
    {
        if (ChatKind[i] == KindTalk && NTalk < SpecChatLines / 2 && ChatLife[i] >= PC.Level.TimeSeconds)
            NTalk++;
        else if (ChatKind[i] == KindTB && NTB < SpecChatLines && ChatLife[i] + SpecChatExtra >= PC.Level.TimeSeconds)
            NTB++;
        else if (ChatKind[i] == KindEvent && NEvents < SpecChatLines && ChatLife[i] + SpecChatExtra >= PC.Level.TimeSeconds)
            NEvents++;
        else
            DropChatLines(i, 1);
    }
    return true;
}

// The chat's left edge, as HUD.DisplayMessages places it.
static function float ChatPosXOf(Canvas C, HUD H)
{
    return H.ConsoleMessagePosX * H.HudCanvasScale * C.SizeX + (1.0 - H.HudCanvasScale) / 2 * C.SizeX;
}

// The chat back to the HUD (CollectChat) when the view hides: its typing
// prompt where it was, and as many lines as the player's chat shows - the
// view's newest, each with the time it has left in the game (an event
// already past it goes at once; the talk the view kept gets the game's time
// for talk again, SpecTalkBack, or what it had left here if less), so the
// chat goes on from what the view showed. The view starts its own list again next time (taking them back).
function RestoreChat(PlayerController PC)
{
    local HUD H;
    local int i, n, k;

    if (!bChatTaken)
        return;
    bChatTaken = false;
    if (PC == None || PC.myHUD == None)
        return;
    H = PC.myHUD;
    H.ConsoleMessagePosY = ChatPosY;
    n = Min(Min(H.ConsoleMessageCount, 8), ChatText.Length);
    for (i = 0; i < 8; i++)
    {
        if (i < n)
        {
            k = ChatText.Length - n + i;
            H.TextMessages[i].Text = ChatText[k];
            H.TextMessages[i].TextColor = ChatColor[k];
            H.TextMessages[i].MessageLife = ChatLife[k];
            if (ChatKind[k] == KindTalk)
                H.TextMessages[i].MessageLife = FMin(ChatLife[k], PC.Level.TimeSeconds + SpecTalkBack);
            H.TextMessages[i].PRI = None;
        }
        else
        {
            H.TextMessages[i].Text = "";
            H.TextMessages[i].MessageLife = 0;
        }
    }
    DropChatLines(0, ChatText.Length);
}

// Count lines of the spectator view's chat from line i on gone.
function DropChatLines(int i, int Count)
{
    ChatText.Remove(i, Count);
    ChatColor.Remove(i, Count);
    ChatLife.Remove(i, Count);
    ChatKind.Remove(i, Count);
}

// The group chat line S (with the player the HUD keeps for it, PRI) goes in
// (TakeChat): talk (IsTalk), one of the mutator's own (no player, and the
// server's ChatPrefix in front as Prefixed puts it: "[TB] ..."), or a kill
// or other event. Without a prefix the mutator's lines count as events.
function byte ChatKindOf(string S, PlayerReplicationInfo PRI)
{
    if (IsTalk(S, PRI))
        return KindTalk;
    if (PRI == None && Link != None && Link.ChatPrefix != ""
        && Left(S, Len(Link.ChatPrefix) + 1) == (Link.ChatPrefix $ " "))    // ("==" binds before "$")
        return KindTB;
    return KindEvent;
}

// Whether chat line S is talk said by PRI - "Name: ..." or "Name(Location):
// ...", as the HUD writes it (colour codes left out: UTComp's coloured names
// have them) - and not a kill or other event (their player is the killer,
// but they read "Name killed ..." or start with the victim).
static function bool IsTalk(string S, PlayerReplicationInfo PRI)
{
    local string Start;

    if (PRI == None)
        return false;
    Start = Left(NoColors(S), Len(PRI.PlayerName) + 1);
    return Start == (PRI.PlayerName $ ":") || Start == (PRI.PlayerName $ "(");    // ("==" binds before "$")
}

// Both teams' panels (DrawSpecPanel), PW wide from Top: drawn again as they
// were (PanelDrawing) while nothing on them has changed - the same players
// in the same order with the same names, scores and deaths, the same lists
// from the server (flags, captures, rewards, kills), team scores, player
// being watched, place and fonts - and worked out again, and kept, when
// something has (a kill, a capture, a join ...).
function DrawSpecPanels(Canvas C, PlayerController PC, float PW, float Top)
{
    local PanelSource From;
    local PlayerReplicationInfo PRI;
    local bool bSame;
    local int i, n;

    From.ClipX = C.ClipX;
    From.PW = PW;
    From.Top = Top;
    From.PH = SpecPH;
    From.YL = SpecYL;
    From.HeadYL = SpecHeadYL;
    From.Pad = SpecYL * 0.4;
    From.Edge = Edge;
    From.HeadF = SpecHeadFont;
    From.RowF = SpecRowFont;
    From.SmallF = SpecSmallFont;
    From.Infos = InfoReads;
    From.bFlags = Link.bFlags;
    From.bShadows = !bNoShadows && !bCrowded;
    From.Watched = -1;
    if (Pawn(PC.ViewTarget) != None && Pawn(PC.ViewTarget).PlayerReplicationInfo != None)
        From.Watched = Pawn(PC.ViewTarget).PlayerReplicationInfo.PlayerID;
    if (PC.GameReplicationInfo.Teams[0] != None)
        From.Score0 = PC.GameReplicationInfo.Teams[0].Score;
    if (PC.GameReplicationInfo.Teams[1] != None)
        From.Score1 = PC.GameReplicationInfo.Teams[1].Score;
    From.N0 = Team0.Length;
    From.N1 = Team1.Length;
    n = Team0.Length + Team1.Length;
    bSame = PanelDrawing != None && From == PanelDrawnFrom && PanelID.Length == n;
    for (i = 0; bSame && i < n; i++)
    {
        if (i < Team0.Length)
            PRI = Team0[i];
        else
            PRI = Team1[i - Team0.Length];
        bSame = PanelID[i] == PRI.PlayerID && PanelScore[i] == PRI.Score && PanelDeaths[i] == PRI.Deaths
            && PanelName[i] == PRI.PlayerName;
    }
    if (bSame)
    {
        PanelDrawing.Draw(C);
        return;
    }
    PanelDrawnFrom = From;
    PanelID.Length = n;
    PanelScore.Length = n;
    PanelDeaths.Length = n;
    PanelName.Length = n;
    for (i = 0; i < n; i++)
    {
        if (i < Team0.Length)
            PRI = Team0[i];
        else
            PRI = Team1[i - Team0.Length];
        PanelID[i] = PRI.PlayerID;
        PanelScore[i] = PRI.Score;
        PanelDeaths[i] = PRI.Deaths;
        PanelName[i] = PRI.PlayerName;
    }
    if (PanelDrawing == None)
        PanelDrawing = new class'TeamBalanceDrawList';
    PanelDrawing.Clear();
    Keep = PanelDrawing;
    DrawSpecPanel(C, PC, 0, C.ClipX * SpecMargin, Top, PW, SpecPH, SpecYL, SpecHeadYL, From.Pad, SpecHeadFont,
        SpecRowFont, SpecSmallFont);
    DrawSpecPanel(C, PC, 1, C.ClipX * (1 - SpecMargin) - PW, Top, PW, SpecPH, SpecYL, SpecHeadYL, From.Pad,
        SpecHeadFont, SpecRowFont, SpecSmallFont);
    Keep = None;
}

// One team's panel in the spectator view (T 0 = Red, 1 = Blue), at X, Y (W x
// H): "Red (6)" and the team's score over a line in its colour, then a row
// for each player by score: flag, name (gold for the player being watched),
// capture flags and rewards, then score, kills and deaths in columns.
function DrawSpecPanel(Canvas C, PlayerController PC, int T, float X, float Y, float W, float H, float YL, float HeadYL,
                       float Pad, Font HeadFont, Font RowFont, Font SmallFont)
{
    local PlayerReplicationInfo PRI, Watched;
    local float NumW, XS, XK, XD, NX, RY, XL, TL, MarksXL, CapsW, RewRoom;
    local int i, N, NCaps, E;
    local string Name;

    if (T == 0)
        N = Team0.Length;
    else
        N = Team1.Length;
    if (Pawn(PC.ViewTarget) != None)
        Watched = Pawn(PC.ViewTarget).PlayerReplicationInfo;

    // box, team tint, frame
    SetColor(C, 0, 0, 0, 150);
    Box(C, X, Y, W, H);
    if (T == 0)
        SetColor(C, 255, 40, 40, 28);
    else
        SetColor(C, 40, 100, 255, 28);
    Box(C, X, Y, W, H);
    SetColor(C, 255, 255, 255, 120);
    DrawFrame(C, X, Y, W, H);

    // "Red (6)", the team's score at the right, the line under them
    C.Font = HeadFont;
    TeamColor(C, T);
    if (T == 0)
        ShadowText(C, "Red (" $ N $ ")", X + Pad, Y + Pad);
    else
        ShadowText(C, "Blue (" $ N $ ")", X + Pad, Y + Pad);
    if (PC.GameReplicationInfo.Teams[T] != None)
        DrawRight(C, string(int(PC.GameReplicationInfo.Teams[T].Score)), X + W - Pad, Y + Pad);
    Box(C, X + Pad, Y + Pad + HeadYL, W - Pad * 2, Edge);

    // the columns, right-aligned: deaths at the right edge, then kills, then score
    C.Font = SmallFont;
    C.TextSize(" Score", NumW, TL);
    XD = X + W - Pad;
    XK = XD - NumW * 0.7;
    XS = XK - NumW * 0.7;
    RY = Y + Pad + HeadYL + Edge;
    SetColor(C, 150, 150, 150, 255);
    DrawRight(C, "Score", XS, RY);
    DrawRight(C, "K", XK, RY);
    DrawRight(C, "D", XD, RY);
    RY += YL * 0.8;

    for (i = 0; i < N; i++)
    {
        if (T == 0)
            PRI = Team0[i];
        else
            PRI = Team1[i];
        if (PRI == Watched)    // the player being watched: the row lit in the team colour, a gold bar at its left
        {
            if (T == 0)
                SetColor(C, 255, 60, 60, 75);
            else
                SetColor(C, 60, 120, 255, 75);
            Box(C, X + Edge, RY + i * YL, W - Edge * 2, YL);
            SetColor(C, 240, 180, 30, 255);
            Box(C, X + Edge, RY + i * YL, Edge * 3, YL);
        }
        else if (i - (i / 2) * 2 == 1)    // every other row a shade lighter (no int % in UnrealScript)
        {
            SetColor(C, 255, 255, 255, 14);
            Box(C, X + Edge, RY + i * YL, W - Edge * 2, YL);
        }
        NX = X + Pad;
        E = InfoFind(PRI.PlayerID);    // the player's entry in the table (flag, captures, rewards, kills)
        if (Link.bFlags)
            NX += DrawFlag(C, CellAt(E), NX, RY + i * YL, YL);
        NCaps = CapsAt(E);
        // the rewards fit in what the name leaves (RewardRoom), the lowest
        // left out first; the name then gets what they leave
        CapsW = CapFlags(C, NCaps, 0, 0, YL, SmallFont, false);
        RewRoom = FMax(RewardRoom(C, NoColors(PRI.PlayerName), XS - NumW - NX, RowFont) - CapsW, 1.0);
        MarksXL = CapsW + RewardBadges(C, E, 0, 0, YL, SmallFont, false, RewRoom);
        C.Font = RowFont;
        Name = Fit(C, NoColors(PRI.PlayerName), XS - NumW - NX - MarksXL);
        if (PRI == Watched)
            SetColor(C, 240, 180, 30, 255);    // gold: the player being watched
        else
            TeamColor(C, T);
        ShadowText(C, Name, NX, RY + i * YL);
        C.TextSize(Name, XL, TL);
        NX += XL;
        if (NCaps > 0)
            NX += CapFlags(C, NCaps, NX, RY + i * YL, YL, SmallFont, true);
        RewardBadges(C, E, NX, RY + i * YL, YL, SmallFont, true, RewRoom);
        // score, kills (the server's count) and deaths
        C.Font = SmallFont;
        C.TextSize("0", XL, TL);
        SetColor(C, 230, 230, 230, 255);
        DrawRight(C, string(int(PRI.Score)), XS, RY + i * YL + (YL - TL) * 0.75);
        SetColor(C, 190, 190, 190, 255);
        DrawRight(C, string(KillsAt(E)), XK,
            RY + i * YL + (YL - TL) * 0.75);
        DrawRight(C, string(int(PRI.Deaths)), XD, RY + i * YL + (YL - TL) * 0.75);
    }
}

// A team's colour for its name and lines: as "Red (4)" / "Blue (4)".
function TeamColor(Canvas C, int T)
{
    if (T == 0)
        SetColor(C, 255, 80, 80, 255);
    else
        SetColor(C, 90, 150, 255, 255);
}

// The lines under the teams, and what each is (Kinds): 0 = the server's
// line(s) for this player (Hint), 1 = the lines for everyone (Note), 2 =
// that this player is ready, 3 = how to close it, 4 = how to ready up, 5 =
// that this player is spectating, 6 = how to respawn (pinned, dead), 7 =
// (under 2) how to hide the teams. After the match only how to close it.
function FooterLines(PlayerController PC, out array<string> Lines, out array<byte> Kinds)
{
    local bool bEnded;
    local array<string> Part;
    local string S;
    local int i;

    Lines.Length = 0;
    Kinds.Length = 0;
    bEnded = MatchEnded(PC);
    if (!bEnded)
    {
        AddLines(Link.Hint, 0, Lines, Kinds);
        AddLines(Link.Note, 1, Lines, Kinds);
    }
    else
        AddLines(Link.TLNote, 1, Lines, Kinds);    // under the timeline: moves, biggest gap
    if (!Link.bShow)    // during and after the match: how to close it (DrawPartLine)
    {
        // pinned and dead: respawning hides the teams; how to respawn, as
        // the game says at the bottom of the screen
        if (!bEnded && bPinned && PC.PlayerReplicationInfo != None && !PC.PlayerReplicationInfo.bOnlySpectator)
        {
            AddLines("Press [" $ FireKey $ "] to respawn.", 6, Lines, Kinds);    // as ReadyParts
            return;
        }
        CloseParts(PC, Part);
        S = "";
        for (i = 0; i < Part.Length; i++)
            S = S $ Part[i];
        AddLines(S, 3, Lines, Kinds);
    }
    else if (PC.PlayerReplicationInfo == None || PC.PlayerReplicationInfo.bOnlySpectator)
        AddLines("You are spectating.", 5, Lines, Kinds);
    else if (PC.PlayerReplicationInfo.bReadyToPlay)
    {
        AddLines("You are ready - Waiting for the other players.", 2, Lines, Kinds);    // as ReadyParts
        AddLines("[" $ FireKey $ "] to hide the teams.", 7, Lines, Kinds);
    }
    else
        AddLines("[" $ FireKey $ "] to ready-up.", 4, Lines, Kinds);    // as ReadyParts
}

// S split at Chr(10), with "[AltFire]" turned into the player's own key.
function AddLines(string S, byte Kind, out array<string> Lines, out array<byte> Kinds)
{
    local string Part;
    local int i;

    while (S != "")
    {
        i = InStr(S, Chr(10));
        if (i < 0)
        {
            Part = S;
            S = "";
        }
        else
        {
            Part = Left(S, i);
            S = Mid(S, i + 1);
        }
        if (Part == "")
            continue;
        Lines[Lines.Length] = Repl(Part, "[AltFire]", "[" $ AltFireKey $ "]");
        Kinds[Kinds.Length] = Kind;
    }
}

// The map's title, as the scoreboard shows it; its file name if it has none.
function string MapName(PlayerController PC)
{
    local string S;

    S = PC.Level.Title;
    if (S == "" || S ~= "Untitled")
        S = PC.GetURLMap();
    return S;
}

// After the match: "Red wins the match, 3 to 1." Win = the winning team
// (255: none).
function string ResultText(GameReplicationInfo GRI, out byte Win)
{
    local int S0, S1;

    Win = 255;
    if (GRI.Teams[0] != None)
        S0 = int(GRI.Teams[0].Score);
    if (GRI.Teams[1] != None)
        S1 = int(GRI.Teams[1].Score);
    if (TeamInfo(GRI.Winner) != None)
        Win = TeamInfo(GRI.Winner).TeamIndex;
    if (Win == 0)
        return "Red wins the match, " $ S0 $ " to " $ S1 $ ".";
    if (Win == 1)
        return "Blue wins the match, " $ S1 $ " to " $ S0 $ ".";
    return "The match is over, " $ S0 $ " to " $ S1 $ ".";
}

// Before the match: the time to the start. During it: the time left (the
// game's own clock), if the match has a time limit.
function string TimeText(PlayerController PC)
{
    local int T, Mins;

    if (!Link.bShow)
    {
        T = PC.GameReplicationInfo.RemainingTime;
        if (PC.GameReplicationInfo.TimeLimit <= 0 || T <= 0)
            return "The match is on.";
        // "9 min 30 sec" (whole numbers: UnrealScript's % is float-only and
        // would print "30.00")
        Mins = T / 60;
        if (Mins == 0)
            return T $ " sec left in the match.";
        return Mins $ " min " $ (T - Mins * 60) $ " sec left in the match.";
    }
    if (Link.SecondsLeft <= 0)
        return "The match is starting.";
    if (Link.SecondsLeft == 1)
        return "The match starts in 1 second.";
    return "The match starts in " $ Link.SecondsLeft $ " seconds.";
}

// S ending at X (right-aligned), in the current colour and font.
function DrawRight(Canvas C, string S, float X, float Y)
{
    local float XL, YL;

    C.TextSize(S, XL, YL);
    ShadowText(C, S, X - XL, Y);
}

// One player: "Ready?" (before the match only: grey, "Ready" in green once ready), flag,
// name in the team's
// colour (yours in gold), a red "no" sign if they voted balancing off
// (!voteoff), on your own row a gold pin while your display is pinned, a
// small yellow flag for each of their captures, their sprees and multi-kills
// (RewardBadges),
// "(bot)" for a bot (small, grey), and a note in brackets in its own colour;
// "(moved)" small and dark grey. (The game's fonts have no italics.) At the
// row's end, in columns (ColumnWidths): before the match the ping
// (DrawPing), and the score with bDisplayRatings.
function DrawPlayer(Canvas C, PlayerController PC, PlayerReplicationInfo PRI, float X, float Y, float ColW, float YL,
                    Font RowFont, Font SmallFont)
{
    local float Dot, NameXL, TagXL, TagYL, BotXL, BotYL, TL, X0, RateXL, CapsXL, VoteXL, PinXL, RightXL, Room, RewRoom;
    local string Name, Tag, BotTag, Rating;
    local Font TagFont;
    local int NCaps, E;

    X0 = X;
    E = InfoFind(PRI.PlayerID);    // the player's entry in the table (flag, tags, rating, captures, rewards)
    // "Ready?", small and dark grey, until the player has clicked; then
    // "Ready" in the ready line's green. A column of its own, so the names
    // line up; empty for bots (they don't ready up). During the match nobody
    // is waiting to be ready.
    if (Link.bShow)
    {
        C.Font = SmallFont;
        C.TextSize("Ready? ", Dot, TL);
        if (!PRI.bBot)
        {
            if (PRI.bReadyToPlay)
            {
                SetColor(C, 80, 230, 80, 255);
                ShadowText(C, "Ready", X, Y + (YL - TL) * 0.75);
            }
            else
            {
                SetColor(C, 100, 100, 100, 255);
                ShadowText(C, "Ready?", X, Y + (YL - TL) * 0.75);    // about on the name's baseline
            }
        }
        X += Dot;
    }
    if (Link.bFlags)
        X += DrawFlag(C, CellAt(E), X, Y, YL);

    Tag = "";
    if (MarkAt(E, 4))
        Tag = " (switched)";
    else if (MarkAt(E, 2))
        Tag = " (asks to switch)";
    else if (MarkAt(E, 1))
        Tag = " (moved)";
    TagFont = SmallFont;    // every tag a size smaller than the name, as "(bot)"
    TagXL = 0;
    TagYL = YL;
    if (Tag != "")
    {
        C.Font = TagFont;
        C.TextSize(Tag, TagXL, TagYL);
    }
    BotTag = "";
    BotXL = 0;
    BotYL = YL;
    if (PRI.bBot)
    {
        BotTag = " (bot)";
        C.Font = SmallFont;
        C.TextSize(BotTag, BotXL, BotYL);
    }

    Rating = RatingAt(E);    // bDisplayRatings
    RateXL = 0;
    if (Rating != "")
    {
        C.Font = SmallFont;    // small, as the ping, under "Rating"
        C.TextSize(" " $ Rating, RateXL, TL);
        SetColor(C, 190, 190, 190, 255);
        DrawRight(C, Rating, X0 + ColW, Y + (YL - TL) * 0.75);    // at the column's right end, about on the name's baseline
    }
    RightXL = RateXL;
    if (ShowsPing(PRI))    // before the match: ping, left of the score column
        RightXL = RateColW + DrawPing(C, PC, PRI, X0 + ColW - RateColW, Y, YL, SmallFont);
    VoteXL = 0;
    if (MarkAt(E, 8))
        VoteXL = YL * 0.95;    // the sign, 0.75 of the row, and gaps
    PinXL = 0;
    if (bPinned && PRI == PC.PlayerReplicationInfo)
        PinXL = YL * 0.95;     // the pin, the same way
    // the rewards fit in what the name leaves (RewardRoom), the lowest left
    // out first; the name then gets what they leave
    Room = ColW - (X - X0) - TagXL - BotXL - RightXL - VoteXL - PinXL;
    NCaps = CapsAt(E);
    CapsXL = CapFlags(C, NCaps, 0, 0, YL, SmallFont, false);
    RewRoom = FMax(RewardRoom(C, NoColors(PRI.PlayerName), Room, RowFont) - CapsXL, 1.0);
    CapsXL += RewardBadges(C, E, 0, 0, YL, SmallFont, false, RewRoom);
    C.Font = RowFont;
    Name = Fit(C, NoColors(PRI.PlayerName), Room - CapsXL);
    if (PRI == PC.PlayerReplicationInfo)
        SetColor(C, 240, 180, 30, 255);     // gold: you (deeper than the yellow notes)
    else if (PRI.Team != None && PRI.Team.TeamIndex == 0)
        SetColor(C, 255, 80, 80, 255);      // as "Red (4)"
    else
        SetColor(C, 90, 150, 255, 255);     // as "Blue (4)"
    ShadowText(C, Name, X, Y);
    C.TextSize(Name, NameXL, TL);
    X += NameXL;
    if (VoteXL > 0)    // voted balancing off (!voteoff): a red "no" sign over the scale
    {
        DrawIcon(C, 11, X + YL * 0.15 + YL * 0.75 * 12 / 64, Y + YL * 0.125, YL * 0.75);
        X += VoteXL;
    }
    if (PinXL > 0)    // your own row, while your display is pinned (!teams pin): a gold pin
    {
        DrawIcon(C, 12, X + YL * 0.15 + YL * 0.75 * 12 / 64, Y + YL * 0.125, YL * 0.75);
        X += PinXL;
    }
    if (NCaps > 0)
    {
        X += CapFlags(C, NCaps, X, Y, YL, SmallFont, true);
        C.Font = RowFont;
    }
    if (E >= 0 && InfoRewards[E] != "")
    {
        X += RewardBadges(C, E, X, Y, YL, SmallFont, true, RewRoom);
        C.Font = RowFont;
    }
    if (BotTag != "")
    {
        SetColor(C, 150, 150, 150, 255);    // grey: bot
        C.Font = SmallFont;
        ShadowText(C, BotTag, X, Y + (YL - BotYL) * 0.75);    // about on the name's baseline
        X += BotXL;
        C.Font = RowFont;
    }
    if (Tag == "")
        return;

    if (Tag == " (switched)")
        SetColor(C, 120, 220, 120, 255);    // green
    else if (Tag == " (asks to switch)")
        SetColor(C, 255, 210, 90, 255);     // yellow
    else
        SetColor(C, 110, 110, 110, 255);    // dark grey: moved
    C.Font = TagFont;
    ShadowText(C, Tag, X, Y + (YL - TagYL) * 0.75);    // about on the name's baseline
    C.Font = RowFont;
}

// Before the match: whether PRI's row has a ping (bots only in the test build).
function bool ShowsPing(PlayerReplicationInfo PRI)
{
    return Link.bShow && (!PRI.bBot || Link.bBotPings);
}

// This frame's rating column at the rows' right end (the widest " 33.7", in
// the small font; 0 = none shown), the same for both teams, so pings and
// ratings line up.
function ColumnWidths(Canvas C, Font SmallFont)
{
    local PlayerReplicationInfo PRI;
    local string Rating;
    local float XL, YL;
    local int i;

    RateColW = 0;
    for (i = 0; i < Team0.Length + Team1.Length; i++)
    {
        if (i < Team0.Length)
            PRI = Team0[i];
        else
            PRI = Team1[i - Team0.Length];
        Rating = RatingAt(InfoFind(PRI.PlayerID));
        if (Rating != "")
        {
            C.Font = SmallFont;
            C.TextSize(" " $ Rating, XL, YL);
            RateColW = FMax(RateColW, XL);
        }
    }
}

// Before the match: a player's ping, small, ending at X ("45 ms"; green up
// to 80, yellow up to 150, red above), and their packet loss in red just
// before it when above 0 ("3% 45 ms"), so one player's loss never moves the
// pings, as the scoreboard has them: the game sends every player's ping and
// loss, and your client measures your own ping into your player info itself
// (in steps of 4 ms; on a local server 0). Returns the width.
function float DrawPing(Canvas C, PlayerController PC, PlayerReplicationInfo PRI, float X, float Y, float YL, Font SmallFont)
{
    local int Ping, Loss;
    local string S, L;
    local float XL, LXL, TL, SpaceXL;

    Ping = PRI.Ping * 4;
    Loss = PRI.PacketLoss;
    C.Font = SmallFont;
    S = Ping $ " ms";
    C.TextSize(S, XL, TL);
    if (Ping <= 80)
        SetColor(C, 90, 220, 90, 255);
    else if (Ping <= 150)
        SetColor(C, 240, 210, 60, 255);
    else
        SetColor(C, 255, 90, 90, 255);
    ShadowText(C, S, X - XL, Y + (YL - TL) * 0.75);    // about on the name's baseline
    LXL = 0;
    if (Loss > 0)
    {
        L = Loss $ "% ";
        C.TextSize(L, LXL, TL);
        SetColor(C, 255, 90, 90, 255);
        ShadowText(C, L, X - XL - LXL, Y + (YL - TL) * 0.75);
    }
    C.TextSize(" ", SpaceXL, TL);    // and a space before it
    return XL + LXL + SpaceXL;
}

// A player's captures this match, after the name: every HatTrickCaps of
// them a Hat Trick (as the game's own award), shown once as a hat and HT,
// "HTx2" for two; the captures left over (at most two) a small yellow flag
// each, overlapping a little like a row of pennants. 8 captures:
//   (hat) HTx2 (flag)(flag)
// Returns the width; draws only with bDraw (else it measures).
function float CapFlags(Canvas C, int N, float X, float Y, float YL, Font SmallFont, bool bDraw)
{
    local float S, W;
    local int i, Hats;
    local string Suffix;

    if (N <= 0)
        return 0;
    S = YL * 0.8;
    W = S * 0.25;    // a gap after the name
    Hats = N / HatTrickCaps;
    if (Hats > 0)
    {
        if (Hats > 1)
            Suffix = "x" $ Hats;
        C.Font = SmallFont;
        W += Badge(C, 16, 15, Suffix, X + W, Y, YL, bDraw);
        N -= Hats * HatTrickCaps;
        if (N <= 0)
            return W;
        W += S * 0.2;    // a gap before the flags
    }
    for (i = 0; i < N; i++)
    {
        if (bDraw)
            DrawIcon(C, 0, X + W + S * 12 / 64, Y + (YL - S) / 2, S);
        W += S * 0.62;
    }
    return W + S * 0.25;    // the last flag's banner, and a gap
}

// A player's rewards this match after the name (and after the captures:
// CapFlags, with the Hat Trick), from Code (their 15 counts from
// Link.Rewards): first the awards, each an icon and its short name - a blood
// drop and FB for First Blood, a sight on a head and HH for Head Hunter -
// then two parts: a flame and the sprees, a skull and the multi-kills, each
// the highest first, by name (RewardLabel) in that level's colour, with "x2"
// after it when earned more than once:
//   (drop) FB (flame) RAM KSPx2  (skull) MEG MULx2 DKx4
// The small font, a little smaller still (RewardScale).
// MaxW (above 0): the room they have. When they don't fit, the lowest ones
// are left out first (RewardRank: a double kill first, Wicked Sick and Holy
// Shit last), and a grey "+5" after the rest says how many were. If even the
// best spree and the best multi-kill don't fit, each part is its icon and
// how many it has, in its best one's colour ((flame) 2 (skull) 8). The awards
// always show. Each label is measured once; leaving one out is a sum.
// Returns the width; draws only with bDraw (else it measures).
function float RewardBadges(Canvas C, int E, float X, float Y, float YL, Font SmallFont, bool bDraw, optional float MaxW)
{
    local float G, W, TL, SpaceXL, IconW, XL, AwardsW, Total, MoreXL;
    local int Part, i, k, N, Kept[2], Count[2], Best[2], Hidden, Drop;
    local bool bAny, bCompact;
    local string Suffix;

    if (E < 0 || InfoRewardAny[E] == 0)    // no rewards (most rows early on): nothing to look through
        return 0;
    G = YL * 0.8 * 0.3;    // the gap before an icon
    IconW = YL * 0.8 * 0.85;
    C.Font = SmallFont;
    C.TextSize(" ", SpaceXL, TL);    // at full size, then scaled down (as all sizes here)
    SpaceXL *= RewardScale;
    if (InfoRewardN[E * 15 + 13] > 0)
        AwardsW += G + Badge(C, 1, 13, "", 0, 0, YL, false);
    if (InfoRewardN[E * 15 + 14] > 0)
        AwardsW += G + Badge(C, 15, 14, "", 0, 0, YL, false);

    // each spree and multi-kill measured once; per part how many, the best
    Best[0] = -1;
    Best[1] = -1;
    for (k = 0; k < 13; k++)
    {
        RewKeep[k] = 0;
        N = InfoRewardN[E * 15 + k];
        if (N <= 0)
            continue;
        Part = RewardPart(k);
        RewKeep[k] = 1;
        Kept[Part]++;
        Count[Part] += N;
        Best[Part] = k;    // the last found is the highest
        C.TextSize(RewardLabel(k) $ Eval(N > 1, "x" $ N, ""), XL, TL);
        RewLabelW[k] = XL * RewardScale;
    }

    // too wide: leave out the lowest, one at a time, while each part keeps
    // its best; then the icons with their counts
    Total = RewardsWidth(AwardsW, G, IconW, SpaceXL, Kept[0], Kept[1]);
    while (MaxW > 0 && Total > MaxW)
    {
        Drop = -1;
        for (k = 0; k < 13; k++)
            if (RewKeep[k] != 0 && k != Best[RewardPart(k)] && (Drop < 0 || RewardRank(k) < RewardRank(Drop)))
                Drop = k;
        if (Drop < 0)
        {
            bCompact = true;
            break;
        }
        RewKeep[Drop] = 0;
        Kept[RewardPart(Drop)]--;
        Hidden += InfoRewardN[E * 15 + Drop];
        C.TextSize("+" $ Hidden, MoreXL, TL);
        MoreXL = SpaceXL + MoreXL * RewardScale;
        Total = RewardsWidth(AwardsW, G, IconW, SpaceXL, Kept[0], Kept[1]) + MoreXL;
    }

    if (InfoRewardN[E * 15 + 13] > 0)
        W += G + Badge(C, 1, 13, "", X + W + G, Y, YL, bDraw);
    if (InfoRewardN[E * 15 + 14] > 0)
        W += G + Badge(C, 15, 14, "", X + W + G, Y, YL, bDraw);
    for (Part = 0; Part < 2; Part++)
    {
        if (bCompact)    // the part's icon (13 the flame, 14 the skull) and its count
        {
            if (Best[Part] >= 0)
                W += G + Badge(C, 13 + Part, Best[Part], "", X + W + G, Y, YL, bDraw, string(Count[Part]));
            continue;
        }
        bAny = false;
        for (i = 0; i < 7; i++)
        {
            if (Part == 0 && i == 6)
                break;
            if (Part == 0)
                k = 5 - i;     // sprees: Wicked Sick down to Killing Spree
            else
                k = 12 - i;    // multi-kills: Holy Shit down to a double kill
            if (RewKeep[k] == 0)
                continue;
            N = InfoRewardN[E * 15 + k];
            Suffix = "";
            if (N > 1)
                Suffix = "x" $ N;
            if (!bAny)    // the part's icon: 13 the flame, 14 the skull
            {
                W += G + Badge(C, 13 + Part, k, Suffix, X + W + G, Y, YL, bDraw);
                bAny = true;
            }
            else
                W += SpaceXL + Badge(C, -1, k, Suffix, X + W + SpaceXL, Y, YL, bDraw);
        }
    }
    if (Hidden > 0 && !bCompact)    // how many were left out, small and grey
    {
        C.Font = SmallFont;
        C.TextSize("+" $ Hidden, XL, TL);
        if (bDraw)
        {
            SetColor(C, 150, 150, 150, 255);
            C.FontScaleX = RewardScale;
            C.FontScaleY = RewardScale;
            ShadowText(C, "+" $ Hidden, X + W + SpaceXL, Y + (YL - TL * RewardScale) * 0.7);
            C.FontScaleX = 1.0;
            C.FontScaleY = 1.0;
        }
        W += SpaceXL + XL * RewardScale;
    }
    return W;
}

// The rewards' width with only the ones kept (RewKeep, RewLabelW; Kept0 and
// Kept1: how many sprees and multi-kills), without the "+N".
function float RewardsWidth(float AwardsW, float G, float IconW, float SpaceXL, int Kept0, int Kept1)
{
    local float W;
    local int k;

    W = AwardsW;
    if (Kept0 > 0)
        W += G + IconW + SpaceXL * (Kept0 - 1);
    if (Kept1 > 0)
        W += G + IconW + SpaceXL * (Kept1 - 1);
    for (k = 0; k < 13; k++)
        if (RewKeep[k] != 0)
            W += RewLabelW[k];
    return W;
}

// 0 for a spree (k 0 to 5), 1 for a multi-kill (6 to 12).
static function int RewardPart(int k)
{
    if (k >= 6)
        return 1;
    return 0;
}

// Which reward is left out first when a row is short of room: the lowest
// level first (the colour steps of RewardColor), and of two at the same level
// the multi-kill (more common in InstaGib): DK, MUL, KSP, MEG, RAM, ULT,
// DOM, MON, UNS, LUD, GOD, HOL, WS.
static function int RewardRank(int k)
{
    if (k < 6)
        return (k + 1) * 2 + 1;    // sprees: Killing Spree (k 0) at level 1
    return (k - 6) * 2;            // multi-kills: a double kill (k 6) at level 0
}

// The room after a name for its captures' marks and rewards, in a row with
// Room after the flag: all of it but the name's own width - at most half of
// Room, so a long name is shortened before the rewards are.
function float RewardRoom(Canvas C, string PlayerName, float Room, Font RowFont)
{
    local float XL, YL;

    C.Font = RowFont;
    C.TextSize(PlayerName, XL, YL);
    return FMax(Room - FMin(XL, Room * 0.5), 1.0);
}

// One reward after a name at X: with Icon (else -1) that icon first, then
// reward k's short name (RewardLabel) and Suffix ("x2"), or Text instead of
// both, in k's colour, in the current font a little smaller (RewardScale).
// Returns the width; draws only with bDraw.
function float Badge(Canvas C, int Icon, int k, string Suffix, float X, float Y, float YL, bool bDraw, optional string Text)
{
    local float S, W, XL, TL;
    local string Label;

    S = YL * 0.8;
    if (Icon >= 0)
    {
        if (bDraw)
            DrawIcon(C, Icon, X + S * 12 / 64, Y + (YL - S) / 2, S);
        W = S * 0.85;
        if (Icon == 15 || Icon == 16)
            W = S * 0.95;    // the sight and the hat are wider
    }
    Label = RewardLabel(k) $ Suffix;
    if (Text != "")
        Label = Text;
    C.TextSize(Label, XL, TL);    // at full size, then scaled down
    if (bDraw)
    {
        RewardColor(C, k);
        C.FontScaleX = RewardScale;
        C.FontScaleY = RewardScale;
        ShadowText(C, Label, X + W, Y + (YL - TL * RewardScale) * 0.7);    // about on the name's baseline
        C.FontScaleX = 1.0;
        C.FontScaleY = 1.0;
    }
    return W + XL * RewardScale;
}

// Reward k's short name: the sprees (0 to 5) KSP RAM DOM UNS GOD WS - Killing
// Spree, Rampage, Dominating, Unstoppable, Godlike, Wicked Sick -, the
// multi-kills (6 to 12) DK MUL MEG ULT MON LUD HOL - Double, Multi, Mega,
// Ultra, Monster, Ludicrous Kill, Holy Shit -, then FB (13, First Blood), HH
// (14, Head Hunter) and HT (15, Hat Trick).
static function string RewardLabel(int k)
{
    switch (k)
    {
    case 0:  return "KSP";
    case 1:  return "RAM";
    case 2:  return "DOM";
    case 3:  return "UNS";
    case 4:  return "GOD";
    case 5:  return "WS";
    case 6:  return "DK";
    case 7:  return "MUL";
    case 8:  return "MEG";
    case 9:  return "ULT";
    case 10: return "MON";
    case 11: return "LUD";
    case 12: return "HOL";
    case 13: return "FB";
    case 14: return "HH";
    }
    return "HT";
}

// The colour of reward k (0 to 5 the sprees, 6 to 12 the multi-kills), the
// rarer the further along: grey, yellow, orange, red, pink, purple, cyan. A
// double kill is grey, a killing spree yellow; Wicked Sick and Holy Shit cyan.
// The awards in their icon's colour: FB (13) red, HH (14) green, HT (15) gold.
function RewardColor(Canvas C, int k)
{
    local int Step;

    if (k == 13)
    {
        SetColor(C, 240, 70, 70, 255);
        return;
    }
    if (k == 14)
    {
        SetColor(C, 90, 230, 90, 255);
        return;
    }
    if (k == 15)
    {
        SetColor(C, 255, 210, 60, 255);
        return;
    }
    if (k < 6)
        Step = k + 1;
    else
        Step = k - 6;
    switch (Step)
    {
    case 0:  SetColor(C, 210, 210, 210, 255); break;
    case 1:  SetColor(C, 255, 220, 60, 255);  break;
    case 2:  SetColor(C, 255, 160, 40, 255);  break;
    case 3:  SetColor(C, 255, 100, 70, 255);  break;
    case 4:  SetColor(C, 255, 110, 200, 255); break;
    case 5:  SetColor(C, 185, 130, 255, 255); break;
    default: SetColor(C, 90, 230, 255, 255);
    }
}

// The flag in atlas cell Cell (CellAt: a country's, or the UT2004 logo) in a
// 3:2 slot about 0.72 of the line high (V1: 0.62), at X, vertically centred
// on the line. Returns the width it takes, with the gap after it.
function float DrawFlag(Canvas C, int Cell, float X, float Y, float YL)
{
    local float H, W, U, V;

    H = YL * 0.72;
    W = H * 1.5;
    class'TeamBalanceFlags'.static.CellSlot(Cell, U, V);
    SetColor(C, 255, 255, 255, 255);
    Tile(C, FlagTex, X, Y + (YL - H) / 2, W, H, U, V, 30, 20);    // the slot: TeamBalanceFlags SlotW x SlotH
    return W + YL * 0.3;
}

// The player's own line (Kind 0), centred: the key ("[Right-Click] to ask to
// switch to Red.") in bright yellow, as on the bottom lines, "Red" and "Blue"
// in their team's colour, the rest in white.
function DrawHintLine(Canvas C, string S, float X0, float W, float Y)
{
    CentredWords(C, S, X0, W, Y, 255, 255, 255);
}

// S centred in the box, the way DrawWords colours it, in the current font.
function CentredWords(Canvas C, string S, float X0, float W, float Y, byte R, byte G, byte B)
{
    local float XL, YL;

    C.TextSize(S, XL, YL);
    DrawWords(C, S, X0 + (W - XL) / 2, Y, R, G, B);    // (TextSize measures at the font's scale too)
}

// S from X on: keys ("[Right-Click]") and commands ("!teams") in bright
// yellow, as on the bottom lines, "Red" and "Blue" in their team's colour,
// the rest in R, G, B. In the current font, scaled too (Canvas.FontScaleX).
function DrawWords(Canvas C, string S, float X, float Y, byte R, byte G, byte B)
{
    local float XL, YL;
    local int i, k;

    k = HintIndex(S);
    for (i = HintFirst[k]; i < HintFirst[k] + HintCount[k]; i++)
    {
        if (HintCol[i] == 1)
            SetColor(C, 255, 245, 60, 255);    // bright yellow: the key
        else if (HintCol[i] == 2)
            SetColor(C, 255, 80, 80, 255);     // as "Red (4)"
        else if (HintCol[i] == 3)
            SetColor(C, 90, 150, 255, 255);    // as "Blue (4)"
        else
            SetColor(C, R, G, B, 255);
        ShadowText(C, HintPart[i], X, Y);
        C.TextSize(HintPart[i], XL, YL);
        X += XL;    // (TextSize measures at the font's scale: Canvas.FontScaleX)
    }
}

// Line S's place among the lines DrawWords had lately (HintKey), taken
// apart (HintParts) and added if new. Lines that change (the seconds
// counting down) would pile up: past 64, they all start again.
function int HintIndex(string S)
{
    local array<string> Part;
    local array<byte> Col;
    local int i, k;

    for (k = 0; k < HintKey.Length; k++)
        if (HintKey[k] == S)
            return k;
    if (HintKey.Length >= 64)
    {
        HintKey.Length = 0;
        HintFirst.Length = 0;
        HintCount.Length = 0;
        HintPart.Length = 0;
        HintCol.Length = 0;
    }
    HintParts(S, Part, Col);
    k = HintKey.Length;
    HintKey[k] = S;
    HintFirst[k] = HintPart.Length;
    HintCount[k] = Part.Length;
    for (i = 0; i < Part.Length; i++)
    {
        HintPart[HintPart.Length] = Part[i];
        HintCol[HintCol.Length] = Col[i];
    }
    return k;
}

// S in parts for DrawWords, with each part's colour (Col): 0 = the text's
// own, 1 = a key ("[Right-Click]") or a command ("!teams"), 2 = the word
// "Red", 3 = the word "Blue".
function HintParts(string S, out array<string> Part, out array<byte> Col)
{
    local int i, n, Start, L;
    local byte K;

    Part.Length = 0;
    Col.Length = 0;
    L = Len(S);
    while (i < L)
    {
        n = 0;
        if (Mid(S, i, 1) == "[")
        {
            n = InStr(Mid(S, i), "]") + 1;    // 0 without a "]": not a key
            K = 1;
        }
        else if (i == 0 || Mid(S, i - 1, 1) == " ")
        {
            if (Mid(S, i, 1) == "!")
            {
                n = WordLen(S, i);
                if (n < 2)
                    n = 0;    // a "!" alone: not a command
                else if (Mid(S, i, n) == "!teams" && Mid(S, i + n, 4) == " pin")
                    n += 4;    // "!teams pin" as one
                K = 1;
            }
            else if (IsWordAt(S, i, "Red"))
            {
                n = 3;
                K = 2;
            }
            else if (IsWordAt(S, i, "Blue"))
            {
                n = 4;
                K = 3;
            }
        }
        if (n == 0)
        {
            i++;
            continue;
        }
        if (i > Start)
            AddPart(Mid(S, Start, i - Start), 0, Part, Col);
        AddPart(Mid(S, i, n), K, Part, Col);
        i += n;
        Start = i;
    }
    if (Start < L)
        AddPart(Mid(S, Start), 0, Part, Col);
}

function AddPart(string S, byte K, out array<string> Part, out array<byte> Col)
{
    Part[Part.Length] = S;
    Col[Col.Length] = K;
}

// Whether Word stands at S's character i as a word of its own ("Red." yes,
// "Redeemer" no).
function bool IsWordAt(string S, int i, string Word)
{
    return Mid(S, i, Len(Word)) == Word && WordLen(S, i) == Len(Word);
}

// The length of the word at S's character i: up to a space, ".", "," or the
// end.
function int WordLen(string S, int i)
{
    local int n;
    local string Next;

    for (n = 0; i + n < Len(S); n++)
    {
        Next = Mid(S, i + n, 1);
        if (Next == " " || Next == "." || Next == ",")
            break;
    }
    return n;
}

// The key that closes the teams during the match, as shown ("" = none):
// pinned, the pin key if there is one.
function string CloseKey()
{
    if (bPinned && PinKey != "")
        return PinKey;
    return ToggleKey;
}

// During the match, when the teams close by themselves: " Closes in 8 seconds."
// (counts down with the frames). Pinned, held (K), or after the match: "".
function string ClosesText(PlayerController PC)
{
    local int N;

    if (bPinned || bHeld || MatchEnded(PC) || OpenUntil <= PC.Level.TimeSeconds)
        return "";
    N = Max(int(OpenUntil - PC.Level.TimeSeconds + 0.99), 1);
    if (N == 1)
        return " Closes in 1 second.";
    return " Closes in " $ N $ " seconds.";
}

// The bottom line during and after the match, in parts: the even ones are
// what to press or type (bright yellow), the odd ones the words between
// (grey); "" for none.
//   during: "[Left-Click]" " to close. " "[K]" " to keep it open. Closes in 8 seconds."
//           held with K: "[K]" " or " "!teams" " to close."
//           pinned (spectating): "[F6]" " or type " "!teams" " to close."
//   after:  "[Right-Click]" " to close. Type " "!teams" " to show it again."
//           "[Right-Click]" " to close. " "[F6]" " or " "!teams" " to show it again."
function CloseParts(PlayerController PC, out array<string> Part)
{
    Part.Length = 0;
    if (MatchEnded(PC))    // the right-click closes it (KeyEvent)
    {
        Part[0] = "[" $ AltFireKey $ "]";
        if (CloseKey() != "")
        {
            Part[1] = " to close. ";
            Part[2] = "[" $ CloseKey() $ "]";
            Part[3] = " or ";
            Part[4] = "!teams";
            Part[5] = " to show it again.";
        }
        else
        {
            Part[1] = " to close. Type ";
            Part[2] = "!teams";
            Part[3] = " to show it again.";
        }
        return;
    }
    if (ClosesText(PC) != "")    // counting down: Fire closes it, K keeps it (KeyEvent)
    {
        Part[0] = "[" $ FireKey $ "]";
        Part[1] = " to close. ";
        Part[2] = "[K]";
        Part[3] = " to keep it open." $ ClosesText(PC);
        return;
    }
    if (bHeld)    // kept open: K closes it
    {
        Part[0] = "[K]";
        Part[1] = " or ";
        Part[2] = "!teams";
        Part[3] = " to close.";
        return;
    }
    if (CloseKey() != "")
    {
        Part[0] = "[" $ CloseKey() $ "]";
        Part[1] = " or type ";
    }
    else
    {
        Part[0] = "";
        Part[1] = "Type ";
    }
    Part[2] = "!teams";
    Part[3] = " to close.";
}

// Before the match, the same way: "[Left-Click]" " to ready-up."; once
// ready (Kind 2): "You are " "ready" " - Waiting for the other players.",
// and under it (Kind 7) "[Left-Click]" " to hide the teams."
// Pinned and dead (Kind 6): "" "Press " "[Left-Click]" " to respawn."
function ReadyParts(byte Kind, out array<string> Part)
{
    Part.Length = 0;
    if (Kind == 2)
    {
        Part[0] = "You are ";
        Part[1] = "ready";
        Part[2] = " - Waiting for the other players.";
        return;
    }
    if (Kind == 7)
    {
        Part[0] = "[" $ FireKey $ "]";
        Part[1] = " to hide the teams.";
        return;
    }
    if (Kind == 6)
    {
        Part[0] = "";
        Part[1] = "Press ";
        Part[2] = "[" $ FireKey $ "]";
        Part[3] = " to respawn.";
        return;
    }
    Part[0] = "[" $ FireKey $ "]";
    Part[1] = " to ready-up.";
}

// That line (Kind 3), the line to ready up (Kind 4) or to respawn (Kind 6),
// centred: keys and !teams in bright yellow, the rest in grey. The ready
// line (Kind 2): "ready" in green, as before the names, the rest in white.
function DrawPartLine(Canvas C, PlayerController PC, byte Kind, float X0, float W, float Y)
{
    local array<string> Part;
    local float XL, YL, Total;
    local int i;

    if (Kind == 2 || Kind == 4 || Kind == 6 || Kind == 7)
        ReadyParts(Kind, Part);
    else
        CloseParts(PC, Part);
    for (i = 0; i < Part.Length; i++)
    {
        C.TextSize(Part[i], XL, YL);
        Total += XL;
    }
    X0 += (W - Total) / 2;
    for (i = 0; i < Part.Length; i++)
    {
        if (Part[i] == "")
            continue;
        if (Kind == 2 && i == 1)
            SetColor(C, 80, 230, 80, 255);     // green: ready
        else if (Kind == 2)
            SetColor(C, 255, 255, 255, 255);
        else if (i - (i / 2) * 2 == 0)    // even parts (no int % in UnrealScript)
            SetColor(C, 255, 245, 60, 255);    // bright yellow: what to press or type
        else
            SetColor(C, 170, 170, 170, 255);
        ShadowText(C, Part[i], X0, Y);
        C.TextSize(Part[i], XL, YL);
        X0 += XL;
    }
}

// The match timeline (DrawTimelineNow) at X, Y, W wide (with H, that tall:
// the spectator view's strip, its title in it): drawn again as it was
// (TLDrawing) while its place, its font and the server's timeline are
// the same - the lists change with an event, the clock every 2 s - and
// worked out again, and kept, when one of them has changed.
function DrawTimeline(Canvas C, float X, float Y, float W, float YL, Font TinyFont, optional float H)
{
    local TLSource From;

    // the gap line and the events as numbers, read again only when they
    // changed - looked at only after an update from the server (as ReadLists)
    if (Link.Role == ROLE_Authority || Link.Received != TLReadAt)
    {
        TLReadAt = Link.Received;
        ReadStrength();
        ReadEvents();
    }
    From.X = X;
    From.Y = Y;
    From.W = W;
    From.YL = YL;
    From.H = H;
    From.Edge = Edge;
    From.F = TinyFont;
    From.Lists = ListsRead;
    From.Now = Link.TLNow;
    From.Duration = Link.TLDuration;
    From.Even = Link.TLEven;
    From.Tol = Link.TLTol;
    From.Overtime = Link.TLOvertime;
    From.PeakTime = Link.TLPeakTime;
    From.Gap = Link.TLGap;
    From.bTimeUp = Link.bTLTimeUp;
    From.bShadows = !bNoShadows && !bSolidBack;
    if (TLDrawing == None)
        TLDrawing = new class'TeamBalanceDrawList';
    else if (From == TLDrawnFrom && TLDrawing.Tex.Length > 0)
    {
        TLDrawing.Draw(C);
        return;
    }
    TLDrawnFrom = From;
    TLDrawing.Clear();
    Keep = TLDrawing;
    DrawTimelineNow(C, X, Y, W, YL, TinyFont, H);
    Keep = None;
}

// A gap in tenths of a point (+ Red stronger) as the timeline shows it at
// the line's end: how far the stronger team is ahead, "+4.9" ("0.0": even).
static function string GapText(int Tenths)
{
    if (Tenths < 0)
        Tenths = -Tenths;
    if (Tenths == 0)
        return "0.0";
    return "+" $ (Tenths / 10) $ "." $ (Tenths - (Tenths / 10) * 10);    // no int % in UnrealScript
}

// After the match, the timeline from the link (StripRows rows of YL); during
// it the same up to now (Link.TLNow; the chart at least MinLiveSpan long):
//   (times)    the times of what is in the Red Events row, in a thin row above
//              it: captures in green, moves in purple, own switches in
//              light grey, joins and leaves in grey
//   Red Events (in red) a waving yellow flag standing on the chart for each
//              Red capture; a red player with a white arrow down where the
//              balancer moved a player from Red to Blue, a hollow arrow
//              where a player switched to Blue themselves; a red player
//              with a green plus where one joined Red, dimmed with a red
//              minus where one left (smaller; the time only where no
//              other is)
//   Skill gap  the gap between the team averages, as one line over a dashed
//              middle: red and up while Red was stronger, blue and down while
//              Blue was, and at its end the gap now ("+4.9", in its colour:
//              how far the stronger team is ahead, to a tenth - the server's
//              number; the line is in half points); a faint purple band
//              around the middle is "even"
//              (the balancer's target), dotted lines the tolerance (red-
//              tinted above, blue-tinted below); a dot at the biggest gap;
//              the team sizes ("5v4") at the foot where they changed (at
//              the top where the line runs along the foot); an
//              orange "OT" line where overtime began; greyed where balancing
//              was off, with the red "no" sign at the top where it was
//              turned off and the logo where it came back on
//   Blue Events (in blue) the same in the row under the chart for Blue:
//              captures, moves and own switches to Red (arrows up), joins
//              and leaves
//   (times)    their times in a thin row below, the same way
//   the match clock under it: labels as close as they fit (1 to 30 min),
//   faint lines at each; a checkered flag at the end when the match ran out
//   of time
function DrawTimelineNow(Canvas C, float X, float Y, float W, float YL, Font TinyFont, float H)
{
    local float LabelW, XL, TL, CX, CW, SY, ChartY, ChartH, MidY, BX, Th, Band, S, Top, LX, GapW, GapY, GapH;
    local float Mark, TimeH, RedTimeY, BlueTimeY, TopH, LineY, TitleW, TitleH, IY;
    local array<float> LabX, LabW;    // the team-size labels: where, how wide,
    local array<byte> LabTop;         // ...at the top (1) or the foot,
    local array<string> LabText;      // ...and what ("5v4")
    local array<float> IcX;           // a row's join and leave icons: where (in time order),
    local array<byte> IcKind;         // ...which (0 joined, 1 left)
    local array<int> IcT;             // ...and when
    local array<float> TmX;           // the row icons' times: where,
    local array<byte> TmRow, TmKind;  // ...in which row (0 above Red's, 1 below Blue's), of what (0 capture, 1 move, 2 own switch, 3 join or leave),
    local array<int> TmT;             // ...and which
    local int i, j, k, n, n2, V, V2, MaxA, Scale, Dur, EndT, T, T2, LabelStep, A, B, OffFrom, Icon;
    local bool bLevel, bNext, bTop, bGap;
    local string Item;

    // the chart spans Dur seconds, the line runs to EndT: after the match
    // both are its length; during it EndT is now, Dur at least MinLiveSpan
    EndT = Link.TLDuration;
    Dur = EndT;
    if (EndT <= 0)
    {
        EndT = Max(Link.TLNow, 1);
        Dur = Max(EndT, MinLiveSpan);
    }
    Dur = Max(Dur, 1);
    SY = YL * 0.9;    // an event row (Red Events, Blue Events); the chart is ChartRows of them
    TimeH = YL * TimeRows;
    TopH = TimeH;
    LineY = Y;
    if (H > 0)    // the spectator view's strip: its title in the top line too, in the corner over "Red Events"
    {
        if (PlainTitleFor != TimeH || PlainTitleFont == None)    // its box the line's height, the text in it a size smaller
        {
            PlainTitleFont = PlainFont(C, TinyFont, (TimeH - Edge) * 0.85);
            PlainTitleFor = TimeH;
        }
        C.Font = PlainTitleFont;
        C.TextSize("Timeline", TitleW, TitleH);
        TopH = FMax(TimeH, TitleH);
    }
    RedTimeY = Y + TopH - TimeH;    // Red's capture times, just above its flags
    Y += TopH;
    ChartY = Y + SY;
    ChartH = SY * ChartRows;
    if (H > 0)    // ...and the chart as tall as the rest of H leaves it: under it Blue's row, times and the clock
        ChartH = FMax(ChartH, H - TopH - SY * 2 - TimeH - (YL * StripRows - TimeH * 2 - SY * (ChartRows + 2)));
    MidY = ChartY + ChartH / 2;
    BlueTimeY = ChartY + ChartH + SY;    // Blue's, below its flags; the clock under them
    C.Font = TinyFont;
    C.TextSize("Blue Events", LabelW, TL);
    LabelW += YL * 0.5;
    if (H > 0)    // the title's box fits that corner: never over a capture time
        LabelW = FMax(LabelW, TitleW + TitleH * 0.9 + YL * 0.25);
    CX = X + LabelW;
    CW = W - LabelW;
    // room after the line's end for the gap now ("+4.9") and, when the match
    // ran out of time, the checkered flag (in the same room, over or under
    // the number)
    C.TextSize("+00.0", GapW, TL);
    GapW += Edge * 4;
    if (Link.bTLTimeUp)
        GapW = FMax(GapW, Edge * 5 + YL * 1.8 * 53 / 64);
    CW -= GapW;

    SetColor(C, 255, 80, 80, 255);
    ShadowText(C, "Red Events", X, Y + (SY - TL) / 2);
    SetColor(C, 170, 170, 170, 255);
    ShadowText(C, "Skill gap", X, MidY - TL / 2);
    SetColor(C, 90, 150, 255, 255);
    ShadowText(C, "Blue Events", X, ChartY + ChartH + (SY - TL) / 2);
    if (H > 0)    // the strip's title: black on a yellow box (the commands' yellow), to stand out (how to hide the view: the server says in chat)
    {
        SetColor(C, 255, 245, 60, 255);
        Box(C, X, LineY, TitleW + TitleH * 0.9, TopH - Edge);
        SetColor(C, 0, 0, 0, 255);
        C.Font = PlainTitleFont;
        ShadowText(C, "Timeline", X + TitleH * 0.45, LineY + (TopH - Edge - TitleH) / 2);
        C.Font = TinyFont;
    }

    // the clock's labels: as close as they fit, at least a minute apart
    C.TextSize("00:00", XL, TL);
    LabelStep = 60;
    while (LabelStep < 1800 && CW * LabelStep / Dur < XL * 1.8)
        LabelStep = NextClockStep(LabelStep);

    // strength scale: against the biggest gap (at least 3 x the even band,
    // and the tolerance lines well inside the chart)
    n = StrT.Length;    // changes
    for (i = 0; i < n; i++)
        if (StrengthChange(i, T, V))
            MaxA = Max(MaxA, Max(V, -V));
    Scale = Max(MaxA, Max(Link.TLEven * 3, 6));
    Scale = Max(Scale, Link.TLTol + Link.TLTol / 4 + 1);

    // the chart's ground, the even band, the lines at the labels and the
    // dashed middle line
    SetColor(C, 255, 255, 255, 14);
    Box(C, CX, ChartY, CW, ChartH);
    Band = (ChartH / 2) * Link.TLEven / Scale;
    SetColor(C, 180, 140, 255, 40);
    Box(C, CX, MidY - Band, CW, Band * 2);
    SetColor(C, 255, 255, 255, 35);
    for (T = LabelStep; T < Dur; T += LabelStep)
        Box(C, CX + CW * T / Dur, ChartY, Edge, ChartH);
    SetColor(C, 255, 255, 255, 90);
    DashLine(C, CX, MidY - Edge / 2, CW, false);

    // the balancer's tolerance: dotted, red-tinted above (Red too strong),
    // blue-tinted below
    if (Link.TLTol > Link.TLEven)
    {
        Band = (ChartH / 2) * Link.TLTol / Scale;
        SetColor(C, 255, 120, 120, 120);
        DashLine(C, CX, MidY - Band - Edge / 2, CW, true);
        SetColor(C, 120, 170, 255, 120);
        DashLine(C, CX, MidY + Band - Edge / 2, CW, true);
    }

    // balancing off: those stretches greyed, with the "no" sign at the
    // chart's top where it was turned off and the logo where it came back
    // on (the logo texture's halves; "0f": off from the start)
    SetColor(C, 200, 200, 200, 30);
    OffFrom = -1;
    j = -1;    // list 0: balancing off / on
    while (NextOf(0, j, T, Item))
    {
        T = Min(T, Dur);
        if (Item == "f" && OffFrom < 0)
            OffFrom = T;
        else if (Item == "n" && OffFrom >= 0)
        {
            Box(C, CX + CW * OffFrom / Dur, ChartY, CW * (T - OffFrom) / Dur, ChartH);
            OffFrom = -1;
        }
    }
    if (OffFrom >= 0)
        Box(C, CX + CW * OffFrom / Dur, ChartY, CW * (EndT - OffFrom) / Dur, ChartH);
    S = SY * 0.85;
    SetColor(C, 255, 255, 255, 255);
    j = -1;    // list 0: balancing off / on
    while (NextOf(0, j, T, Item))
    {
        BX = FClamp(CX + CW * Min(T, Dur) / Dur - S / 2, CX, CX + CW - S);
        if (Item == "f")
            Tile(C, LogoTex, BX, ChartY + Edge * 2, S, S, 128, 0, 128, 128);
        else
            Tile(C, LogoTex, BX, ChartY + Edge * 2, S, S, 0, 0, 128, 128);
    }

    // overtime: an orange line where it began, "OT" beside it
    if (Link.TLOvertime > 0 && Link.TLOvertime < Dur)
    {
        BX = CX + CW * Link.TLOvertime / Dur;
        SetColor(C, 255, 160, 60, 180);
        Box(C, BX - Edge / 2, ChartY, Edge, ChartH);
        C.FontScaleX = CapTimeScale;
        C.FontScaleY = CapTimeScale;
        ShadowText(C, "OT", BX + Edge * 3, ChartY + Edge * 2);
        C.FontScaleX = 1.0;
        C.FontScaleY = 1.0;
    }

    // team sizes: where they changed, a small grey tick at the chart's foot
    // and "5v4" beside it; at the chart's top instead where the strength line
    // (or its biggest-gap dot) runs through the foot under the label and not
    // through the top. A label that would run past the chart's end ends at
    // it, and where labels would run into each other the later one shows:
    // after a quick run of changes (players leaving and joining) it is the
    // sizes that held, and the last one is the sizes now.
    Th = FMax(2, Edge * 2);
    LabX.Length = 0;
    LabW.Length = 0;
    LabTop.Length = 0;
    LabText.Length = 0;
    j = -1;
    while (NextSizeOf(j, T, A, B))
    {
        BX = CX + CW * Min(T, Dur) / Dur;
        Item = A $ "v" $ B;
        C.Font = TinyFont;
        C.TextSize(Item, XL, TL);    // at full size, then scaled down
        XL *= CapTimeScale;
        TL *= CapTimeScale;
        LX = FMin(BX + Edge * 3, CX + CW - XL);
        bTop = false;
        if (StrengthRange(T, T + int((XL + Edge * 3) * Dur / CW) + 1, V, V2))
            bTop = MidY - (ChartH / 2) * V / Scale + Th * 1.25 >= ChartY + ChartH - TL - Edge * 2
                && MidY - (ChartH / 2) * V2 / Scale - Th * 1.25 > ChartY + TL + Edge * 2;
        SetColor(C, 200, 200, 200, 150);
        if (T > 0 && bTop)
            Box(C, BX - Edge / 2, ChartY, Edge, SY * 0.3);
        else if (T > 0)
            Box(C, BX - Edge / 2, ChartY + ChartH - SY * 0.3, Edge, SY * 0.3);
        i = LabX.Length;
        LabX[i] = LX;
        LabW[i] = XL;
        LabTop[i] = byte(bTop);
        LabText[i] = Item;
    }
    SetColor(C, 190, 190, 190, 220);
    C.Font = TinyFont;
    C.FontScaleX = CapTimeScale;
    C.FontScaleY = CapTimeScale;
    for (i = 0; i < LabX.Length; i++)
    {
        for (k = i + 1; k < LabX.Length; k++)    // the next label in the same row (top or foot)
            if (LabTop[k] == LabTop[i])
                break;
        if (k < LabX.Length && LabX[k] <= LabX[i] + LabW[i] + Edge * 4)
            continue;    // it would run into the next one: that one shows
        if (LabTop[i] != 0)
            ShadowText(C, LabText[i], LabX[i], ChartY + Edge);
        else
            ShadowText(C, LabText[i], LabX[i], ChartY + ChartH - TL - Edge);
    }
    C.FontScaleX = 1.0;
    C.FontScaleY = 1.0;

    // strength, in steps: level from each change to the next (or the end),
    // then straight up or down to the next level - the gap only changes when
    // someone joins, leaves or switches; nothing where a team was empty
    for (i = 0; i < n; i++)
    {
        bLevel = StrengthChange(i, T, V);
        bNext = false;
        T2 = EndT;
        if (i + 1 < n)
            bNext = StrengthChange(i + 1, T2, V2);
        T2 = Min(T2, EndT);
        if (!bLevel || T >= EndT)
            continue;
        Top = MidY - (ChartH / 2) * V / Scale;
        BX = CX + CW * T / Dur;
        StrengthColor(C, V);
        Box(C, BX, Top - Th / 2, FMax(CW * (T2 - T) / Dur, 1), Th);
        if (bNext && T2 < EndT)
            StrengthJump(C, CX + CW * T2 / Dur, Top, MidY - (ChartH / 2) * V2 / Scale, MidY, Th);
    }

    // the biggest gap (as in the line under the timeline): a white-edged
    // dot on the line, in the stronger team's colour
    if (Link.TLPeakTime >= 0 && StrengthAtTime(Link.TLPeakTime, V))
    {
        BX = CX + CW * Min(Link.TLPeakTime, Dur) / Dur;
        Top = MidY - (ChartH / 2) * V / Scale;
        Mark = Th * 2.5;
        SetColor(C, 255, 255, 255, 255);
        Box(C, BX - Mark / 2, Top - Mark / 2, Mark, Mark);
        if (V > 0)
            SetColor(C, 255, 80, 80, 255);
        else
            SetColor(C, 90, 150, 255, 255);
        Box(C, BX - Mark / 2 + Edge, Top - Mark / 2 + Edge, Mark - Edge * 2, Mark - Edge * 2);
    }

    // the gap now, just after the line's end, in its colour ("+4.9")
    if (StrengthAtTime(EndT - 1, V))
    {
        C.Font = TinyFont;
        Item = GapText(Link.TLGap);
        C.TextSize(Item, XL, GapH);
        GapY = FClamp(MidY - (ChartH / 2) * V / Scale - GapH / 2, ChartY, ChartY + ChartH - GapH);
        bGap = true;
        StrengthColor(C, V);
        ShadowText(C, Item, CX + CW * EndT / Dur + Edge * 3, GapY);
    }

    S = SY * 1.1;
    TimeL.Length = 0;
    TimeR.Length = 0;
    TimeRow.Length = 0;
    if (H > 0)    // the strip's title box is in Red's time row: a time early in the match slides clear of it
    {
        TimeL[0] = X;
        TimeR[0] = X + TitleW + TitleH * 0.9 + Edge * 2;
        TimeRow[0] = 0;
    }

    // each row's events in time order, Red's above the chart and Blue's under
    // it: captures (a waving yellow flag, its pole on the time), the
    // balancer's moves (Red to Blue in Red's row, arrow down; Blue to Red in
    // Blue's, arrow up) and own switches (a hollow arrow), joins and leaves
    // (a player with a green plus, or dimmed with a red minus; two or more of
    // one kind in a run, each within an icon of the one before - bots
    // filling up - as one icon and their count, "x13"); the rest centred on
    // the time. Side by side where they would overlap (several in a few
    // seconds: a player leaving and coming back, a move just after a join),
    // so each one shows whole - a run past the chart's end is pushed back
    // left. Their times after them.
    for (k = 0; k < 2; k++)    // Red's row, then Blue's
    {
        RowX.Length = 0;
        RowW.Length = 0;
        RowKind.Length = 0;
        RowT.Length = 0;
        RowN.Length = 0;
        // the joins and leaves in time order, then in runs
        IcX.Length = 0;
        IcKind.Length = 0;
        IcT.Length = 0;
        for (i = 0; i < 2; i++)
        {
            j = -1;    // 1 the joins, 2 the leaves
            while (NextOf(1 + i, j, T, Item))
            {
                if ((Item == "r") != (k == 0))
                    continue;
                BX = CX + CW * Min(T, Dur) / Dur - S * 21 / 64;    // centred on the time
                n2 = IcX.Length;    // its place by time
                while (n2 > 0 && IcX[n2 - 1] > BX)
                    n2--;
                IcX.Insert(n2, 1);
                IcX[n2] = BX;
                IcKind.Insert(n2, 1);
                IcKind[n2] = byte(i);
                IcT.Insert(n2, 1);
                IcT[n2] = T;
            }
        }
        i = 0;
        while (i < IcX.Length)
        {
            n2 = i + 1;    // the run's end
            while (n2 < IcX.Length && IcKind[n2] == IcKind[i] && IcX[n2] - IcX[n2 - 1] < S * 0.8)
                n2++;
            if (n2 - i < EventRun)
                n2 = i + 1;    // too few: one by one
            AddRowIcon(IcX[i], 3 + IcKind[i], IcT[i], n2 - i);
            i = n2;
        }
        j = -1;    // list 3: captures
        while (NextOf(3, j, T, Item))
            if ((Item == "r") == (k == 0))
                AddRowIcon(CX + CW * Min(T, Dur) / Dur, 0, T, 1);
        for (i = 0; i < 2; i++)
        {
            j = -1;    // list 4: the balancer's moves, 5: own switches (to Blue in Red's row)
            while (NextOf(4 + i, j, T, Item))
                if ((Item == "b") == (k == 0))
                    AddRowIcon(CX + CW * Min(T, Dur) / Dur - S * 21 / 64, 1 + i, T, 1);
        }
        // how wide ("x13" after a run's icon), then side by side: each at
        // least its width right of the one before; one past the chart's end
        // pushed back left, and those before it as needed
        C.Font = TinyFont;
        C.FontScaleX = CapTimeScale;    // as the times
        C.FontScaleY = CapTimeScale;
        for (i = 0; i < RowX.Length; i++)
        {
            RowW[i] = S * 0.8;
            if (RowN[i] > 1)
            {
                C.TextSize("x" $ RowN[i], XL, TL);    // (at the scale)
                RowW[i] = S * 0.85 + XL + S * 0.15;
            }
        }
        for (i = 1; i < RowX.Length; i++)
            RowX[i] = FMax(RowX[i], RowX[i - 1] + RowW[i - 1]);
        if (RowX.Length > 0)
            RowX[RowX.Length - 1] = FMin(RowX[RowX.Length - 1], CX + CW - RowW[RowX.Length - 1]);
        for (i = RowX.Length - 2; i >= 0; i--)
            RowX[i] = FMin(RowX[i], RowX[i + 1] - RowW[i]);
        // the icons, and their times for later, on each icon's middle
        for (i = 0; i < RowX.Length; i++)
        {
            if (k == 0)
                IY = ChartY - S * 60 / 64;    // Red's row: above the chart
            else
                IY = ChartY + ChartH - S * 4 / 64;    // Blue's: under it
            if (RowKind[i] == 0)    // a capture: the flag standing on the chart, or on the foot of Blue's row
            {
                Icon = 0;
                if (k == 0)
                    IY = ChartY - S * 61 / 64;
                else
                    IY = ChartY + ChartH + SY - S * 61 / 64;
            }
            else if (RowKind[i] <= 2)    // a move or own switch: 3 / 4 the balancer's, 5 / 6 own
                Icon = 3 + (RowKind[i] - 1) * 2 + k;
            else    // a join or leave: 7 / 8 joined, 9 / 10 left
                Icon = 7 + k + (RowKind[i] - 3) * 2;
            DrawIcon(C, Icon, RowX[i], IY, S);
            if (RowN[i] > 1)
            {
                C.TextSize("x" $ RowN[i], XL, TL);
                SetColor(C, 200, 200, 200, 255);
                ShadowText(C, "x" $ RowN[i], RowX[i] + S * 0.85, IY + (S - TL) / 2);
            }
            n2 = TmT.Length;
            TmX[n2] = RowX[i] + S * 21 / 64;
            TmRow[n2] = byte(k);
            TmT[n2] = RowT[i];
            TmKind[n2] = byte(Min(RowKind[i], 3));
        }
        C.FontScaleX = 1.0;
        C.FontScaleY = 1.0;
    }

    // the times, above Red's row and below Blue's: the captures' first
    // (green), then the moves' (purple), the own switches' (light grey), the
    // joins' and leaves' (grey; a run's: its first one's) - each on its
    // icon's middle, slid aside where it would cover one already there and
    // still mostly under its icon, else left out (EventTime)
    for (k = 0; k < 4; k++)
    {
        if (k == 0)
            SetColor(C, 90, 230, 90, 255);
        else if (k == 1)
            SetColor(C, 180, 140, 255, 255);
        else if (k == 2)
            SetColor(C, 200, 200, 200, 255);
        else
            SetColor(C, 160, 160, 160, 255);
        for (i = 0; i < TmT.Length; i++)
        {
            if (TmKind[i] != k)
                continue;
            if (TmRow[i] == 0)
                EventTime(C, TmT[i], TmX[i], S * 0.8, 0, RedTimeY, TimeH, X, X + W, TinyFont);
            else
                EventTime(C, TmT[i], TmX[i], S * 0.8, 1, BlueTimeY, TimeH, X, X + W, TinyFont);
        }
    }

    // the match ran out of time: a checkered flag just after the line's end,
    // standing on the chart's foot - or, where the gap now is in its way, over
    // the number (the line low, Blue stronger) or under it. Its knob's left
    // edge lines up with the number's.
    if (Link.bTLTimeUp)
    {
        S = YL * 1.8;    // fits the room kept for it, however tall the chart
        Top = ChartY + ChartH - S * 61 / 64;    // the pole's foot (y 61 of 64) on the chart's foot
        if (bGap && GapY + GapH + Edge * 2 > Top && GapY - Edge * 2 < Top + S * 61 / 64)
        {
            if (GapY + GapH / 2 > MidY)
                Top = GapY - Edge * 2 - S * 61 / 64;
            else
                Top = GapY + GapH + Edge * 2;
        }
        DrawIcon(C, 2, CX + CW + Edge * 3 + S * 5.5 / 64, Top, S);    // the knob from x 6.5, the pole at 12
    }

    // the clock: start, each label step (not too close to the end), end
    C.Font = TinyFont;
    SetColor(C, 170, 170, 170, 255);
    C.TextSize("00:00", XL, TL);
    Y = BlueTimeY + TimeH;
    ShadowText(C, "0:00", CX, Y);
    for (T = LabelStep; CW * (Dur - T) / Dur >= XL * 1.2; T += LabelStep)
    {
        C.TextSize(ClockText(T), XL, TL);
        ShadowText(C, ClockText(T), CX + CW * T / Dur - XL / 2, Y);
        C.TextSize("00:00", XL, TL);
    }
    DrawRight(C, ClockText(Dur), CX + CW, Y);
}

// The legend (DrawLegendNow), drawn again as it was (LegDrawing) while its
// place and fonts are the same: it never changes otherwise.
function DrawLegend(Canvas C, float X, float Y, float W, float YL, Font RowFont, Font SmallFont, Font TinyFont)
{
    local LegendSource From;

    From.X = X;
    From.Y = Y;
    From.W = W;
    From.YL = YL;
    From.Edge = Edge;
    From.RowF = RowFont;
    From.SmallF = SmallFont;
    From.TinyF = TinyFont;
    From.bShadows = !bNoShadows && !bSolidBack;
    if (LegDrawing == None)
        LegDrawing = new class'TeamBalanceDrawList';
    else if (From == LegDrawnFrom && LegDrawing.Tex.Length > 0)
    {
        LegDrawing.Draw(C);
        return;
    }
    LegDrawnFrom = From;
    LegDrawing.Clear();
    Keep = LegDrawing;
    DrawLegendNow(C, X, Y, W, YL, RowFont, SmallFont, TinyFont);
    Keep = None;
}

// Before the match, in the timeline's place and as big (StripRows + 1 rows of
// YL, so the window keeps its size), centred from top to bottom: the title
// "--- Match Timeline Section ---", how to see the timeline, a blank line,
// and the legend: what the timeline's marks mean, each drawn as on the
// timeline, and the marks after a name, in a grid of cells, 4 to a row
// (LegendCell), every other row a shade lighter, centred from left to
// right too:
//   Flag capture         Balancer Moves         Player Switched       Joined / left
//   Red / Blue stronger  Even teams             Balancer's tolerance  Biggest gap
//   Team sizes           Overtime               Balancing off / on    Game End
//   Killing Sprees       Multi Kills            Hat Trick             First Blood
//   Head Hunter          Voted Balancer Off     Pinned: !teams pin
function DrawLegendNow(Canvas C, float X, float Y, float W, float YL, Font RowFont, Font SmallFont, Font TinyFont)
{
    local float ColW[4], ColX[5], XL, TL, Total, Pad, RowH, MW;
    local int i, Row, Col;

    RowH = YL * LegendRowH;
    Pad = YL * 0.35;    // inside a cell, left and right
    // title 1 row, the line 1, a little gap 0.4, the legend LegendRows cells
    // high; a little above the middle of the section (LegendRaise of the
    // room to spare above it, the rest under the legend)
    Y += (YL * (StripRows + 1 - 2.4) - RowH * LegendRows) * LegendRaise;
    SectionTitle(C, "--- Match Timeline Section ---", X, Y, W, RowFont);
    Y += YL;
    C.Font = SmallFont;
    if (!bNoReminders)    // the player turned the reminders off: the line's room stays, so nothing moves
        CentredWords(C, "!teams displays this window during the match.", X, W, Y, 170, 170, 170);
    Y += YL * 1.4;
    // the marks' slot: 1.6 rows, or as wide as the widest reward sample;
    // cells as wide as the widest item in their column (the padding, the
    // mark's slot, a gap, the text, LegendScale of the small font) - both
    // measured again only for another size (LegYL, LegMW, LegColW) - the
    // block centred; too wide for the box: 4 equal columns, texts cut short
    // (LegendItem)
    if (YL != LegYL)
    {
        LegYL = YL;
        LegMW = YL * 1.6;
        C.Font = SmallFont;
        for (i = 12; i <= 16; i++)
            LegMW = FMax(LegMW, LegendSample(C, i, 0, 0, YL, false));
        for (i = 0; i < 4; i++)
            LegColW[i] = 0;
        C.FontScaleX = LegendScale;    // measured as drawn (and as Fit measures them in LegendItem)
        C.FontScaleY = LegendScale;
        for (i = 0; i < LegendItems; i++)
        {
            LegendCell(i, Row, Col);
            C.TextSize(LegendText(i), XL, TL);
            LegColW[Col] = FMax(LegColW[Col], Pad * 2 + LegMW + YL * 0.3 + XL + Edge);
        }
        C.FontScaleX = 1.0;
        C.FontScaleY = 1.0;
    }
    MW = LegMW;
    for (i = 0; i < 4; i++)
        ColW[i] = LegColW[i];
    Total = ColW[0] + ColW[1] + ColW[2] + ColW[3];
    if (Total + Edge > W)
    {
        for (i = 0; i < 4; i++)
            ColW[i] = (W - Edge) / 4;
        Total = W - Edge;
    }
    ColX[0] = X + (W - Total - Edge) / 2;
    for (i = 1; i < 5; i++)
        ColX[i] = ColX[i - 1] + ColW[i - 1];    // ColX[4]: the right edge

    // every other row a shade lighter, as the players' rows above (only as
    // far as the row has items)
    SetColor(C, 255, 255, 255, 14);
    for (Row = 1; Row < LegendRows; Row += 2)
    {
        Col = 4;    // the row's end: after its last item
        while (Col > 0 && !LegendUsed(Row, Col - 1))
            Col--;
        Box(C, ColX[0], Y + RowH * Row, ColX[Col] - ColX[0] + Edge, RowH);
    }
    // the grid: dim grey lines on every cell edge next to an item, each
    // drawn once (no brighter crossings): the rows' lines, the corners
    // included, then the columns' lines between them
    SetColor(C, 255, 255, 255, 40);
    for (Row = 0; Row <= LegendRows; Row++)
        for (Col = 0; Col < 4; Col++)
            if (LegendUsed(Row - 1, Col) || LegendUsed(Row, Col))
            {
                XL = ColW[Col];
                if (!LegendUsed(Row - 1, Col + 1) && !LegendUsed(Row, Col + 1))
                    XL += Edge;    // the last cell of the line: its corner
                Box(C, ColX[Col], Y + RowH * Row, XL, Edge);
            }
    for (Row = 0; Row < LegendRows; Row++)
        for (Col = 0; Col <= 4; Col++)
            if (LegendUsed(Row, Col - 1) || LegendUsed(Row, Col))
                Box(C, ColX[Col], Y + RowH * Row + Edge, Edge, RowH - Edge);

    for (i = 0; i < LegendItems; i++)
    {
        LegendCell(i, Row, Col);
        LegendItem(C, i, ColX[Col] + Edge + Pad, Y + RowH * Row + (RowH - YL) / 2, ColW[Col] - Pad * 2, MW, YL,
            SmallFont, TinyFont);
    }
}

// Whether the legend's cell at Row, Col has an item (LegendCell): 4 to a
// row, the last row only as far as the items go.
static function bool LegendUsed(int Row, int Col)
{
    return Row >= 0 && Col >= 0 && Col <= 3 && Row * 4 + Col < LegendItems;
}

// A section's title over the timeline or its legend, centred, in the names'
// font (RowFont) and grey, like the "Gap | Tolerance" line at the bottom.
function SectionTitle(Canvas C, string Title, float X, float Y, float W, Font RowFont)
{
    C.Font = RowFont;
    SetColor(C, 170, 170, 170, 255);
    DrawCentered(C, Title, X, W, Y);
}

// Legend item k at X, Y (a row YL high, ColW wide): its mark in a slot MW
// wide (DrawLegend), then what it means, LegendScale of the small font; for
// the marks with times on the timeline, in the colour of those times.
function LegendItem(Canvas C, int k, float X, float Y, float ColW, float MW, float YL, Font SmallFont, Font TinyFont)
{
    local float S, MidY, Th, Mark, XL, TL;
    local byte R, G, B;
    local string Text;

    S = YL * 0.9;    // an icon
    MidY = Y + YL / 2;
    Th = FMax(2, Edge * 2);    // the strength line, as on the timeline
    Text = LegendText(k);
    R = 200;
    G = 200;
    B = 200;
    switch (k)
    {
    case 0:
        DrawIcon(C, 0, X + S * 12 / 64, Y + (YL - S) / 2, S);
        R = 90;     // green, as its time
        G = 230;
        B = 90;
        break;
    case 1:
        DrawIcon(C, 3, X + S * 12 / 64, Y + (YL - S) / 2, S);
        R = 180;    // purple, as its time
        G = 140;
        B = 255;
        break;
    case 2:
        DrawIcon(C, 5, X + S * 12 / 64, Y + (YL - S) / 2, S);
        break;
    case 3:
        DrawIcon(C, 7, X + S * 12 / 64, Y + (YL - S) / 2, S);
        R = 160;    // grey, as its time
        G = 160;
        B = 160;
        DrawIcon(C, 9, X + S * 0.75 + S * 12 / 64, Y + (YL - S) / 2, S);
        break;
    case 4:    // a step from Red stronger down to Blue stronger, over the dashed middle
        SetColor(C, 255, 255, 255, 90);
        DashLine(C, X, MidY - Edge / 2, MW, false);
        StrengthColor(C, 1);
        Box(C, X, MidY - YL * 0.3 - Th / 2, MW / 2, Th);
        StrengthJump(C, X + MW / 2, MidY - YL * 0.3, MidY + YL * 0.3, MidY, Th);
        StrengthColor(C, -1);
        Box(C, X + MW / 2, MidY + YL * 0.3 - Th / 2, MW / 2, Th);
        break;
    case 5:    // the even band on the chart's ground
        SetColor(C, 255, 255, 255, 14);
        Box(C, X, Y + YL * 0.1, MW, YL * 0.8);
        SetColor(C, 180, 140, 255, 40);
        Box(C, X, MidY - YL * 0.2, MW, YL * 0.4);
        SetColor(C, 255, 255, 255, 90);
        DashLine(C, X, MidY - Edge / 2, MW, false);
        break;
    case 6:    // the dotted tolerance lines, red-tinted above, blue-tinted below
        SetColor(C, 255, 120, 120, 120);
        DashLine(C, X, MidY - YL * 0.25 - Edge / 2, MW, true);
        SetColor(C, 120, 170, 255, 120);
        DashLine(C, X, MidY + YL * 0.25 - Edge / 2, MW, true);
        break;
    case 7:    // the biggest gap's dot on the line
        StrengthColor(C, 1);
        Box(C, X, MidY - Th / 2, MW, Th);
        Mark = Th * 2.5;
        SetColor(C, 255, 255, 255, 255);
        Box(C, X + MW / 2 - Mark / 2, MidY - Mark / 2, Mark, Mark);
        StrengthColor(C, 1);
        Box(C, X + MW / 2 - Mark / 2 + Edge, MidY - Mark / 2 + Edge, Mark - Edge * 2, Mark - Edge * 2);
        break;
    case 8:    // a size change: the tick and "5v4"
        SetColor(C, 200, 200, 200, 150);
        Box(C, X + Edge, Y + YL * 0.6, Edge, YL * 0.3);
        C.Font = TinyFont;
        C.FontScaleX = CapTimeScale;
        C.FontScaleY = CapTimeScale;
        C.TextSize("5v4", XL, TL);
        SetColor(C, 190, 190, 190, 220);
        ShadowText(C, "5v4", X + Edge * 4, Y + YL * 0.9 - TL);
        C.FontScaleX = 1.0;
        C.FontScaleY = 1.0;
        break;
    case 9:    // where overtime began: the orange line and "OT"
        SetColor(C, 255, 160, 60, 180);
        Box(C, X + Edge, Y + YL * 0.1, Edge, YL * 0.8);
        C.Font = TinyFont;
        C.FontScaleX = CapTimeScale;
        C.FontScaleY = CapTimeScale;
        ShadowText(C, "OT", X + Edge * 4, Y + YL * 0.15);
        C.FontScaleX = 1.0;
        C.FontScaleY = 1.0;
        break;
    case 10:    // a greyed stretch with the "no" sign, then the logo
        S = YL * 0.77;
        SetColor(C, 255, 255, 255, 14);
        Box(C, X, Y + YL * 0.1, MW, YL * 0.8);
        SetColor(C, 200, 200, 200, 30);
        Box(C, X, Y + YL * 0.1, MW / 2, YL * 0.8);
        SetColor(C, 255, 255, 255, 255);
        Tile(C, LogoTex, X, Y + (YL - S) / 2, S, S, 128, 0, 128, 128);
        Tile(C, LogoTex, X + MW - S, Y + (YL - S) / 2, S, S, 0, 0, 128, 128);
        break;
    case 11:
        DrawIcon(C, 2, X + S * 12 / 64, Y + (YL - S) / 2, S);
        break;
    case 12:    // the rewards after a name, as RewardBadges draws them
    case 13:
    case 14:
    case 15:
    case 16:
        C.Font = SmallFont;
        LegendSample(C, k, X, Y, YL, true);
        break;
    case 17:    // after a name: voted balancing off (!voteoff)
        S = YL * 0.75;
        DrawIcon(C, 11, X + S * 12 / 64, Y + (YL - S) / 2, S);
        break;
    case 18:    // after your name: your display is pinned
        S = YL * 0.75;
        DrawIcon(C, 12, X + S * 12 / 64, Y + (YL - S) / 2, S);
        break;
    }
    C.Font = SmallFont;
    C.FontScaleX = LegendScale;
    C.FontScaleY = LegendScale;
    Text = Fit(C, Text, ColW - MW - YL * 0.3);    // (TextSize, so Fit, measures at the scale)
    C.TextSize(Text, XL, TL);
    DrawWords(C, Text, X + MW + YL * 0.3, Y + (YL - TL) / 2, R, G, B);
    C.FontScaleX = 1.0;
    C.FontScaleY = 1.0;
}

// Legend item k's sample of a reward after a name (12 to 16): its icon and
// short name, as RewardBadges draws them - a Rampage, a Multi Kill, a Hat
// Trick, First Blood, Head Hunter. Returns the width; draws only with bDraw.
function float LegendSample(Canvas C, int k, float X, float Y, float YL, bool bDraw)
{
    switch (k)
    {
    case 12: return Badge(C, 13, 1, "", X, Y, YL, bDraw);
    case 13: return Badge(C, 14, 7, "", X, Y, YL, bDraw);
    case 14: return Badge(C, 16, 15, "", X, Y, YL, bDraw);
    case 15: return Badge(C, 1, 13, "", X, Y, YL, bDraw);
    case 16: return Badge(C, 15, 14, "", X, Y, YL, bDraw);
    }
    return 0;
}

// What legend item k means (LegendItem).
function string LegendText(int k)
{
    switch (k)
    {
    case 0:  return "Flag capture";
    case 1:  return "Balancer Moves";
    case 2:  return "Player Switched";
    case 3:  return "Joined / left";
    case 4:  return "Red / Blue stronger";
    case 5:  return "Even teams";
    case 6:  return "Balancer's tolerance";
    case 7:  return "Biggest gap";
    case 8:  return "Team sizes";
    case 9:  return "Overtime";
    case 10: return "Balancing off / on";
    case 11: return "Game End";
    case 12: return "Killing Sprees";
    case 13: return "Multi Kills";
    case 14: return "Hat Trick (3 caps)";
    case 15: return "First Blood";
    case 16: return "Head Hunter";
    case 17: return "Voted Balancer Off";
    case 18: return "Pinned: !teams pin";
    }
    return "";
}

// Where legend item k goes: 4 to a row (LegendRows rows).
static function LegendCell(int k, out int Row, out int Col)
{
    Row = k / 4;
    Col = k - Row * 4;    // no int % in UnrealScript
}

// The next label step of the clock: 30 s, 1, 2, 5, 10, 15, 30 min.
static function int NextClockStep(int Step)
{
    if (Step < 60)
        return 60;
    if (Step < 120)
        return 120;
    if (Step < 300)
        return 300;
    if (Step < 600)
        return 600;
    if (Step < 900)
        return 900;
    return 1800;
}

// The strength line's colour for gap V (half points, + Red stronger): red
// above the middle, blue below it, purple right on it.
function StrengthColor(Canvas C, int V)
{
    if (V > 0)
        SetColor(C, 255, 80, 80, 255);
    else if (V < 0)
        SetColor(C, 90, 150, 255, 255);
    else
        SetColor(C, 180, 140, 255, 255);
}

// The strength line's jump at X from Y1 to Y2, Th thick: red where it is
// above the middle (MidY), blue below it.
function StrengthJump(Canvas C, float X, float Y1, float Y2, float MidY, float Th)
{
    local float Top, Bot;

    Top = FMin(Y1, Y2) - Th / 2;
    Bot = FMax(Y1, Y2) + Th / 2;
    if (Top < MidY)
    {
        SetColor(C, 255, 80, 80, 255);
        Box(C, X - Th / 2, Top, Th, FMin(Bot, MidY) - Top);
    }
    if (Bot > MidY)
    {
        SetColor(C, 90, 150, 255, 255);
        Box(C, X - Th / 2, FMax(Top, MidY), Th, Bot - FMax(Top, MidY));
    }
}

// Icon Index of the Icons picture (Tools\BuildLogo.ps1, 4 to a row: 0 yellow
// flag, 2 checkered flag, 3/4 the balancer moved Red to Blue / Blue to Red,
// 5/6 own switch Red to Blue / Blue to Red, 7/8 joined Red / Blue, 9/10 left
// Red / Blue, 11 voted balancing off, 12 pinned), S tall, with x 12 of its cell (a flag's pole) at X, its top at Y.
function DrawIcon(Canvas C, int Index, float X, float Y, float S)
{
    SetColor(C, 255, 255, 255, 255);
    Tile(C, IconTex, X - S * 12 / 64, Y, S, S, (Index - (Index / 4) * 4) * 64, (Index / 4) * 64, 64, 64);    // no int % in UnrealScript
}

// Change k of the strength: its second T and its gap V in half points (+
// Red stronger). False for "nobody to compare" (".") or past the end. From
// StrT / StrV, read from Link.TLStrength when it changes (ReadStrength).
function bool StrengthChange(int k, out int T, out int V)
{
    if (k >= StrT.Length)
        return false;
    T = StrT[k];
    if (StrOK[k] == 0)
        return false;
    V = StrV[k];
    return true;
}

// The strength (TLStrength: 3-character records, the second in two TLChars
// and the value) as numbers, read again only when it has changed: the
// timeline looks its changes up many times a frame.
function ReadStrength()
{
    local int k, n, c;

    if (StrSrc == Link.TLStrength)
        return;
    ListsRead++;    // the timeline is drawn anew (DrawTimeline)
    StrSrc = Link.TLStrength;
    n = Len(StrSrc) / 3;
    StrT.Length = n;
    StrV.Length = n;
    StrOK.Length = n;
    for (k = 0; k < n; k++)
    {
        StrT[k] = InStr(TLChars, Mid(StrSrc, k * 3, 1)) * 64 + InStr(TLChars, Mid(StrSrc, k * 3 + 1, 1));
        c = InStr(TLChars, Mid(StrSrc, k * 3 + 2, 1));
        StrOK[k] = byte(c >= 0);
        StrV[k] = c - 32;
    }
}

// The timeline's event lists as numbers, read again only when one has
// changed: list L (0 balancing off / on, 1 joins, 2 leaves, 3 captures, 4
// the balancer's moves, 5 own switches) is EvT / EvTeam from EvFirst[L],
// EvCount[L] long (NextOf); the team sizes are SzT / SzA / SzB (NextSizeOf).
function ReadEvents()
{
    local int L, T, A, B;
    local string Rest, Item;

    if (EvSrc[0] == Link.TLOnOff && EvSrc[1] == Link.TLJoins && EvSrc[2] == Link.TLLeaves
        && EvSrc[3] == Link.TLCaps && EvSrc[4] == Link.TLMoves && EvSrc[5] == Link.TLSwitches
        && SzSrc == Link.TLSizes)
        return;
    ListsRead++;
    EvSrc[0] = Link.TLOnOff;
    EvSrc[1] = Link.TLJoins;
    EvSrc[2] = Link.TLLeaves;
    EvSrc[3] = Link.TLCaps;
    EvSrc[4] = Link.TLMoves;
    EvSrc[5] = Link.TLSwitches;
    EvT.Length = 0;
    EvTeam.Length = 0;
    for (L = 0; L < 6; L++)
    {
        EvFirst[L] = EvT.Length;
        Rest = EvSrc[L];
        while (NextEvent(Rest, T, Item))
        {
            EvT[EvT.Length] = T;
            EvTeam[EvTeam.Length] = Item;
        }
        EvCount[L] = EvT.Length - EvFirst[L];
    }
    SzSrc = Link.TLSizes;
    SzT.Length = 0;
    SzA.Length = 0;
    SzB.Length = 0;
    Rest = SzSrc;
    while (NextSizes(Rest, T, A, B))
    {
        SzT[SzT.Length] = T;
        SzA[SzA.Length] = A;
        SzB[SzB.Length] = B;
    }
}

// The next event of list L (ReadEvents) after number j - start with j = -1:
// its second T and its team or kind Item ("r", "b"; "f" off, "n" on).
function bool NextOf(int L, out int j, out int T, out string Item)
{
    if (j < 0)
        j = EvFirst[L];
    else
        j++;
    if (j >= EvFirst[L] + EvCount[L])
        return false;
    T = EvT[j];
    Item = EvTeam[j];
    return true;
}

// The next change of the team sizes (ReadEvents) after number j - start
// with j = -1: its second T and the sizes A (Red) and B (Blue).
function bool NextSizeOf(out int j, out int T, out int A, out int B)
{
    j++;
    if (j >= SzT.Length)
        return false;
    T = SzT[j];
    A = SzA[j];
    B = SzB[j];
    return true;
}

// The strength at second Time: the last change at or before it. False when
// there is none (or a team was empty then).
function bool StrengthAtTime(int Time, out int V)
{
    local int k;

    k = StrengthIndex(Time);
    if (k < 0 || StrOK[k] == 0)
        return false;
    V = StrV[k];
    return true;
}

// The last change of the strength at or before second Time (-1: none):
// halving the changes, which come in time order - the team-size labels ask
// for each of theirs every frame, so no going through them all.
function int StrengthIndex(int Time)
{
    local int Lo, Hi, M;

    Lo = 0;
    Hi = StrT.Length - 1;
    while (Lo <= Hi)
    {
        M = (Lo + Hi) / 2;
        if (StrT[M] <= Time)
            Lo = M + 1;
        else
            Hi = M - 1;
    }
    return Hi;
}

// The lowest (Lo) and highest (Hi) gap the strength line has from second T0
// to T1, in half points (+ Red stronger). False when it has none there.
function bool StrengthRange(int T0, int T1, out int Lo, out int Hi)
{
    local int k, V;
    local bool bAny;

    if (StrengthAtTime(T0, V))
    {
        Lo = V;
        Hi = V;
        bAny = true;
    }
    for (k = StrengthIndex(T0) + 1; k < StrT.Length && StrT[k] <= T1; k++)
    {
        if (StrOK[k] == 0)
            continue;
        V = StrV[k];
        if (!bAny || V < Lo)
            Lo = V;
        if (!bAny || V > Hi)
            Hi = V;
        bAny = true;
    }
    return bAny;
}

// One icon of a timeline row (DrawTimelineNow) into RowX ... in order of
// place: Kind (0 capture, 1 move, 2 own switch, 3 join, 4 leave) at X, of
// second T, N of them (a run of joins or leaves).
function AddRowIcon(float X, int Kind, int T, int N)
{
    local int i;

    i = RowX.Length;
    while (i > 0 && RowX[i - 1] > X)
        i--;
    RowX.Insert(i, 1);
    RowX[i] = X;
    RowW.Insert(i, 1);
    RowKind.Insert(i, 1);
    RowKind[i] = Kind;
    RowT.Insert(i, 1);
    RowT[i] = T;
    RowN.Insert(i, 1);
    RowN[i] = N;
}

// An event's time ("7:31") in the small font scaled down (CapTimeScale),
// centred on X, the middle of its icon (IconW wide), in a time row (Row 0 at
// RowY above Red's flags, 1 below Blue's), kept between MinX and MaxX, in
// the current colour. Where it would cover a time already in that row this
// frame (TimeL/TimeR/TimeRow), slid just clear of it, to the nearer side,
// as long as at least half of it is still under its icon; else left out.
function EventTime(Canvas C, int T, float X, float IconW, byte Row, float RowY, float RowH, float MinX, float MaxX,
                   Font TinyFont)
{
    local float XL, YL, L, Try, Best;
    local int i, n;
    local bool bFound;
    local string S;

    S = ClockText(T);
    C.Font = TinyFont;
    C.TextSize(S, XL, YL);    // at full size, then scaled down
    XL *= CapTimeScale;
    YL *= CapTimeScale;
    L = FClamp(X - XL / 2, MinX, MaxX - XL);
    if (!TimeClear(L, XL, Row))
    {
        for (i = 0; i < TimeL.Length; i++)
        {
            if (TimeRow[i] != Row)
                continue;
            for (n = 0; n < 2; n++)    // just left of that time, just right of it
            {
                if (n == 0)
                    Try = TimeL[i] - XL;
                else
                    Try = TimeR[i];
                if (Try < MinX || Try + XL > MaxX
                    || FMin(Try + XL, X + IconW / 2) - FMax(Try, X - IconW / 2) < XL / 2
                    || !TimeClear(Try, XL, Row))
                    continue;
                if (!bFound || Abs(Try - L) < Abs(Best - L))
                    Best = Try;
                bFound = true;
            }
        }
        if (!bFound)
            return;
        L = Best;
    }
    i = TimeL.Length;
    TimeL[i] = L - Edge * 2;
    TimeR[i] = L + XL + Edge * 2;
    TimeRow[i] = Row;
    C.FontScaleX = CapTimeScale;
    C.FontScaleY = CapTimeScale;
    ShadowText(C, S, L, RowY + (RowH - YL) / 2);
    C.FontScaleX = 1.0;
    C.FontScaleY = 1.0;
}

// Whether a time from L, XL wide, covers none already in time row Row
// (EventTime).
function bool TimeClear(float L, float XL, byte Row)
{
    local int i;

    for (i = 0; i < TimeL.Length; i++)
        if (TimeRow[i] == Row && L < TimeR[i] && L + XL > TimeL[i])
            return false;
    return true;
}

// The next entry of TLSizes (",95=FE,"): its second and the team sizes, Red
// then Blue. False when there is none left.
function bool NextSizes(out string Rest, out int T, out int A, out int B)
{
    local int i;
    local string Item;

    while (Left(Rest, 1) == ",")
        Rest = Mid(Rest, 1);
    if (Rest == "")
        return false;
    i = InStr(Rest, ",");
    if (i < 0)
    {
        Item = Rest;
        Rest = "";
    }
    else
    {
        Item = Left(Rest, i);
        Rest = Mid(Rest, i);
    }
    i = InStr(Item, "=");
    if (i < 0)
        return false;
    T = int(Left(Item, i));
    A = InStr(TLChars, Mid(Item, i + 1, 1));
    B = InStr(TLChars, Mid(Item, i + 2, 1));
    return true;
}

// The next event of a list like ",312r,330b,": its second and its team
// letter. False when there is none left.
function bool NextEvent(out string Rest, out int T, out string Team)
{
    local int i;
    local string Item;

    while (Left(Rest, 1) == ",")
        Rest = Mid(Rest, 1);
    if (Rest == "")
        return false;
    i = InStr(Rest, ",");
    if (i < 0)
    {
        Item = Rest;
        Rest = "";
    }
    else
    {
        Item = Left(Rest, i);
        Rest = Mid(Rest, i);
    }
    Team = Right(Item, 1);
    T = int(Left(Item, Len(Item) - 1));
    return true;
}

// "8:05" (UnrealScript's % is float-only).
static function string ClockText(int T)
{
    local int M;

    M = T / 60;
    return M $ ":" $ Right("0" $ (T - M * 60), 2);
}

// S centred in the box, in the current colour.
function DrawCentered(Canvas C, string S, float X0, float W, float Y)
{
    local float XL, YL;

    C.TextSize(S, XL, YL);
    ShadowText(C, S, X0 + (W - XL) / 2, Y);
}

// S, cut short with "..." if it is wider than MaxW: the longest start of it
// that fits with "...", found by halving (a long name cut every frame takes
// about 5 measurements, not up to 20).
function string Fit(Canvas C, string S, float MaxW)
{
    local float XL, YL;
    local int Lo, Hi, M;

    C.TextSize(S, XL, YL);
    if (XL <= MaxW)
        return S;
    Lo = 1;    // at least one letter, as before
    Hi = Len(S) - 1;
    while (Lo < Hi)
    {
        M = (Lo + Hi + 1) / 2;
        C.TextSize(Left(S, M) $ "...", XL, YL);
        if (XL <= MaxW)
            Lo = M;
        else
            Hi = M - 1;
    }
    return Left(S, Lo) $ "...";
}

// A name without colour codes (Chr(27) and three colour bytes).
static function string NoColors(string S)
{
    local int i;

    i = InStr(S, Chr(27));
    while (i >= 0)
    {
        S = Left(S, i) $ Mid(S, i + 4);
        i = InStr(S, Chr(27));
    }
    return S;
}

defaultproperties
{
    bActive=True
    bVisible=True
    FlagTex=Texture'TeamBalanceTeams_V3.FlagAtlas'
    LogoTex=Texture'TeamBalanceTeams_V3.Logo'
    IconTex=Texture'TeamBalanceTeams_V3.Icons'
    DashTex=Texture'TeamBalanceTeams_V3.Dashes'
    ListsReadAt=-1
    TLReadAt=-1
}
