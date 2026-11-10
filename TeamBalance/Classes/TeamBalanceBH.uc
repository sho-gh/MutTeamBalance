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
// mutator switches X (AcceptBroadcastLocalized).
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

// The game's own "X is now on Blue." chat line (GameMessage switch 3) for a
// player the mutator is switching right now: the mutator announces the move
// itself, so players saw it twice.
function bool AcceptBroadcastLocalized(PlayerController Receiver, Actor Sender, class<LocalMessage> Message,
    optional int Switch, optional PlayerReplicationInfo RelatedPRI_1, optional PlayerReplicationInfo RelatedPRI_2,
    optional Object Obj)
{
    if (Mut != None && Mut.MovingPRI != None && Switch == 3 && RelatedPRI_1 == Mut.MovingPRI
        && ClassIsChildOf(Message, class'GameMessage'))
        return false;
    return Super.AcceptBroadcastLocalized(Receiver, Sender, Message, Switch, RelatedPRI_1, RelatedPRI_2, Obj);
}

defaultproperties
{
}
