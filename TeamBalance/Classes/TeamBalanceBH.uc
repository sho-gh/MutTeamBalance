//=============================================================================
// TeamBalanceBH
// Watches say and team-say chat for !balance and !teams and hands it to the
// mutator. AcceptBroadcastText runs once per receiver, so we react only when
// the receiver is the sender (team chat reaches the sender too, since they
// are on their own team). A command line reaches only the player who typed
// it, so commands don't fill everyone's chat; WebAdmin's console (a
// MessagingSpectator) still gets it.
// The stock handler chain calls AcceptBroadcastText TWICE per receiver (once
// from the chain's own Accept, once from BroadcastText being passed down), so
// the same message in the same tick is handled only once.
// It also holds back the game's own "X is now on Blue." line while the
// mutator switches X, and through that line lets the mutator refuse an
// unfair switch a player makes themselves (AcceptBroadcastLocalized), and
// the game's "X became a spectator." for a player moved there for idling.
//=============================================================================
class TeamBalanceBH extends BroadcastHandler;

var MutTeamBalance Mut;
var PlayerReplicationInfo LastSender;
var string LastMsg;
var float  LastTime;

function bool AcceptBroadcastText(PlayerController Receiver, PlayerReplicationInfo SenderPRI, out string Msg, optional name Type)
{
    if (Mut != None && (Type == 'Say' || Type == 'TeamSay') && SenderPRI != None && Receiver != None)
    {
        if (Receiver.PlayerReplicationInfo != SenderPRI)
        {
            if (Mut.IsChatCommand(Locs(Msg)) && MessagingSpectator(Receiver) == None)
                return false;
        }
        else if (!(SenderPRI == LastSender && Msg == LastMsg && Level.TimeSeconds == LastTime))
        {
            LastSender = SenderPRI;
            LastMsg    = Msg;
            LastTime   = Level.TimeSeconds;
            Mut.HandleChat(Receiver, Msg);
        }
    }
    return Super.AcceptBroadcastText(Receiver, SenderPRI, Msg, Type);
}

// The game's own "X is now on Blue." chat line (GameMessage switch 3), sent
// by its ChangeTeam once the player is on the new team and before it kills
// their pawn for the switch. Held back for a player the mutator is switching
// right now when it announces the move itself (bAnnounce), so players don't
// see it twice; never judged as an own switch. For anyone else it is the
// first sign of a switch they made themselves: the mutator may refuse it and
// put them back (RefuseSwitch, at the first receiver), and then the line is
// held back from everyone.
function bool AcceptBroadcastLocalized(PlayerController Receiver, Actor Sender, class<LocalMessage> Message,
    optional int Switch, optional PlayerReplicationInfo RelatedPRI_1, optional PlayerReplicationInfo RelatedPRI_2,
    optional Object Obj)
{
    if (Mut != None && Switch == 3 && RelatedPRI_1 != None && TeamInfo(Obj) != None
        && ClassIsChildOf(Message, class'GameMessage'))
    {
        if (RelatedPRI_1 == Mut.MovingPRI)
        {
            if (Mut.bAnnounce)
                return false;
        }
        else if (RelatedPRI_1.Team != Obj || Mut.RefuseSwitch(RelatedPRI_1, TeamInfo(Obj)))
            return false;
    }
    // The game's "X became a spectator." (switch 14) for a player the mutator
    // moves there for idling: its own line says why (MoveIdle).
    if (Mut != None && Switch == 14 && RelatedPRI_1 != None && RelatedPRI_1 == Mut.IdlePRI
        && ClassIsChildOf(Message, class'GameMessage'))
        return false;
    return Super.AcceptBroadcastLocalized(Receiver, Sender, Message, Switch, RelatedPRI_1, RelatedPRI_2, Obj);
}

defaultproperties
{
}
