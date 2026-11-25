//=============================================================================
// TeamBalanceNames
// The registered players' names and each one's GUIDs, for name protection
// (MutTeamBalance, bNameProtection): a player who uses one of these names
// with a GUID that isn't listed for it is renamed. Read from
// System\TeamBalanceNames.ini at server start; the stats bot uploads the same
// file next to the ratings file, and with live ratings it is downloaded at
// each map start (LiveNamesURL).
//
//   [TeamBalance.TeamBalanceNames]
//   FormatVersion=1
//   GeneratedAt=2026-11-22 10:00 UTC
//   ExpectedCount=3                      (the number of NameOwner lines)
//   NameOwner=(PlayerName="Hawk%00bb[X]",Guid="0123...")
//
// One line per name and GUID: every name of a player with every GUID of
// theirs. In PlayerName, anything outside printable ASCII and the characters
// " % , ( ) \ are written as % and 4 hex digits (the UTF-16 code unit), so
// the file stays plain ASCII (the engine's ini reader can take a backslash in
// quotes as an escape, hence %). Names are compared by their letters and
// digits only (NameKey), so "Hawk_[X]" and "HaWk(X)" are the same name.
//
// A reserved name, one nobody may use, is a line with the GUID no CD key has
// (32 zeros, MutTeamBalance.NoOwnerGuid):
//   NameOwner=(PlayerName="Admin",Guid="00000000000000000000000000000000")
// GUIDs listed for the same name keep it, as for any other name.
//=============================================================================
class TeamBalanceNames extends Object
    config(TeamBalanceNames);

struct NameOwnerEntry
{
    var string PlayerName;
    var string Guid;
};

var config int    FormatVersion;
var config string GeneratedAt;
var config int    ExpectedCount;
var config array<NameOwnerEntry> NameOwner;
var string LoadedFrom;    // "" = the ini file; after a download, which (kept until the server stops)

defaultproperties
{
}
