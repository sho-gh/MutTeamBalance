//=============================================================================
// TeamBalanceDisplaySettings  (package TeamBalanceTeams_V3)
// The player's own team display choices, saved in their User.ini as
// [TeamDisplay TeamBalanceDisplaySettings]. A class's own config section is
// named after its package ([TeamBalanceTeams_V3.TeamBalanceTeamsView]), so a
// later version of the display in a new package (TeamBalanceTeams_V4 ...)
// would start from the defaults; this section has no package in its name,
// so the next version finds the choices where this one left them (V2 and V3
// read what V1 saved). Later
// versions keep this class's name, the object's name ("TeamDisplay") and
// these variables (new ones can be added: V3 added NoticePlace and
// NoticeHeight).
// Changed with the settings window (TeamBalanceMenu: !teams menu) and the
// player's commands (!teams pin, !teams while spectating).
//=============================================================================
class TeamBalanceDisplaySettings extends Object
    config(User)
    PerObjectConfig;

var config bool bPinned;        // the teams stay up while the player is dead or spectating (TeamsDisplay pin, !teams pin)
var config bool bSpecHidden;    // spectating during the match: the spectator view is off (!teams; off until turned on)
var config bool bNoShadows;     // the display's text without its dark shadow (TeamsDisplay shadows)
var config bool bEndTeams;      // when the match ends: the final teams instead of the scoreboard (the scoreboard key still shows it)
var config bool bEndShot;       // when the match ends: a screenshot of the final teams (ScreenShots\TB-<map>-<date>-<time>)
var config bool bNoReminders;   // no reminders of !teams: the server's spectator hint, the window's "!teams displays this window" line
var config bool bNoLegend;      // before the match, the team window without its "Match Timeline Section" (the icon legend)
var config byte NoticePlace;    // the balancer's notices: 1 at the top (with the game's), 2 lower down, 3 chat only (none on screen); 0 = not picked yet: the server's choice
var config byte NoticeHeight;   // ...lower down: how far, in percent of the screen height (70, 75 or 80); 0 = not picked yet: the server's

// The saved choices (read from User.ini as the object is made).
static function TeamBalanceDisplaySettings Load()
{
    return new(None, "TeamDisplay") class'TeamBalanceDisplaySettings';
}

defaultproperties
{
    bSpecHidden=True
}
