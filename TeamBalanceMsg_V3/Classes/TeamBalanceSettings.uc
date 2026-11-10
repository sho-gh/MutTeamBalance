//=============================================================================
// TeamBalanceSettings  (package TeamBalanceMsg_V3)
// Carries the server's notice wording, font sizes and display times to every
// player. The mutator spawns one per map and fills it from its settings; when
// it arrives on a client, the values are copied into TeamBalanceMessage.
//=============================================================================
class TeamBalanceSettings extends ReplicationInfo;

var string Text[16];
var int    PublicFontSize, YouFontSize;
var int    PublicSeconds, YouSeconds;

replication
{
    reliable if (Role == ROLE_Authority)
        Text, PublicFontSize, YouFontSize, PublicSeconds, YouSeconds;
}

// Copies everything into TeamBalanceMessage. Runs on the server when the
// mutator has filled it in, and on each client whenever values arrive.
simulated function Apply()
{
    local int i;

    for (i = 0; i < ArrayCount(Text); i++)
        class'TeamBalanceMessage'.static.SetText(i, Text[i]);
    // -99 = not received yet (see defaultproperties)
    if (PublicFontSize > -99 && YouFontSize > -99)
        class'TeamBalanceMessage'.static.SetFontSizes(PublicFontSize, YouFontSize);
    if (PublicSeconds > -99 && YouSeconds > -99)
        class'TeamBalanceMessage'.static.SetLifetimes(PublicSeconds, YouSeconds);
}

simulated event PostNetReceive()
{
    Apply();
}

defaultproperties
{
    // Only values that differ from these defaults are sent, so the defaults
    // are values the server never uses: the real ones are always sent.
    PublicFontSize=-99
    YouFontSize=-99
    PublicSeconds=-99
    YouSeconds=-99

    bNetNotify=True
    bAlwaysRelevant=True
    RemoteRole=ROLE_SimulatedProxy
    NetUpdateFrequency=1.0
}
