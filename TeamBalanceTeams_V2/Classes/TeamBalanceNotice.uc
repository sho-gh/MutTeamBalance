//=============================================================================
// TeamBalanceNotice  (package TeamBalanceTeams_V2)
// The notices at the top that TeamBalanceMsg_V3 has none for, and can't get
// (it is frozen): since 1.2.0, a player who left or joined when a check will
// act ("Sam left Red - Teams checked in 30s"). The server sends the text
// ready, colour codes included, through the player's link (NoticeText,
// Notices), and the view hands it to the HUD with this class: the same
// stack, place, size and time as V3's notices. Their size and time are read
// from V3 (the server's NoticeFontSize and NoticeSeconds reach it), loaded by
// name so that this package doesn't need V3; without it, the defaults below.
//=============================================================================
class TeamBalanceNotice extends LocalMessage;

var class<LocalMessage> V3Class;    // TeamBalanceMsg_V3.TeamBalanceMessage, if the game has it
var bool V3Looked;                  // ...looked for already

static function class<LocalMessage> V3()
{
    if (!default.V3Looked)
    {
        default.V3Looked = true;
        default.V3Class = class<LocalMessage>(DynamicLoadObject("TeamBalanceMsg_V3.TeamBalanceMessage", class'Class', true));
    }
    return default.V3Class;
}

static function float GetLifeTime(int Switch)
{
    if (V3() != None)
        return V3().static.GetLifeTime(0);    // its notices for everyone
    return default.Lifetime;
}

static function int GetFontSize(int Switch, PlayerReplicationInfo RelatedPRI1, PlayerReplicationInfo RelatedPRI2, PlayerReplicationInfo LocalPlayer)
{
    if (V3() != None)
        return V3().static.GetFontSize(0, RelatedPRI1, RelatedPRI2, LocalPlayer);
    return default.FontSize;
}

defaultproperties
{
    bIsSpecial=True
    bIsConsoleMessage=False
    bFadeMessage=True
    Lifetime=6
    DrawColor=(R=255,G=255,B=255,A=255)
    StackMode=SM_Down
    PosY=0.100000
    FontSize=0
}
