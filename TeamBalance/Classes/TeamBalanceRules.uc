//=============================================================================
// TeamBalanceRules
// Sees every kill for MutTeamBalance.NoteKill, which counts each player's
// killing sprees, multi-kills, First Blood and headshots for the team
// display. The game passes each kill to its rules (GameInfo /
// TeamGame.ScoreKill), teamkills and suicides too. UTComp's warmup ends with
// Reset() on every actor: the match's counts start again with the real match
// (MutTeamBalance.GameReset; not a round-based game's later resets).
//=============================================================================
class TeamBalanceRules extends GameRules;

var MutTeamBalance Mut;

// A pawn is about to die (Pawn.Died asks the rules first, then scores the
// kill: ScoreKill). Unless a rule after this one prevents it, its damage type
// is kept for NoteKill, which tells a headshot by it.
function bool PreventDeath(Pawn Killed, Controller Killer, class<DamageType> damageType, vector HitLocation)
{
    if (Super.PreventDeath(Killed, Killer, damageType, HitLocation))
        return true;
    if (Mut != None)
        Mut.DeathType = damageType;
    return false;
}

function ScoreKill(Controller Killer, Controller Killed)
{
    if (Mut != None)
        Mut.NoteKill(Killer, Killed);
    Super.ScoreKill(Killer, Killed);
}

function Reset()
{
    Super.Reset();
    if (Mut != None)
        Mut.GameReset();
}
