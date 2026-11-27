# MutTeamBalance

A rating-based team balancer for **Unreal Tournament 2004 Capture the Flag**.
It keeps teams even by moving players between them using each player's skill
rating, and it tells everyone what it is doing.

It is a server-side mutator. Players download two small packages: one keeps
the mutator's chat lines on screen longer, the other shows the teams before
each match, during it on request and at its end, and the balancing notices.

**Version 1.3.2.** What changed in each version: [CHANGELOG.md](CHANGELOG.md).

- Balances by each player's rating from the
  [FlawsFightNight](https://github.com/Theinfection91/FlawsFightNight) (FFN)
  stats bot, OpenSkill Mu and Elo, or from any tool that writes the
  [ratings file](#ratings-file-format).
- Acts only when the stronger team's chance of winning is above 60%, and
  then aims for 55% (both are settings).
- Never kills anyone to switch them: a player switches when they die, or is
  taken out and respawns on the new team, with no suicide in the stats log.
- Before each match the countdown waits while everyone sees the teams;
  players can ask to switch with a right-click.
- During the match it evens out team sizes, swaps a player who joins when
  needed, checks the teams after a player leaves, refuses switches that make
  the teams unfair, and moves idle players to spectators.
- Mixes the teams between maps and spreads switches over players.
- Chat commands, country flags on the team display, and protection of
  registered players' names.

## Installing

| Package | What it is | Who needs it |
|---|---|---|
| `TeamBalance` | The mutator | The server only. Do **not** add it to `ServerPackages`. |
| `TeamBalanceMsg_V3` | Keeps the mutator's chat lines on screen longer | Players (downloaded; the mutator registers it itself) |
| `TeamBalanceTeams_V3` | The team display and the notices | Players (downloaded, while `TeamDisplaySeconds` is above 0) |

1. Copy `TeamBalance.u`, `TeamBalance.ucl`, `TeamBalanceMsg_V3.u` and
   `TeamBalanceTeams_V3.u` into the server's `System\` folder.
2. If the server uses a download redirect, upload
   `TeamBalanceMsg_V3.u.uz2` and `TeamBalanceTeams_V3.u.uz2` to it.
3. Add the mutator `TeamBalance.MutTeamBalance`, on the command line
   (`?Mutator=TeamBalance.MutTeamBalance`) or in WebAdmin, where it is
   listed as **Team Balance (Rating) v1.3.2**. With map voting, add it to
   the mutators of each game type that should use it.
4. Put `TeamBalanceRatings.ini` in `System\` (see [Ratings](#ratings)).
   Optional: `TeamBalanceGeo.ini` for the country flags, and
   `TeamBalanceNames.ini` for name protection.

No `UT2004.ini` changes are needed. Keep the game's own "players balance
teams" option on (`bPlayersBalanceTeams=True` under `[UnrealGame.TeamGame]`):
it stops players from joining the bigger team or switching straight back
after a move.

**Updating** keeps every setting: stop the server, copy the new files over
the old ones, upload any new `.uz2` files to the redirect, and start it
again. Only the packages players download get a new name when they change
(`_V4` ...), and the mutator registers those itself.

## Ratings

The [FlawsFightNight](https://github.com/Theinfection91/FlawsFightNight)
Discord bot reads the servers' OLStats logs and keeps an OpenSkill rating
(Mu, Sigma) and an Elo rating for every player. The mutator reads them from
`System\TeamBalanceRatings.ini` ([format](#ratings-file-format)). The stats
bot can write and upload that file itself; otherwise
[`Tools/GetPlayerRankings.ps1`](Tools/GetPlayerRankings.ps1) does it on the
bot's PC: every few minutes it builds the file from the bot's profiles
(every GUID of a member gets the member's numbers), checks it, and uploads
it to each game server by FTP when it has changed. Copy
[`GetPlayerRankings.config.example.psd1`](Tools/GetPlayerRankings.config.example.psd1)
to `GetPlayerRankings.config.psd1`, fill it in, and keep
[`TeamBalanceTools.ps1`](Tools/TeamBalanceTools.ps1) in the same folder.

**Live ratings** (optional). The game reads the ratings file only when the
server starts. To use new ratings without a restart, put a copy on a web
server and set `LiveRatingsURL` to its `http://` address (UT2004 can't use
`https://`): the mutator downloads it at each map start and uses it if it is
complete. Anyone with the address can read the file, so keep it private.

**Other game types.** Bombing Run and Team Arena Master can have their own
files, `TeamBalanceRatings_BR.ini` and `TeamBalanceRatings_TAM.ini`, used
once at least 20 of their players have more than a few games. Until then,
and in every other team game, the CTF ratings are used.

**Country flags** (optional). The server looks up each player's IP address
in `System\TeamBalanceGeo.ini`; the address is never sent anywhere.
[`Tools/UpdateGeoTable.ps1`](Tools/UpdateGeoTable.ps1) builds that file from
DB-IP's free monthly "IP to Country Lite" table and uploads it to the game
servers. The release zip has a copy.

## How balancing works

**Who counts.** Human players on a team; bots and spectators are ignored.
Nothing happens with fewer than `MinPlayersForBalance` players (3).

**Score.** `MuWeight` × Mu + `EloWeight` × Elo (default 0.70 × Mu + 0.077 ×
Elo). With the stats bot's Elo from FFN 0.2.18 on, Mu and Elo then count
about equally; with an older stats bot, set `EloWeight` to 0.10. Players not
rated yet score 10.5 (Mu 15, Elo 0).

**The gap.** With even team sizes, the difference between the teams' average
scores. With sizes one apart (5 v 4), the team totals are compared instead,
divided by the average team size, and the bigger team's total counts
`ExtraPlayerPoints` (16) more per extra player: the bigger team gets the
weaker players.

**Tolerance and target.** The balancer acts only when the gap is over the
tolerance, and then aims for the target. Both are win chances by default:
act when the stronger team's chance of winning is above 60%, aim for 55%.
The mutator turns them into score points from the spread of the ratings
(about 2.5 and 1.3); the server log's `gap limits:` line shows them.

**Before the match.** While the teams show (without the team display, 2
seconds before the start), anyone can be moved or swapped until the gap is
at or below the target. Nobody has spawned yet, so every switch is instant.
With `bMixTeams`, players are also swapped so that at most half of last
map's teammates play together again, within the target.

**During the match**, by default:

- team sizes 2 or more apart are evened out at once;
- a player who joins and pushes the gap over the tolerance is swapped with
  the player on the other team that leaves the smallest gap;
- after a player leaves (`LeaveWaitSeconds`, 30 s later, so they can
  reconnect), the teams are checked: one move or swap per player who left;
- a player's own switch that would make the teams unfair is refused;
- a player idle for `IdleSeconds` (60) is moved to spectators, after a
  private warning.

`bMidMatchBalance` adds balancing by skill during the match;
`bNoMidMatchChanges` turns off every team change once the match runs.
A flag carrier is never switched, a player at most once a map, and nobody
near the end of a match or close to a win.

**No one is killed by a switch.** A move (one player) happens at that
player's next death or at once (`MoveMode`); a swap (two players) when both
are dead, when either dies (the default) or at once (`SwapMode`). "At once"
takes the player out: their pawn is removed with no kill or suicide, and
they respawn at the new team's base.

## What players see

Notices show on screen with the mutator's logo, at the bottom (the default)
or at the top, or in chat only; each player can pick their own. The players
being switched see their own line ("You are now on Blue"); everyone else
sees "Sam moved to Blue", "Sam and Alex will swap teams" and so on, with the
details in chat:

```
[TB] Sam moved to Red
[TB] Red 31.3 (4) | Blue 37.1 (3) | Gap 1.9 | Tolerance 4.0
```

Before each match the countdown waits and everyone sees the teams, with
country flags, the gap and what happens during the match, until everyone
has clicked Ready or the time is up (`TeamDisplaySeconds`). A right-click
asks to switch teams. During the match `!teams` shows the teams with a
timeline of the match, and at the end the final teams can replace the
scoreboard.

## Name protection

With a names file, a player who uses a registered player's name with a CD
key (GUID) that isn't theirs is renamed to `Player` and their number, and
told privately why (`bNameProtection`). Names count as the same when their
letters and digits match, whatever the case, accents and other characters
(`Hawk»[X]`, `Hawk_[X]` and `HaWk(X)` are one name). A reserved name, such
as `Admin`, is one the file lists for no CD key. The names come from
`System\TeamBalanceNames.ini` and, with live ratings, from a download at
each map start (`LiveNamesURL`).

## Commands

Type them in chat, or as `mutate …` in the console. Only you see the command
you typed.

| Command | Who | What it does |
|---|---|---|
| `!balance` | Everyone | Check the teams now. During the match only admins, unless `bMidMatchBalance` is on or team sizes are 2 or more apart. An admin's always runs a check. |
| `!teams` | Everyone | The team line, and the team display for a few seconds. |
| `!teams pin` | Everyone | Keep the team display up while dead or spectating. |
| `!teams menu` | Everyone | The team display settings, such as where the notices show. |
| `!rank` | Everyone | Your rating and your place. |
| `!rankall` | Admins (everyone with `bRankAllForEveryone`) | Everyone on a team, best rating first. |
| `!voteoff` / `!voteon` | Players on a team | Vote balancing off for the rest of the map: off while more than half of **each** team has voted. |
| `!help` | Everyone | The commands. |
| `!balance status` | Admins | Version, settings and the ratings loaded. |
| `!balance off` / `!balance on` | Admins | Automatic balancing off or on (saved). |

## Settings

The settings are in WebAdmin, on two pages, **Team Balance (v1.3.2)** and
**Team Balance Messages**, or in `System\MutTeamBalance.ini` under
`[TeamBalance.MutTeamBalance]`. WebAdmin describes every setting; the ones
most often changed:

| Setting | Default | Meaning |
|---|---|---|
| `bEnabled` | True | Automatic balancing on. |
| `MinPlayersForBalance` | 3 | Fewest human players for balancing. |
| `ToleranceWinChance` | 60 | Act when the stronger team's chance of winning is above this (percent). |
| `TargetWinChance` | 55 | Then aim for this or less. |
| `MuWeight`, `EloWeight` | 0.70, 0.077 | The score's weights (`EloWeight` 0.10 with a stats bot older than FFN 0.2.18). |
| `bMidMatchBalance` | False | Balance by skill during the match. |
| `bNoMidMatchChanges` | False | No team changes at all once the match runs. |
| `bJoinSwaps`, `bLeaveRebalance` | True, True | The checks after a player joins or leaves. |
| `bRefuseUnfairSwitches` | True | Refuse a player's own switch that makes the teams unfair. |
| `IdleSeconds` | 60 | Move idle players to spectators after this long (0 = off). |
| `MoveMode`, `SwapMode` | 0, 1 | When a move or swap happens (see [How balancing works](#how-balancing-works)). |
| `bMixTeams` | True | Before the match, split up last map's teammates. |
| `TeamDisplaySeconds` | 180 | Show the teams before each match, at most this long (0 = off). |
| `bCountryFlags` | True | Country flags on the team display. |
| `LiveRatingsURL` | (empty) | `http://` address of the ratings file, downloaded at each map start. |
| `bNameProtection` | True | Rename players who use a registered player's name. |
| `bChatCommands`, `bAllowVoteOff` | True, True | The players' chat commands, and `!voteoff`. |
| `NoticePlace` | 1 | Notices at the top (0), at the bottom (1) or in chat only (2). |
| `bLogSightings` | True | Record each GUID's names and IP addresses. |

Changes in WebAdmin apply within about 2 seconds; edits to the ini file only
when the server starts.

## Files

All in the server's `System\` folder:

| File | Written by | Contents |
|---|---|---|
| `MutTeamBalance.ini` | WebAdmin, the mutator | Settings. |
| `TeamBalanceRatings.ini` (`_BR`, `_TAM`) | The stats bot or `GetPlayerRankings.ps1` | Player ratings. |
| `TeamBalanceNames.ini` | The stats bot | Registered players' names and CD keys. |
| `TeamBalanceGeo.ini` | `UpdateGeoTable.ps1` | The IP-to-country table (public data). |
| `TeamBalanceHistory.ini` | The mutator | Switches and teams of the last maps. |
| `TeamBalanceSightings.ini` | The mutator (`bLogSightings`) | Names and raw IP addresses seen for each GUID. Never trimmed. |

The ratings, names, history and sightings files hold player GUIDs, and the
sightings file IP addresses: keep them private.

## Ratings file format

```ini
[TeamBalance.TeamBalanceRatings]
FormatVersion=1
GeneratedAt=2026-10-21 10:49 UTC
ExpectedCount=321
PlayerRatings=(Guid="0123456789abcdef0123456789abcdef",Elo=7.96,Mu=25,Sigma=8.333,Rating=0)
```

- Plain ASCII, **no BOM**, Windows (CRLF) line endings: the game's ini
  reader silently skips anything else.
- One `PlayerRatings` line per GUID (32 lower-case hex characters); numbers
  with `.` as the decimal point; `Rating` = Mu − 3 × Sigma.
- `FormatVersion`, `GeneratedAt` and `ExpectedCount` are optional, but let
  the mutator notice a partly-read file.
- Bombing Run and TAM files start with `[TeamBalance.TeamBalanceRatings_BR]`
  and `[TeamBalance.TeamBalanceRatings_TAM]`.

## Names file format

```ini
[TeamBalance.TeamBalanceNames]
FormatVersion=1
GeneratedAt=2026-11-22 10:00 UTC
ExpectedCount=2
NameOwner=(PlayerName="Hawk%00bb[X]",Guid="0123456789abcdef0123456789abcdef")
NameOwner=(PlayerName="Admin",Guid="00000000000000000000000000000000")
```

- Plain ASCII, no BOM, CRLF, as the ratings file. One `NameOwner` line per
  name and CD key; a reserved name has the GUID of 32 zeros.
- `PlayerName` as the game shows it, spaces as `_`. Characters outside
  printable ASCII, and `"` `%` `,` `(` `)` `\`, are written as `%` and 4 hex
  digits of their UTF-16 code (`»` = `%00bb`).
- `ExpectedCount` = the number of `NameOwner` lines.

## Server log and stats log

Server log lines start with `[TeamBalance]`: the version and every setting
at each map start, the ratings loaded (or a checklist when none could be
read), every switch, refused switch, idle move, vote and rename, and a
`match summary:` line at the end of each match.

In the OLStats stats log, every switch is a `TeamChange` line (a swap
writes two), never a kill or suicide: stats tools should use each player's
latest `TeamChange`. A spectator who joins a team gets the `NameChange` and
`TeamChange` lines the game leaves out (`bLogSpectatorJoins`).

## Building and testing

1. Copy `TeamBalance\Classes\*.uc` to `UT2004\TeamBalance\Classes\`, and the
   same for `TeamBalanceMsg_V3` and `TeamBalanceTeams_V3` (with its
   `Textures`).
2. In `UT2004\System\UT2004.ini`, section `[Editor.EditorEngine]`, add after
   the existing `EditPackages` lines, in this order:
   ```ini
   EditPackages=TeamBalanceMsg_V3
   EditPackages=TeamBalanceTeams_V3
   EditPackages=TeamBalance
   ```
3. Delete the old `System\TeamBalance.u`, then run `ucc make` in `System\`.

**Never rebuild `TeamBalanceMsg_V3` or `TeamBalanceTeams_V3`.** Every build
gets a new package GUID, and players who downloaded the released build
couldn't join a server with another one. Changes to the client code ship
under a new name (`_V4`): copy the folder, update `MsgPackage` or
`TeamsPackage` and the `class'…'` references in `MutTeamBalance.uc`, and the
`EditPackages` line. `TeamBalance` itself can be rebuilt freely.

`TeamBalanceTest` is a test-only build of the mutator, in which bots are
balanced like players, with scores you choose; **never put it on a live
server.** Build it like `TeamBalance` (`EditPackages=TeamBalanceTest` after
`TeamBalance`) and run it on a local server with bots: the header of
`MutTeamBalanceTest.uc` lists its commands and the self-tests that run
without a human player.

## License

Copyright (C) 2026 Silly Hats Only (sho-gh). Licensed under the
[GNU General Public License](LICENSE), version 3 or (at your option) any
later version, with an additional permission to combine it with Unreal
Tournament 2004 (see [NOTICE](NOTICE)): use, change and share it freely;
a changed version you share comes with its source, under the same terms,
with these notices kept. Versions up to 1.1.1 were released into the
public domain (The Unlicense) and stay so.

Country flags: IP geolocation by DB-IP ([db-ip.com](https://db-ip.com),
CC BY 4.0); flags from [Flagpedia.net](https://flagpedia.net) (public
domain); a player with no known country gets the Unreal Tournament 2004
logo, (c) Epic Games. See [NOTICE](NOTICE).
