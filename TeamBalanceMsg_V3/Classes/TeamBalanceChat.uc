//=============================================================================
// TeamBalanceChat  (package TeamBalanceMsg_V3)
// One per player, owned by their PlayerController and replicated only to
// them. The mutator sends its chat lines through ClientChat, which adds the
// line to the HUD's chat area with the server's display time (ChatSeconds)
// and to the console and chat history, as the game does with chat.
//
// The game's own way (PlayerController.TeamMessage with no sender) shows the
// line for a fixed 3 seconds, which the server cannot change.
//
// When the actor has arrived on the client, it tells the server (ServerReady).
// Until then the mutator sends its lines the old way, so none are lost.
//
// Waiting to be switched ("You switch to Red at your next death", "You will
// swap to Blue with X"): ClientPin shows the chat line for up to Seconds and
// keeps the matching top notice fully visible for that long, by showing it
// again in the same place every half second (the HUD fades a notice over its
// whole life, so a long life alone would make it faint). ClientUnpin removes
// both as soon as the switch is done or cancelled. The HUD's notice list is
// never touched directly (too big to reach from here: UnrealScript copies at
// most 255 bytes); TeamBalanceMessage.RefreshWait goes through the HUD's own
// LocalizedMessage.
//=============================================================================
class TeamBalanceChat extends ReplicationInfo;

const RefreshInterval = 0.5;

var bool   bReady;       // server side: the client has this actor and can take ClientChat
var float  PinUntil;     // client: keep the "you will switch" notice up until then (0 = none)
var float  NextRefresh;  // client: when to show it again
var string PinnedText;   // client: the chat line to remove when the switch is done

replication
{
    reliable if (Role == ROLE_Authority)
        ClientChat, ClientPin, ClientUnpin;
    reliable if (Role < ROLE_Authority)
        ServerReady;
}

simulated event PostNetBeginPlay()
{
    Super.PostNetBeginPlay();
    if (Role < ROLE_Authority)
        ServerReady();
}

function ServerReady()
{
    bReady = true;
}

// On the owning client: S stays on screen for Seconds.
simulated function ClientChat(string S, int Seconds)
{
    local PlayerController PC;

    PC = Level.GetLocalPlayerController();
    if (PC == None)
        return;
    class'TeamBalanceChatLine'.default.Lifetime = Max(Seconds, 1);
    if (PC.myHUD != None)
        PC.myHUD.AddTextMessage(S, class'TeamBalanceChatLine', None);
    if (PC.Player != None && PC.Player.Console != None)
        PC.Player.Console.Chat(S, Max(Seconds, 1), None);
}

// The "you will switch" chat line S, and the top notice that goes with it,
// stay up for Seconds or until ClientUnpin.
simulated function ClientPin(string S, int Seconds)
{
    ClientChat(S, Seconds);
    PinnedText  = S;
    PinUntil    = Level.TimeSeconds + Max(Seconds, 1);
    NextRefresh = Level.TimeSeconds + RefreshInterval;
}

// The switch is done or cancelled: remove the notice and the chat line now.
simulated function ClientUnpin()
{
    local PlayerController PC;
    local int i;

    PinUntil = 0.0;
    PC = Level.GetLocalPlayerController();
    if (PC == None || PC.myHUD == None)
        return;
    if (PinnedText != "")
    {
        for (i = 0; i < ArrayCount(PC.myHUD.TextMessages); i++)
            if (PC.myHUD.TextMessages[i].Text == PinnedText)
                PC.myHUD.TextMessages[i].MessageLife = Level.TimeSeconds - 1.0;
        PinnedText = "";
    }
    class'TeamBalanceMessage'.static.RefreshWait(PC, true);
}

// While pinned: show the waiting notice again every half second, so it stays
// fully visible. After PinUntil it is left to fade out as usual.
simulated event Tick(float DeltaTime)
{
    if (PinUntil <= 0.0 || Role == ROLE_Authority)
        return;
    if (Level.TimeSeconds > PinUntil)
    {
        PinUntil = 0.0;
        return;
    }
    if (Level.TimeSeconds < NextRefresh)
        return;
    NextRefresh = Level.TimeSeconds + RefreshInterval;
    class'TeamBalanceMessage'.static.RefreshWait(Level.GetLocalPlayerController(), false);
}

defaultproperties
{
    bAlwaysRelevant=False
    bOnlyRelevantToOwner=True
    RemoteRole=ROLE_SimulatedProxy
    NetUpdateFrequency=1.0
}
