//=============================================================================
// TeamBalanceMenu  (package TeamBalanceTeams_V2)
// The player's team display settings, in a small window over the game (the
// game's own window style): "TeamsDisplay menu" (TeamBalanceTeamsView), or
// !teams menu / "mutate tbmenu" (the server opens it, MutTeamBalance).
//
// Each change is saved at once in the player's User.ini
// (TeamBalanceDisplaySettings) and taken over by the display
// (TeamBalanceTeamsView.SettingsChanged); a pin change is reported to the
// server, which says it in chat as for !teams pin. The two keys are bound as
// the game's own key windows do it (VoiceChatKeyBindPage): click, then press
// the key. One key each: a new key replaces the old; Backspace or Delete
// leaves none, Esc (or a mouse button) keeps it. Under the boxes, a sample
// screenshot file name (this map, now). Bottom left, the logo (no version
// line: the user had it removed).
//=============================================================================
class TeamBalanceMenu extends FloatingWindow;

var automated GUISectionBackground sb_Display, sb_Keys;
var automated moCheckBox ch_Pin, ch_SpecView, ch_Reminders, ch_Legend, ch_Shadows, ch_EndTeams, ch_EndShot;
var automated moButton   b_ToggleKey, b_PinKey;
var automated GUILabel   l_ShotFile, l_KeyHint;
var automated GUIImage   i_Logo;
var automated GUIButton  b_Close;

var TeamBalanceTeams Link;                  // this player's link, if there is one (its view takes the changes)
var TeamBalanceDisplaySettings Settings;    // the view's, or (no view) read here
var moButton WaitingKey;                    // the key button waiting for its new key (None: none)
var localized string NoKeyText, PressKeyText, ShotFileText;

function InitComponent(GUIController MyController, GUIComponent MyOwner)
{
    local TeamBalanceTeams L;

    Super.InitComponent(MyController, MyOwner);
    sb_Display.ManageComponent(ch_Pin);
    sb_Display.ManageComponent(ch_SpecView);
    sb_Display.ManageComponent(ch_Reminders);
    sb_Display.ManageComponent(ch_Legend);
    sb_Display.ManageComponent(ch_Shadows);
    sb_Display.ManageComponent(ch_EndTeams);
    sb_Display.ManageComponent(ch_EndShot);
    sb_Keys.ManageComponent(b_ToggleKey);
    sb_Keys.ManageComponent(b_PinKey);

    foreach PlayerOwner().DynamicActors(class'TeamBalanceTeams', L)
        if (L.View != None)
            Link = L;
    if (Link != None && Link.View.Settings != None)
        Settings = Link.View.Settings;
    else
        Settings = class'TeamBalanceDisplaySettings'.static.Load();

    ch_Pin.SetComponentValue(Settings.bPinned, true);
    ch_SpecView.SetComponentValue(!Settings.bSpecHidden, true);
    ch_Reminders.SetComponentValue(Settings.bNoReminders, true);
    ch_Legend.SetComponentValue(Settings.bNoLegend, true);
    ch_Shadows.SetComponentValue(!Settings.bNoShadows, true);
    ch_EndTeams.SetComponentValue(Settings.bEndTeams, true);
    ch_EndShot.SetComponentValue(Settings.bEndShot, true);
    ShowKeys();
    l_ShotFile.Caption = ShotFileText @ "ScreenShots\\" $ class'TeamBalanceTeamsView'.static.ShotFileName(PlayerOwner()) $ ".png";
}

// The logo square: as wide as it is tall, on any screen shape.
function bool LogoPreDraw(Canvas C)
{
    i_Logo.WinWidth = i_Logo.RelativeWidth(i_Logo.ActualHeight());
    return false;
}

