//=============================================================================
// TeamBalanceRatingsBase
// The fields of a ratings file, for the one class per file under it
// (TeamBalanceRatings = CTF, TeamBalanceRatings_BR, TeamBalanceRatings_TAM).
// It has no file of its own and stays empty: the engine gives a class whose
// file is missing a copy of its parent's settings, so if the game types'
// classes were under TeamBalanceRatings, a missing TeamBalanceRatings_BR.ini
// would quietly hold the CTF ratings (seen in a test).
//=============================================================================
class TeamBalanceRatingsBase extends Object
    abstract
    config(TeamBalanceRatingsBase);

struct RatingEntry
{
    var string Guid;
    var float  Elo;
    var float  Mu;
    var float  Sigma;
    var float  Rating;
};

var config int    FormatVersion;
var config string GeneratedAt;
var config int    ExpectedCount;

var config array<RatingEntry> PlayerRatings;

defaultproperties
{
}
