//=============================================================================
// TeamBalanceChatLine  (package TeamBalanceMsg_V3)
// A white chat line, like the game's own plain-text lines, except that it
// stays on screen for Lifetime seconds. TeamBalanceChat sets Lifetime from the
// server's ChatSeconds just before adding each line: the HUD reads it once,
// when the line is added.
// The game shows text without a sender (the mutator's lines) for 3 seconds,
// and player chat for 6.
//=============================================================================
class TeamBalanceChatLine extends LocalMessage;

defaultproperties
{
    bIsSpecial=False
    bIsConsoleMessage=True
    Lifetime=6
    DrawColor=(R=255,G=255,B=255,A=255)
}
