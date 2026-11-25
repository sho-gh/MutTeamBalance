//=============================================================================
// TeamBalanceRatings_TAM
// Team Arena Master ratings: System\TeamBalanceRatings_TAM.ini, the same lines
// as TeamBalanceRatings.ini under its own first line:
//
//   [TeamBalance.TeamBalanceRatings_TAM]
//
// Used in Team Arena Master once it has MinSpreadPlayers rated players
// (MutTeamBalance.ChooseRatings); until then TAM uses the CTF ratings.
//=============================================================================
class TeamBalanceRatings_TAM extends TeamBalanceRatingsBase
    config(TeamBalanceRatings_TAM);

defaultproperties
{
}
