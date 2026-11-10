//=============================================================================
// TeamBalanceGeo
// The IP-to-country table for the country flags on the team display:
// System\TeamBalanceGeo.ini, built and uploaded by UpdateGeoTable.ps1 on the
// bot PC from DB-IP's "IP to Country Lite" (db-ip.com, CC BY 4.0). The engine
// reads the file at server start. Players' addresses are looked up here, on
// the game server; they are never sent anywhere.
//
// Format (see UpdateGeoTable.ps1): Codes = the two-letter codes (a range's
// country is an index into them, 1 = the first, 0 = none); Ranges = lines of
// ranges in address order, each line standing on its own (its first range
// counted from 0). Prepare reads only the first range of every line;
// CountryOf finds the line by binary search and decodes just that line
// (about 200 ranges), so neither needs the whole table in memory as numbers.
//
// Addresses are 32-bit unsigned; UnrealScript has only signed ints, so they
// are compared as keys with the top bit flipped (Key), which keeps the order.
//=============================================================================
class TeamBalanceGeo extends Object
    config(TeamBalanceGeo);

var config int           FormatVersion;
var config string        Month;         // DB-IP's month, e.g. 2026-11
var config string        Source;        // the credit line
var config int           RangeCount;
var config string        Codes;         // "ad,ae,af,..."
var config array<string> Ranges;

var array<string> CodeList;    // [0] = "" (no country), then Codes
var array<int>    LineStart;   // the first start of each Ranges line, as a key
var bool          bReady;
var string        Problem;     // why the table can't be used ("" = it can)

// Reads the codes and the first start of every line. False, with Problem,
// if the table is missing or can't be used.
function bool Prepare()
{
    local int i, Pos;
    local array<string> Parts;

    bReady = false;
    if (Ranges.Length == 0 || Codes == "")
    {
        Problem = "no TeamBalanceGeo.ini in System (UpdateGeoTable.ps1 uploads it)";
        return false;
    }
    if (FormatVersion != 1)
    {
        Problem = "TeamBalanceGeo.ini has format version " $ FormatVersion $ ", this build reads 1";
        return false;
    }
    Split(Codes, ",", Parts);
    CodeList.Length = 0;
    CodeList[0] = "";
    for (i = 0; i < Parts.Length; i++)
        CodeList[i + 1] = Parts[i];
    LineStart.Length = Ranges.Length;
    for (i = 0; i < Ranges.Length; i++)
    {
        Pos = 0;
        LineStart[i] = Key(ReadNumber(Ranges[i], Pos));
        if (i > 0 && LineStart[i] <= LineStart[i - 1])
        {
            Problem = "TeamBalanceGeo.ini is damaged (line " $ (i + 1) $ " out of order)";
            return false;
        }
    }
    if (LineStart[0] != Key(0))
    {
        Problem = "TeamBalanceGeo.ini is damaged (it doesn't start at 0.0.0.0)";
        return false;
    }
    Problem = "";
    bReady = true;
    return true;
}

// The two-letter code for "a.b.c.d" (a port after ":" is ignored), or ""
// for no country, a local or IPv6 address, or no table.
function string CountryOf(string Addr)
{
    local int Ip, K, Lo, Hi, Middle, Pos, Start, Found, C;
    local string L;

    if (!bReady || !ParseIp(Addr, Ip))
        return "";
    K = Key(Ip);
    // the last line whose first range starts at or before the address
    Lo = 0;
    Hi = LineStart.Length - 1;
    while (Lo < Hi)
    {
        Middle = (Lo + Hi + 1) / 2;
        if (LineStart[Middle] <= K)
            Lo = Middle;
        else
            Hi = Middle - 1;
    }
    // ...and in it, the last range that starts at or before it
    L = Ranges[Lo];
    Pos = 0;
    Start = 0;
    while (Pos < Len(L))
    {
        Start += ReadNumber(L, Pos);    // wraps like the unsigned sum
        C = DigitValue(Mid(L, Pos, 1)) * 64 + DigitValue(Mid(L, Pos + 1, 1));
        Pos += 2;
        if (Key(Start) > K)
            break;
        Found = C;
    }
    if (Found <= 0 || Found >= CodeList.Length)
        return "";
    return CodeList[Found];
}

// "a.b.c.d[:port]" -> the address as 32 bits in an int.
static function bool ParseIp(string Addr, out int Ip)
{
    local array<string> Parts;
    local int i, V;

    i = InStr(Addr, ":");
    if (i >= 0)
        Addr = Left(Addr, i);
    Split(Addr, ".", Parts);
    if (Parts.Length != 4)
        return false;
    Ip = 0;
    for (i = 0; i < 4; i++)
    {
        V = int(Parts[i]);
        if (Parts[i] == "" || V < 0 || V > 255 || string(V) != Parts[i])
            return false;
        Ip = (Ip << 8) | V;
    }
    return true;
}

// One number: a digit count, then that many base-64 digits. Pos moves on.
static function int ReadNumber(string L, out int Pos)
{
    local int n, k, V;

    n = DigitValue(Mid(L, Pos, 1));
    Pos++;
    for (k = 0; k < n; k++)
    {
        V = V * 64 + DigitValue(Mid(L, Pos, 1));    // wraps to the low 32 bits
        Pos++;
    }
    return V;
}

// A-Z a-z 0-9 - _ -> 0..63
static function int DigitValue(string C)
{
    local int A;

    A = Asc(C);
    if (A >= 65 && A <= 90)
        return A - 65;
    if (A >= 97 && A <= 122)
        return A - 71;
    if (A >= 48 && A <= 57)
        return A + 4;
    if (A == 45)
        return 62;
    return 63;
}

// An unsigned address as a signed int that sorts the same way.
static function int Key(int V)
{
    return V ^ (1 << 31);
}

defaultproperties
{
}
