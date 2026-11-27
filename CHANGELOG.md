# Changelog

From 1.1.2 on, MutTeamBalance is licensed under the GNU General Public
License, version 3 or later, with an additional permission for combining it
with Unreal Tournament 2004 (see NOTICE). Versions up to 1.1.1 were released
into the public domain (The Unlicense) and stay so.

## 1.3.2 (not released yet)

- `ExtraPlayerPoints` (16): with team sizes one apart, the bigger team's
  total counts 16 points more per extra player, so uneven teams the
  balancer calls even are even. 0 = as before.
- A kicked or banned player leaves the balancer at once, not when their
  connection closes; a switch waiting for them is cancelled.
- When a player who joined leaves again within `JoinGraceSeconds` of their
  join swap, the player swapped for them may be sent back.
- After an idle move, the leave check waits `LeaveWaitSeconds`, as after
  any leave.
- With a gap over the escalation gap (`EscalationFactor`), the check after a
  join may move or swap anyone, once per player who joined.
- A player who joins as the match starts is left to the match-start check.
- Ratings entries with odd numbers are named in the log (the first 5).
- With an empty team, team lines say `Gap n/a`.

## 1.3.1 (2026-11-24)

- `EloWeight` 0.077 by default (was 0.10), for the stats bot's Elo from
  FFN 0.2.18 on, which is 1.30 times larger: Mu and Elo still count equally.
  Use 0.10 with an older stats bot.
- Reserved names: the names file can list a name for no CD key (such as
  `Admin`), and a player who takes it is renamed.

## 1.3.0 (2026-11-22)

- Ratings per game type: Bombing Run and Team Arena Master can have their
  own ratings files and live addresses (`TeamBalanceRatings_BR.ini`,
  `_TAM.ini`, `LiveRatingsURL_BR`, `LiveRatingsURL_TAM`), used once a game
  type has 20 players with more than a few games.
- Name protection (`bNameProtection`, `LiveNamesURL`): a player who uses a
  registered player's name with another CD key is renamed and told why.
- A player's own switch that makes the teams unfair is refused
  (`bRefuseUnfairSwitches`).
- Idle players go to spectators (`IdleSeconds`, 60).
- `bNoMidMatchChanges`: no team changes at all once the match runs.
- An admin's `!balance` always runs a check, whatever the settings.
- Mu and Elo count equally: `EloWeight` 0.10 by default (was 0.21). Players
  not rated yet score Mu 15 (`DefaultUnknownRating`, was 25). `Tolerance`
  2.5 and `TargetGap` 1.25 (were 4.0 and 2.0).
- Mixing teams works with few players; a player who arrives before the
  match is balanced in more closely; the teams shown before the match are
  the teams that play.
- A player back from spectating counts as a joiner. The join and leave
  notices show only when a switch will follow.
- New client package `TeamBalanceTeams_V3`: the notices at the top or the
  bottom of the screen (`NoticePlace`, `BottomNoticeY`), as each player
  picks; it keeps the display settings players saved with V1 and V2.

## 1.2.0 (2026-11-12)

- Uneven team sizes count the extra player (`bUnevenTotals`): with sizes one
  apart, the gap compares team totals, so the bigger team gets the weaker
  players.
- A player who joins during the match is swapped with one on the other team
  if needed (`bJoinSwaps`).
- The teams are checked after a player leaves (`bLeaveRebalance`,
  `LeaveWaitSeconds`).
- A notice when a player joins or leaves and the teams will be checked.
- Swaps say which team they boost.
- The hint for spectators once a map.
- New client package `TeamBalanceTeams_V2`.

## 1.1.2 (2026-11-10)

- Player score `MuWeight` × Mu + `EloWeight` × Elo (default 0.70 × Mu +
  0.21 × Elo), replacing `BalanceMetric`, `RatingWeight` and
  `DefaultUnknownSigma`.
- The tolerance and target are set as win chances by default
  (`ToleranceMode`, `ToleranceWinChance`, `TargetWinChance`).
- Live ratings (`LiveRatingsURL`): the ratings file is downloaded at each
  map start.
- Nobody is killed by a switch: `MoveMode` and `SwapMode` set when a move or
  swap happens; "at once" takes the player out and respawns them.
