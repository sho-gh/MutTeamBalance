//=============================================================================
// TeamBalanceRatings_BR
// Bombing Run ratings: System\TeamBalanceRatings_BR.ini, the same lines as
// TeamBalanceRatings.ini under its own first line:
//
//   [TeamBalance.TeamBalanceRatings_BR]
//
// Used in Bombing Run once it has MinSpreadPlayers rated players
// (MutTeamBalance.ChooseRatings); until then Bombing Run uses the CTF ratings.
//=============================================================================
class TeamBalanceRatings_BR extends TeamBalanceRatingsBase
    config(TeamBalanceRatings_BR);

defaultproperties
{
}
