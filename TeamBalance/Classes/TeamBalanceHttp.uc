//=============================================================================
// TeamBalanceHttp
// Downloads the ratings file over plain HTTP for MutTeamBalance's live
// ratings (LiveRatingsURL), or the names file for name protection
// (StartNames). UT2004 cannot do https. One instance per download: resolve
// the host, send a GET, collect the answer, split it into lines, parse the
// ratings or names, hand them to the mutator, then destroy itself. The
// mutator decides whether to use them; nothing here changes the ratings.
//=============================================================================
class TeamBalanceHttp extends TcpLink;

const TimeoutSeconds = 15.0;

var MutTeamBalance Mut;
var string Host, Path;
var int    HostPort;
var string Pending;          // received text not yet split into lines
var string StatusLine;       // first line of the answer ("HTTP/1.1 200 OK")
var bool   bStatusOk, bInBody, bChunked, bDone;
var int    ContentLength;    // from the answer's header, -1 if not given
var int    BodyBytes;        // body bytes split into lines so far

// Parsed body: the same lines as TeamBalanceRatings.ini, or as
// TeamBalanceNames.ini (bNames: names still escaped)
var bool          bNames;
var int           FormatVersion, ExpectedCount, BadLines;
var string        GeneratedAt;
var array<string> Guids;
var array<float>  Elos, Mus, Sigmas, Ratings;
var array<string> OwnerNames, OwnerGuids;

// The names file instead of a ratings file (Mut.LiveNamesDone when done).
function bool StartNames(MutTeamBalance M, string URL)
{
    bNames = true;
    return Start(M, URL);
}

// Entries parsed so far (ratings or names).
function int Entries()
{
    return Guids.Length + OwnerGuids.Length;
}

// URL must be http://host[:port]/path. False if it isn't.
function bool Start(MutTeamBalance M, string URL)
{
    Mut = M;
    ContentLength = -1;
    if (!SplitURL(URL))
        return false;
    LinkMode    = MODE_Text;
    ReceiveMode = RMODE_Event;
    SetTimer(TimeoutSeconds, false);
    Resolve(Host);
    return true;
}

function bool SplitURL(string URL)
{
    local int i;

    if (!(Left(URL, 7) ~= "http://"))
        return false;
    URL = Mid(URL, 7);
    i = InStr(URL, "/");
    if (i < 0)
    {
        Host = URL;
        Path = "/";
    }
    else
    {
        Host = Left(URL, i);
        Path = Mid(URL, i);
    }
    HostPort = 80;
    i = InStr(Host, ":");
    if (i >= 0)
    {
        HostPort = int(Mid(Host, i + 1));
        Host = Left(Host, i);
    }
    return Host != "" && HostPort > 0;
}

event Resolved(IpAddr Addr)
{
    if (bDone)
        return;
    Addr.Port = HostPort;
    if (BindPort() == 0)
        Finish("could not open a local port");
    else if (!Open(Addr))
        Finish("could not connect to " $ Host);
}

event ResolveFailed()
{
    Finish("could not find the host " $ Host);
}

event Opened()
{
    local string CRLF, HostHeader;

    CRLF = Chr(13) $ Chr(10);
    HostHeader = Host;
    if (HostPort != 80)
        HostHeader = Host $ ":" $ HostPort;
    // HTTP/1.0 so the server sends the file as-is (no chunked encoding)
    SendText("GET " $ Path $ " HTTP/1.0" $ CRLF
        $ "Host: " $ HostHeader $ CRLF
        $ "User-Agent: MutTeamBalance" $ CRLF
        $ "Connection: close" $ CRLF $ CRLF);
}

event ReceivedText(string Text)
{
    local int i;

    if (bDone)
        return;
    Pending = Pending $ Text;
    i = InStr(Pending, Chr(10));
    while (i >= 0)
    {
        HandleLine(Left(Pending, i));
        Pending = Mid(Pending, i + 1);
        i = InStr(Pending, Chr(10));
    }
    // UT2004 does not reliably report the server closing the connection
    // (Closed), so finish as soon as the file is complete: all bytes the
    // server announced, or all entries the file itself announced.
    if (bInBody && ContentLength >= 0 && BodyBytes + Len(Pending) >= ContentLength)
        Done();
    else if (bInBody && ExpectedCount > 0 && Entries() >= ExpectedCount)
        Done();
}