- The teams show before each match while the countdown waits
  (`TeamDisplaySeconds`), with Ready, requests to switch
  (`bSwitchRequests`) and country flags (`bCountryFlags`,
  `TeamBalanceGeo.ini`).
- The teams during the match: `!teams`, a key, `!teams pin`, a timeline of
  the match, a spectator view, the final teams at the end, and a settings
  window (`!teams menu`). New client package `TeamBalanceTeams_V1`.
- A pass 2 seconds before the match starts; teams mixed between maps
  (`bMixTeams`); switches spread over players (`HistoryMaps`,
  `SpreadMargin`).
- `bMidMatchBalance` (off): during the match, balancing by skill only when
  on. Team sizes 2 or more apart are always evened out at once.
- A player who switches teams fairly keeps their choice: others are moved
  first.
- Chat commands `!teams`, `!rank`, `!rankall`, `!help`, `!voteoff` and
  `!voteon`; only `!balance` has a cooldown; a command is shown only to who
  typed it. `bShowRankOnJoin`.
- New client package `TeamBalanceMsg_V3`: chat lines stay on screen longer.
  Notice sizes, times and wording are settings. Texts saved from WebAdmin
  keep their spaces.
- A spectator who joins a team gets the stats log lines the game leaves out
  (`bLogSpectatorJoins`).
- WebAdmin: two pages, the version in the mutator's name, changes apply
  within about 2 seconds. `MoveCooldown` 15 (was 60).
- Server log: every setting at each map start, and a summary of each match.
- A failed map change no longer leaves the match unplayable.
- Tools: several game servers in one config; the country table
  (`UpdateGeoTable.ps1`).

## 1.1.1

- Admin commands (`!balance on`, `off`, `status`) work in chat even when
  `bChatCommands` is off, and commands typed in team chat are recognised.
- The ratings file is read once; a failed load logs the checklist straight
  away.
- The version is shown in the startup log line and in `!balance status`.
- The game's own "players can't join the bigger team" rule
  (`bPlayersBalanceTeams`) stays on; the mutator lifts it only for the
  instant it moves someone. `bDisableStockBalancing` is removed, and bot
  balancing (`bBalanceTeams`) is no longer touched.
- Numbers no longer carry a stray `.00`; chat replies no longer appear twice
  or with the receiving player's name in front.
- Moves made during warmup no longer count toward `MaxMovesPerPlayer`.
- On-screen notices are white with only the team name in team colour.
- Ratings upload script `Tools/GetPlayerRankings.ps1`: alt GUIDs get the
  member's numbers, `.` as the decimal point, uploads only when something
  changed (temporary name, then renamed), optional FTPS, logins in a config
  file that is not in git.

## 1.1.0

- Player notices at the top of the screen (`bTopMessages`), with the client
  package `TeamBalanceMsg_V1`. Details always go to chat.
- Everyone is told, by name, when a player is queued to switch, when the
  switch happens, and when it is cancelled.
- The player concerned is told privately, and reminded while waiting.
- Messages are sent to each player directly (the game's broadcast limit
  dropped some).

## 1.0.9

- Fixes 1.0.8, which did not compile.
- A living player is never switched (switching kills the pawn, which the
  stats log records as a suicide). At match start, players without a pawn
  move at once and the rest at their next death.

## 1.0.8

- Team moves are written to the stats log as a `TeamChange` event.

## 1.0.7

- Ratings file diagnostics in the server log, and the optional
  `FormatVersion`, `GeneratedAt` and `ExpectedCount` header lines.
- Admin command `!balance status`.

## 1.0.6

- Admin switch: `!balance off` / `!balance on` (saved across maps).

## 1.0.5

- Escalation: when the gap exceeds `Tolerance` × `EscalationFactor`,
  established players can be moved too.
- Deferred swaps for even teams.

## 1.0.4

- Tuned for Instagib CTF: queued moves checked every 0.25 s; center-screen
  messages (`bCenterMessages`).

## 1.0.3

- Mid-match moves wait until the player is dead, and only recent joiners
  can be moved (or anyone, to fix sizes 2 or more apart). A per-player move
  limit, no moves near the end of a match.

## 1.0.2

- Ratings load retried after a server start (removed in 1.1.1).

## 1.0.1

- Fixed a compile error.

## 1.0.0

- First version.