function InternalOnChange(GUIComponent Sender)
{
    switch (Sender)
    {
    case ch_Pin:      Settings.bPinned = ch_Pin.IsChecked(); break;
    case ch_SpecView: Settings.bSpecHidden = !ch_SpecView.IsChecked(); break;
    case ch_Reminders: Settings.bNoReminders = ch_Reminders.IsChecked(); break;
    case ch_Legend:   Settings.bNoLegend = ch_Legend.IsChecked(); break;
    case ch_Shadows:  Settings.bNoShadows = !ch_Shadows.IsChecked(); break;
    case ch_EndTeams: Settings.bEndTeams = ch_EndTeams.IsChecked(); break;
    case ch_EndShot:  Settings.bEndShot = ch_EndShot.IsChecked(); break;
    default:          return;
    }
    Settings.SaveConfig();
    Changed();
}

// The display takes the saved settings over (and looks its keys up again).
function Changed()
{
    if (Link != None && Link.View != None)
        Link.View.SettingsChanged();
}

// Each key button shows the keys bound to its command ("TeamsDisplay", or
// "mutate teamsdisplay" from older binds), or "None".
function ShowKeys()
{
    b_ToggleKey.MyButton.Caption = KeysText("TeamsDisplay");
    b_PinKey.MyButton.Caption = KeysText("TeamsDisplay pin");
}

function string KeysText(string Cmd)
{
    local array<string> Keys, Names;
    local string S;
    local int i, Form;

    for (Form = 0; Form < 2; Form++)
    {
        if (Form == 0)
            Controller.GetAssignedKeys(Cmd, Keys, Names);
        else
            Controller.GetAssignedKeys("mutate" @ Cmd, Keys, Names);
        for (i = 0; i < Names.Length; i++)
        {
            if (S != "")
                S = S $ ", ";
            S = S $ Names[i];
        }
    }
    if (S == "")
        return NoKeyText;
    return S;
}

function string KeyCommand(moButton B)
{
    if (B == b_PinKey)
        return "TeamsDisplay pin";
    return "TeamsDisplay";
}

// A key button was clicked (moButton without MenuClass: OnChange): its next
// key press is the new key (RawKeyPress).
function KeyClick(GUIComponent Sender)
{
    if (moButton(Sender) == None)
        return;
    if (WaitingKey != None)
        ShowKeys();    // another one was waiting: only this one now
    WaitingKey = moButton(Sender);
    WaitingKey.MyButton.Caption = PressKeyText;
    Controller.OnNeedRawKeyPress = RawKeyPress;
    Controller.Master.bRequireRawJoystick = true;
    PlayerOwner().ConsoleCommand("toggleime 0");
    PlayerOwner().ClientPlaySound(Controller.EditSound);
}

function bool RawKeyPress(byte NewKey)
{
    local string Cmd, KeyName, LocalName;

    Controller.OnNeedRawKeyPress = None;
    Controller.Master.bRequireRawJoystick = false;
    PlayerOwner().ConsoleCommand("toggleime 1");
    if (WaitingKey == None)
        return true;
    Cmd = KeyCommand(WaitingKey);
    WaitingKey = None;
    if (NewKey == 0x08 || NewKey == 0x2E)    // Backspace, Delete: no key
        ClearKeys(Cmd);
    else if (NewKey != 0x1B && NewKey != 0x01 && NewKey != 0x02    // Esc, the left and right mouse buttons (Fire, AltFire): no change
        && Controller.KeyNameFromIndex(NewKey, KeyName, LocalName))
    {
        ClearKeys(Cmd);
        Controller.SetKeyBind(KeyName, Cmd);
    }
    PlayerOwner().ClientPlaySound(Controller.ClickSound);
    ShowKeys();
    Changed();
    return true;
}

// No key for Cmd any more (its "mutate" form too).
function ClearKeys(string Cmd)
{
    local array<string> Keys, Names;
    local int i;

    Controller.GetAssignedKeys(Cmd, Keys, Names);
    for (i = 0; i < Keys.Length; i++)
        Controller.SetKeyBind(Keys[i], "");
    Controller.GetAssignedKeys("mutate" @ Cmd, Keys, Names);
    for (i = 0; i < Keys.Length; i++)
        Controller.SetKeyBind(Keys[i], "");
}

function bool CloseClick(GUIComponent Sender)
{
    Controller.CloseMenu(false);
    return true;
}

