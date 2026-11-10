//=============================================================================
// TeamBalanceDisplaySettings  (package TeamBalanceTeams_V1)
// The player's own team display choices, saved in their User.ini as
// [TeamDisplay TeamBalanceDisplaySettings]. A class's own config section is
// named after its package ([TeamBalanceTeams_V1.TeamBalanceTeamsView]), so a
// later version of the display in a new package (TeamBalanceTeams_V2 ...)
// would start from the defaults; this section has no package in its name,
// so the next version finds the choices where this one left them. Later
// versions keep this class's name, the object's name ("TeamDisplay") and
// these variables (new ones can be added).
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

// The saved choices (read from User.ini as the object is made).
static function TeamBalanceDisplaySettings Load()
{
    return new(None, "TeamDisplay") class'TeamBalanceDisplaySettings';
}

defaultproperties
{
    bSpecHidden=True
}