event Closed()
{
    Done();
}

// The answer is complete (or the connection ended): check it and finish.
function Done()
{
    if (bDone)
        return;
    if (Pending != "")
    {
        HandleLine(Pending);
        Pending = "";
    }
    if (StatusLine == "")
        Finish("no answer from " $ Host);
    else if (!bStatusOk)
        Finish("the web server answered '" $ StatusLine $ "'");
    else if (!bInBody)
        Finish("incomplete answer");
    else if (bChunked)
        Finish("the web server sent a chunked answer, which is not supported");
    else
        Finish("");
}

// Time is up. If the file arrived, let the mutator judge it (it rejects one
// with fewer entries than its ExpectedCount); otherwise give up.
event Timer()
{
    if (bStatusOk && bInBody && Entries() > 0)
        Done();
    else
        Finish("no complete answer within " $ int(TimeoutSeconds) $ " seconds");
}

function HandleLine(string L)
{
    if (bInBody)
        BodyBytes += Len(L) + 1;    // + the line feed
    if (Right(L, 1) == Chr(13))
        L = Left(L, Len(L) - 1);
    if (StatusLine == "")
    {
        StatusLine = L;
        bStatusOk = (Left(L, 5) ~= "HTTP/") && InStr(L, " 200") > 0;
        return;
    }
    if (!bInBody)
    {
        if (L == "")
            bInBody = true;
        else if (InStr(Caps(L), "TRANSFER-ENCODING:") == 0 && InStr(Caps(L), "CHUNKED") >= 0)
            bChunked = true;
        else if (InStr(Caps(L), "CONTENT-LENGTH:") == 0)
            ContentLength = int(Mid(L, 15));
        return;
    }
    ParseBodyLine(L);
}

function ParseBodyLine(string L)
{
    local int n;

    if (L == "" || Left(L, 1) == "[" || Left(L, 1) == ";")
        return;
    if (Left(L, 14) ~= "FormatVersion=")
        FormatVersion = int(Mid(L, 14));
    else if (Left(L, 12) ~= "GeneratedAt=")
        GeneratedAt = Mid(L, 12);
    else if (Left(L, 14) ~= "ExpectedCount=")
        ExpectedCount = int(Mid(L, 14));
    else if (Left(L, 14) ~= "PlayerRatings=")
    {
        n = Guids.Length;
        Guids[n]   = Field(L, "(Guid=");
        Elos[n]    = float(Field(L, ",Elo="));
        Mus[n]     = float(Field(L, ",Mu="));
        Sigmas[n]  = float(Field(L, ",Sigma="));
        Ratings[n] = float(Field(L, ",Rating="));
    }
    else if (Left(L, 10) ~= "NameOwner=")
    {
        n = OwnerGuids.Length;
        OwnerNames[n] = Field(L, "(PlayerName=");
        OwnerGuids[n] = Field(L, ",Guid=");
    }
    else
        BadLines++;
}

// The value after Key in PlayerRatings=(Guid="...",Elo=...,...), quotes removed.
// (A name in the names file has its commas and brackets escaped.)
static function string Field(string L, string Key)
{
    local int i, j;

    i = InStr(L, Key);
    if (i < 0)
        return "";
    L = Mid(L, i + Len(Key));
    j = InStr(L, ",");
    i = InStr(L, ")");
    if (j < 0 || (i >= 0 && i < j))
        j = i;
    if (j >= 0)
        L = Left(L, j);
    if (Left(L, 1) == "\"" && Right(L, 1) == "\"")
        L = Mid(L, 1, Len(L) - 2);
    return L;
}

function Finish(string Reason)
{
    if (bDone)
        return;
    bDone = true;
    SetTimer(0, false);
    if (IsConnected())
        Close();
    if (Mut != None && bNames)
        Mut.LiveNamesDone(Self, Reason);
    else if (Mut != None)
        Mut.LiveRatingsDone(Self, Reason);
    Destroy();
}

defaultproperties
{
}