// Closed while a key button waited: the game gets its keys back.
event Closed(GUIComponent Sender, bool bCancelled)
{
    if (WaitingKey != None)
    {
        Controller.OnNeedRawKeyPress = None;
        Controller.Master.bRequireRawJoystick = false;
        PlayerOwner().ConsoleCommand("toggleime 1");
        WaitingKey = None;
    }
    Super.Closed(Sender, bCancelled);
}

defaultproperties
{
    Begin Object Class=GUISectionBackground Name=DisplaySection
        Caption="Team display"
        WinTop=0.064
        WinLeft=0.03
        WinWidth=0.94
        WinHeight=0.518
        RenderWeight=0.001
        OnPreDraw=DisplaySection.InternalPreDraw
    End Object
    sb_Display=GUISectionBackground'DisplaySection'

    Begin Object Class=moCheckBox Name=PinCheck
        ComponentJustification=TXTA_Left
        CaptionWidth=0.9
        Caption="Pin the teams display window - Shown only while dead"
        Hint="The same as !teams pin. It holds on the next maps and other servers."
        OnCreateComponent=PinCheck.InternalOnCreateComponent
        TabOrder=0
        OnChange=TeamBalanceMenu.InternalOnChange
    End Object
    ch_Pin=moCheckBox'PinCheck'

    Begin Object Class=moCheckBox Name=SpecViewCheck
        ComponentJustification=TXTA_Left
        CaptionWidth=0.9
        Caption="Use enhanced spectator view"
        Hint="Spectating: the teams in the top corners and the timeline along the bottom (off: the game's own view). !teams also shows or hides it."
        OnCreateComponent=SpecViewCheck.InternalOnCreateComponent
        TabOrder=1
        OnChange=TeamBalanceMenu.InternalOnChange
    End Object
    ch_SpecView=moCheckBox'SpecViewCheck'

    Begin Object Class=moCheckBox Name=RemindersCheck
        ComponentJustification=TXTA_Left
        CaptionWidth=0.9
        Caption="Turn off Teams Display reminders"
        Hint="No chat hint on how to show or hide the spectator view, and no line '!teams displays this window during the match.' before the match."
        OnCreateComponent=RemindersCheck.InternalOnCreateComponent
        TabOrder=2
        OnChange=TeamBalanceMenu.InternalOnChange
    End Object
    ch_Reminders=moCheckBox'RemindersCheck'

    Begin Object Class=moCheckBox Name=LegendCheck
        ComponentJustification=TXTA_Left
        CaptionWidth=0.9
        Caption="Hide icon legend at match start"
        Hint="Before the match, the team window leaves out its Match Timeline Section (the icon legend), so it is shorter."
        OnCreateComponent=LegendCheck.InternalOnCreateComponent
        TabOrder=3
        OnChange=TeamBalanceMenu.InternalOnChange
    End Object
    ch_Legend=moCheckBox'LegendCheck'

    Begin Object Class=moCheckBox Name=ShadowsCheck
        ComponentJustification=TXTA_Left
        CaptionWidth=0.9
        Caption="Text Shadows - Turn off to reduce rendering load"
        Hint="A dark shadow under the display's text. Turn it off only on a low-performance PC: the display then draws a little faster."
        OnCreateComponent=ShadowsCheck.InternalOnCreateComponent
        TabOrder=4
        OnChange=TeamBalanceMenu.InternalOnChange
    End Object
    ch_Shadows=moCheckBox'ShadowsCheck'

    Begin Object Class=moCheckBox Name=EndTeamsCheck
        ComponentJustification=TXTA_Left
        CaptionWidth=0.9
        Caption="At Match End: Show teams detail instead of standard scoreboard"
        Hint="When the match ends, the final teams and the timeline show, not the scoreboard. Your scoreboard key (F1) still shows it."
        OnCreateComponent=EndTeamsCheck.InternalOnCreateComponent
        TabOrder=5
        OnChange=TeamBalanceMenu.InternalOnChange
    End Object
    ch_EndTeams=moCheckBox'EndTeamsCheck'

    Begin Object Class=moCheckBox Name=EndShotCheck
        ComponentJustification=TXTA_Left
        CaptionWidth=0.9
        Caption="At Match End: Save a screenshot of the final teams"
        Hint="Saved in your UT2004 ScreenShots folder as TB-map-date-time.png."
        OnCreateComponent=EndShotCheck.InternalOnCreateComponent
        TabOrder=6
        OnChange=TeamBalanceMenu.InternalOnChange
    End Object
    ch_EndShot=moCheckBox'EndShotCheck'

    Begin Object Class=GUILabel Name=ShotFileLabel
        StyleName="TextLabel"
        FontScale=FNS_Small
        TextAlign=TXTA_Center
        WinTop=0.581
        WinLeft=0.03
        WinWidth=0.94
        WinHeight=0.038
    End Object
    l_ShotFile=GUILabel'ShotFileLabel'

    Begin Object Class=GUISectionBackground Name=KeysSection
        Caption="Keys"
        WinTop=0.628
        WinLeft=0.03
        WinWidth=0.94
        WinHeight=0.186
        RenderWeight=0.001
        OnPreDraw=KeysSection.InternalPreDraw
    End Object
    sb_Keys=GUISectionBackground'KeysSection'

    Begin Object Class=moButton Name=ToggleKeyButton
        CaptionWidth=0.6
        Caption="Show or hide the teams"
        ButtonCaption="None"
        Hint="During the match: the teams for a few seconds, like !teams."
        OnCreateComponent=ToggleKeyButton.InternalOnCreateComponent
        TabOrder=7
        OnChange=TeamBalanceMenu.KeyClick
    End Object
    b_ToggleKey=moButton'ToggleKeyButton'

    Begin Object Class=moButton Name=PinKeyButton
        CaptionWidth=0.6
        Caption="Pin or unpin the teams"
        ButtonCaption="None"
        Hint="The same as !teams pin."
        OnCreateComponent=PinKeyButton.InternalOnCreateComponent
        TabOrder=8
        OnChange=TeamBalanceMenu.KeyClick
    End Object
    b_PinKey=moButton'PinKeyButton'

    Begin Object Class=GUILabel Name=KeyHintLabel
        Caption="Click a key's button, then press the new key. Esc keeps it, Backspace leaves none."
        StyleName="TextLabel"
        FontScale=FNS_Small
        TextAlign=TXTA_Center
        WinTop=0.818
        WinLeft=0.03
        WinWidth=0.94
        WinHeight=0.042
    End Object
    l_KeyHint=GUILabel'KeyHintLabel'

    // the logo: the texture's left half (the right half is the "no" sign)
    Begin Object Class=GUIImage Name=LogoImage
        Image=Texture'TeamBalanceTeams_V2.Logo'
        ImageStyle=ISTY_Scaled
        X1=0
        Y1=0
        X2=127
        Y2=127
        WinTop=0.873
        WinLeft=0.03
        WinWidth=0.08
        WinHeight=0.093
        OnPreDraw=TeamBalanceMenu.LogoPreDraw
    End Object
    i_Logo=GUIImage'LogoImage'

    Begin Object Class=GUIButton Name=CloseButton
        Caption="Close"
        WinTop=0.890
        WinLeft=0.74
        WinWidth=0.22
        WinHeight=0.059
        TabOrder=9
        OnClick=TeamBalanceMenu.CloseClick
        OnKeyEvent=CloseButton.InternalOnKeyEvent
    End Object
    b_Close=GUIButton'CloseButton'

    NoKeyText="None"
    PressKeyText="Press a key"
    ShotFileText="Screenshot file:"
    WindowName="Team Display Settings"
    bResizeWidthAllowed=False
    bResizeHeightAllowed=False
    bAllowedAsLast=True
    DefaultLeft=0.24
    DefaultTop=0.11
    DefaultWidth=0.52
    DefaultHeight=0.78
    WinLeft=0.24
    WinTop=0.11
    WinWidth=0.52
    WinHeight=0.78
}
