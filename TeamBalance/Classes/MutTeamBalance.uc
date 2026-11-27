//=============================================================================
// MutTeamBalance
// Version: 1.3.2
//
// Copyright (C) 2026 Silly Hats Only (sho-gh). Licensed under the GNU General
// Public License, version 3 or later, with an additional permission for
// Unreal Tournament 2004: see LICENSE and NOTICE. What changed in each
// version: CHANGELOG.md.
//
// Rating-based team balancer for UT2004 CTF. Server-side only.
//   * Ratings are read from System\TeamBalanceRatings.ini (written daily by
//     the admin script, one line per GUID, roll-ups already applied).
//   * Optional (bLogSightings, on by default): every GUID seen is recorded
//     in System\TeamBalanceSightings.ini, names and raw IPs, this server
//     only.
//   * Settings live in System\MutTeamBalance.ini and in WebAdmin.
//   * Who was switched lately and the teams of the last maps are kept in
//     System\TeamBalanceHistory.ini (spreading moves, mixing teams).
//
// A player's score is made in one place, MetricScore(). Everything else works
// on the resulting score.
//=============================================================================
class MutTeamBalance extends Mutator
    config(MutTeamBalance);

const MaxMovesPerPass = 3;
const MixPairPlayers  = 16;    // MixStep tries two swaps at once up to this many players
const RecheckInterval = 15.0;    // mid-match skill check again after this, even with no roster change
const PollInterval    = 0.25;  // fast tick: only watches queued moves
const SlowInterval    = 2.0;   // full roster/balance work
const NewPlayerSigma  = 8.333;
const BotStartMu      = 25.0;    // with NewPlayerSigma: the stats bot's values for a player it has not rated
const NoOwnerGuid     = "00000000000000000000000000000000";    // no CD key has it: a name listed for it is reserved
const Version         = "1.3.2";
const MsgPackage     = "TeamBalanceMsg_V3";  // must match the class'...' references below
const NoticeTimeout   = 30.0;  // give up on a "you are now on X" spawn notice after this
const RankOnJoinDelay = 5.0;   // bShowRankOnJoin: seconds after joining
const VoteChangeDelay = 20.0;  // a player can change their vote at most this often
const QueuedNoticeDelay   = 5.0;  // public "will switch" line only if still waiting after this
const TakeOutRespawnDelay = 0.5;  // a player taken out respawns this much later (see SwitchNow)
const PreStartCountDown   = 2;    // the pre-start pass runs this many seconds before the match starts
const WinChanceSlope   = 2.2;     // win-chance curve slope x score spread (stats logs: 2.16 on one server, 2.29 with a second)
const RefMuWeight      = 0.70;    // SpreadMargin is in score points at these weights (the defaults before 1.3.0, on the Elo range the stats bot has again since 0.2.18)
const RefEloWeight     = 0.21;
const DefMuWeight      = 0.70;    // ExtraPlayerPoints is in score points at these weights (the defaults since 1.3.1)
const DefEloWeight     = 0.077;
const MinSpreadPlayers = 20;      // fewer rated players: no spread, the fixed points are used
const SettledSigma     = 7.0;     // a game type's own ratings count players under this sigma (IsSettled)
const TeamsPackage     = "TeamBalanceTeams_V3";   // team display; must match the class'...' references below
const MinDisplaySeconds = 3;      // the teams show at least this long, even if everyone is ready
const DisplayBaseSeconds = 15;    // the teams show this long plus TeamDisplayPerPlayer per human player...
const OffDisplaySeconds = 10;     // ...or this long while balancing is off (nothing to do but look)
const RequestCooldown  = 2.0;     // right-clicks closer together than this are ignored
const MaxAskers        = 8;       // switch requests looked at together (2^8 combinations)
const IdleWarnSeconds  = 15;      // IdleSeconds: the private warning comes this long before the move
const MinIdleSeconds   = 30;      // ...and IdleSeconds is at least this (0 = off)
const RoundTurnSeconds = 2.0;     // ...a turn this soon after Bombing Run's new round (its view reset) doesn't count

// TeamBalanceMessage switches (see that class for the text)
const MSG_QUEUED      = 0;     // + team
const MSG_MOVED       = 2;     // + team
const MSG_STAYS       = 4;     // + team
const MSG_SWAPQUEUED  = 6;
const MSG_SWAPPED     = 7;
const MSG_BALANCED    = 8;
const MSG_EVEN        = 9;
const MSG_ON          = 10;
const MSG_OFF         = 11;
const MSG_NEWPLAYER   = 12;    // + team
const MSG_YOUQUEUED   = 20;    // + team
const MSG_YOUMOVED    = 22;    // + team
const MSG_YOUSTAY     = 24;    // + team
const MSG_YOUSWAP     = 26;    // + team
const MSG_YOUNEWPLAYER = 28;   // + team
const MSG_YOUSWAPNEW  = 30;    // + team
const NumMsgTexts     = 16;    // TeamBalanceMessage text count

// ---------------------------------------------------------------- settings
var config bool           bEnabled;
var config float          MuWeight;               // score = MuWeight*Mu + EloWeight*Elo
var config float          EloWeight;
var config int            ChatCommandCooldown;
var config bool           bBalanceOnMatchStart;
var config int            MinPlayersForBalance;
var config float          DefaultUnknownRating;   // mu given to unknown GUIDs
var config float          DefaultUnknownElo;
var config int            ToleranceMode;          // 0 = win chances (points from the ratings' spread), 1 = fixed score points
var config float          ToleranceWinChance;     // mode 0: act above this win chance of the stronger team (%)
var config float          TargetWinChance;        // mode 0: once acting, aim for this
var config float          Tolerance;              // mode 1: act only if team gap exceeds this
var config float          TargetGap;              // mode 1: once acting, aim for this gap
var config int            MoveCooldown;           // seconds between automatic passes
var config bool           bTournamentMode;        // manual override: balancing off
var config bool           bAutoTournamentOnPassword;
var config bool           bChatCommands;
var config bool           bAnnounce;
var config bool           bLogSightings;
var config bool           bShowRankOnJoin;        // tell each player their rating (!rank) when they join
var config bool           bRankAllForEveryone;    // !rankall for every player, not only admins (default off)
var config int            MinPlayersToShowRatings;
var config int            JoinGraceSeconds;       // mid-match: only players newer than this can be moved
var config int            MaxMovesPerPlayer;      // per map
var config int            EndGuardSeconds;        // no moves in the last N seconds of a timed match
var config int            GoalGuardCaps;          // no moves when a team is within N caps of the goal score
var config int            DeferredMoveTimeout;    // give up on a queued move after N seconds
var config bool           bNotifyMoved;           // private message to moved players
var config bool           bCenterMessages;        // center-screen text instead of (fast-scrolling) chat
var config float          EscalationFactor;       // gap > Tolerance*this => established players can be moved (0 = never)
var config int            DeferredSwapTimeout;    // give up on a queued swap after N seconds
var config int            SwapMode;               // 0 = when both dead, 1 = at the first death, 2 = at once
var config int            MoveMode;               // single moves: 0 = at the player's next death, 1 = at once
var config string         LiveRatingsURL;         // http://... ratings file, downloaded at each map start ("" = off)
var config string         LiveRatingsURL_BR;      // ...Bombing Run's ("" = LiveRatingsURL with _BR added)
var config string         LiveRatingsURL_TAM;     // ...Team Arena Master's ("" = LiveRatingsURL with _TAM added)
var config bool           bNameProtection;        // rename a player who uses a registered player's name with another GUID (TeamBalanceNames)
var config string         LiveNamesURL;           // http://... names file, downloaded at each map start ("" = TeamBalanceNames.ini next to LiveRatingsURL)
var config bool           bTopMessages;           // on-screen notices, at the top or the bottom (clients download MsgPackage)
var config int            NoticePlace;            // ...where: 0 at the top, 1 at the bottom, 2 chat only (players' own pick first; needs TeamsPackage)
var config int            BottomNoticeY;          // ...at the bottom: how far down, in percent of the screen height
var config int            BottomNoticeFontSize;   // ...there, the notices everyone sees (higher = bigger)
var config int            BottomYouNoticeFontSize;    // ...and those for the player concerned
var config int            NoticeFontSize;         // top notices everyone sees (higher = bigger)
var config int            YouNoticeFontSize;      // top notices for the player concerned
var config int            NoticeSeconds;          // how long top notices everyone sees stay on screen
var config int            YouNoticeSeconds;       // ...and those for the player concerned
var config int            YouWaitSeconds;         // "you will switch" notices stay until the switch, at most this long (0 = off)
var config int            ChatSeconds;            // how long our chat lines stay on screen (0 = the game's 3 s)
var config string         ChatPrefix;             // in front of every chat line ("[TB]"; empty = none)
var config bool           bAllowVoteOff;          // players can vote balancing off for the map (!voteoff)
var config int            VoteOffPercent;         // off while more than this % of each team votes off
var config bool           bMixTeams;              // before the start, split up recent maps' teammates (within TargetGap; the tolerance against a repeat)
var config int            HistoryMaps;            // moves and line-ups of this many maps remembered (TeamBalanceHistory.ini)
var config int            HistoryIdleMinutes;     // ...forgotten after this long without play (0 = never)
var config float          SpreadMargin;           // a gap this much worse is accepted to move a less-moved player
var config bool           bLogSpectatorJoins;     // write the stats team line the game leaves out for spectators who join
var config bool           bMidMatchBalance;       // during the match, balance by skill (off = only sizes 2+ apart)
var config bool           bJoinSwaps;             // during the match, swap a joiner who tips the gap with one player (also with bMidMatchBalance off)
var config bool           bLeaveRebalance;        // during the match, after a player leaves, one move or swap of anyone if the gap is over the tolerance (also with bMidMatchBalance off)
var config int            LeaveWaitSeconds;       // ...this long after the last leave (a player who joins meanwhile is left to bJoinSwaps)
var config bool           bRefuseUnfairSwitches;  // during the match, a player's own switch that makes the teams unfair is undone before it takes effect (RefuseSwitch)
var config bool           bNoMidMatchChanges;     // once the match runs, the balancer changes no teams at all, not even sizes 2+ apart (ChangesFrozen)
var config int            IdleSeconds;            // during the match, a player idle this long is moved to spectators (0 = off; WatchIdle)
var config bool           bUnevenTotals;          // sizes one apart: the gap compares team totals, not averages
var config float          ExtraPlayerPoints;      // ...and the bigger team's total counts this much more per extra player
var config int            TeamDisplaySeconds;     // before the match, show the teams at most this long (0 = off; clients download TeamsPackage)
var config int            TeamDisplayPerPlayer;   // ...for DisplayBaseSeconds plus this per human player
var config int            TeamDisplayJoinSeconds; // ...plus this for each player who arrives meanwhile
var config bool           bSwitchRequests;        // ...and a right-click asks to switch
var config bool           bCountryFlags;          // ...with a country flag before each name (TeamBalanceGeo.ini)
var config bool           bDisplayRatings;        // ...and each player's score at the end of their row (default off)
var config int            MultiKillsFrom;         // ...the multi-kills after the names from this many kills: 2 all, 3 no Double Kill (default), ... 8 Holy Shit only, 9 none
var config int            TeamDisplayPeekSeconds; // during the match, !teams shows the teams this long (3 to 60)
// Notice wording (screen, chat and log). %player%, %player2%, %team%.
// Empty = the built-in wording in MsgPackage.
var config string         MsgQueued, MsgMoved, MsgStays, MsgSwapQueued, MsgSwapped;
var config string         MsgBalanced, MsgEven, MsgOn, MsgOff;
var config string         MsgYouQueued, MsgYouMoved, MsgYouStay, MsgYouSwap;
var config string         MsgNewPlayer, MsgYouNewPlayer, MsgYouSwapNew;

// ---------------------------------------------------------- runtime state
var array<string> CacheGuid;
var array<float>  CacheElo;
var array<float>  CacheMu;
var array<float>  CacheSigma;
var array<float>  CacheRating;
var array<byte>   CacheSame;     // 1 = same numbers as an earlier entry: another GUID of the
                                 // same member (the bot gives them all one rating). !rank
                                 // counts such a member once.
var float  VarMu, VarElo, CovMuElo;   // spread of the rated players' Mu and Elo (NoteSpread)
var int    NumSpread;                 // rated players in it (0 = no spread known)
var float  TolPts, TargetPts, SpreadPts;  // tolerance, target and SpreadMargin in score points now (UpdateGapLimits)
var float  ExtraPts;                  // ...and ExtraPlayerPoints
var string LastGapLimits;             // the last gap limits line logged

var array<Controller> GCtrl;     // current human roster
var array<float>      GScore;
var array<int>        GTeam;
var array<string>     GKey;      // GUID (RosterKey): the history's key
var array<int>        GRecent;   // moves this map and the HistoryMaps before (NoteRecent)
var int   N0, N1;
var float Sum0, Sum1;

var array<string> SeenGuid;      // sightings written this map
var array<string> UnknownGuid;   // unknown GUIDs already logged this map

var bool  bWasActive, bWasWaiting;
var int   LastSig;
var string RatingsInfo;     // one-line summary for !balance status
var float LastActionTime, LastCmdTime, LastRecheck;
var PlayerController PendingPC;  // asked for !balance; answered at the next slow tick
var TeamBalanceBH BH;
var TeamBalanceRules Rules;     // sees every kill (NoteKill)
var class<DamageType> DeathType;    // the damage type of the death being scored (Rules.PreventDeath), till NoteKill
var bool bFirstBloodDone;       // this match's First Blood is given (NoteKill)
var float LastSlowTick;

var array<int>   TrkID;          // per-player tracking (by PlayerID), per map
var array<float> TrkJoin;
var array<int>   TrkMoves;
var array<byte>  TrkWarm;        // 1 = moved during warmup (kept after the start-of-match reset)
var array<byte>  TrkTimedOut;    // 1 = a queued move of theirs timed out this map
var array<byte>  TrkOwnSwitch;   // 1 = switched teams themselves this match, fairly: the balancer moves others first (Movable)
var array<byte>  TrkRankShown;   // 1 = told their rating on joining (bShowRankOnJoin)
var array<byte>  TrkVoteOff;     // 1 = voted balancing off (!voteoff)
var array<float> TrkVoteTime;    // when they last voted or took their vote back
var array<string> TrkCountry;    // two-letter country code from the IP ("" = none), see CountryCode
var array<byte>  TrkCountryDone; // 1 = TrkCountry looked up
var array<byte>  TrkAsk;         // 1 = asked to switch (team display, right-click)
var array<byte>  TrkChose;       // 1 = switched at their own request this map
var array<int>   TrkSwapFor;     // swapped for this joiner (PlayerID; -1 = none): if they leave soon, the move doesn't count (NoteJoinerLeft)
var array<float> TrkSwapAt;      // ...when
var array<float> TrkAskTime;     // when they last right-clicked
var array<int>   TrkSpree;       // enemy kills this life (NoteKill), this match
var array<int>   TrkChain;       // multi-kill level now: 1 = a double kill (as UnrealPlayer.MultiKillLevel)
var array<float> TrkLastKill;    // when they last killed an enemy
var array<int>   TrkHeads;       // headshot kills this match (Head Hunter at HeadHunterShots)
var array<string> TrkRewards;    // 15 counts in TLChars: sprees of 5..30 kills, multi-kills of 2..8+, First Blood, Head Hunter ("" = none)
var array<float> TrkActive;      // when they last moved, turned, fired, chatted or respawned (WatchIdle)
var array<float> TrkIdleSeen;    // ...when WatchIdle last saw them on a team, in a live match
var array<int>   TrkYaw, TrkPitch;   // ...their view then
var array<float> TrkFire;        // ...their weapon's next fire times then (they change only when it fires)
var array<Pawn>  TrkPawn;        // ...their pawn then (None: dead)
var array<byte>  TrkIdleWarned;  // 1 = told they will be moved to spectators (never picked for a switch meanwhile)

var array<Controller> PendCtrl;  // queued moves, waiting for the player to die
var array<int>        PendTeam;
var array<float>      PendExpire;
var array<Controller> PendPartner;      // second player of a swap (None for a single move)
var array<int>        PendPartnerTeam;  // -1 when there is no partner
var array<Pawn>       PendPawn;         // pawn last seen for each queued player (respawn reminders)
var array<Pawn>       PendPartnerPawn;
var array<byte>       PendQuiet;        // 1 = done at once (MoveMode/SwapMode), so never announced as queued
var array<float>      PendTold;         // when each queued player was last told (respawn reminders)
var array<float>      PendPartnerTold;
var array<float>      PendShowAt;       // when the public "will switch" line is due (0 = shown already, or quiet)
var array<string>     PendNote;         // the reason, first on its chat lines ("A player left."; "" = none)
var array<byte>       PendAdmin;        // 1 = from an admin's !balance: kept while balancing is off, frozen or near the end
var bool bEscalated;                    // this pass is dealing with a big gap
var bool bAdminCheck;                   // this pass is an admin's !balance: no setting stops it (ProcessPending)
var PlayerReplicationInfo CheckAsker;   // ...who asked for this pass (!balance), named on its switches (PassNote)
var bool bJoinerPass;                   // this pass is only for a player who joined (bJoinSwaps, bMidMatchBalance off)
var int  JoinEscalations;               // ...passes that may still escalate: one per player who joined (EscalatesAt)
var bool  bLeavePass;                   // this pass follows a leave (bLeaveRebalance): anyone may be moved or swapped
var float LeaveDue;                     // when the leave pass is due (0 = none)
var int   LeaveCount;                   // players who left since the leave passes began (the chat's reason)
var int   LeaveSwitches;                // leave passes still allowed: one switch per player who left
var bool bUneven;                       // team sizes 2 or more apart (see UnevenTeams)
var bool bPreferOthers;                 // first search: leave players below alone if anyone else will do
var bool bStartPass;                    // ...players moved in warmup (match-start pass only)
                                        // ...players already moved this match (always)
                                        // ...and players whose queued move timed out (always)
var bool bMoveAgain;                    // ...but not players the balancer itself switched before the match (PlanPreStart's second plan)
var array<int> PlanA, PlanB;            // a pass planned before the match (PlanPass): who switches, in order (B -1 = a move)
var array<int> KeepA, KeepB;            // ...the first plan, kept while the second is made (PlanPreStart)
var string LastCheckLog;               // last "checked"/"no move" log line, so repeats are not logged
var TeamBalanceSettings MsgSettings;    // sends the notice wording and sizes to clients
var TeamBalanceHttp LiveFetch;          // live ratings download in progress
var int LiveStage;                      // ...of this game type's own file (1) or the CTF file (0)
var string GameSuffix;                  // this game type's ratings file: "" (CTF, other games), "_BR", "_TAM"
var class<TeamBalanceRatingsBase> RatingsClass;    // the ratings in use (ChooseRatings): CTF's or this game type's
var array<string> ProtKey, ProtGuid, ProtShown;    // name protection: each name's NameKey, a GUID it belongs to, the name as listed
var TeamBalanceHttp NamesFetch;                    // ...names download in progress
var array<PlayerController> NameCtrl;              // ...players whose name was checked
var array<string> NameSeen;                        // ...and the name checked (checked again when it changes)
var array<float> NameSince;                        // ...when first seen (this map)
var array<string> NameWarn;                        // ...a warning held back until RankOnJoinDelay after that: the name taken

var array<PlayerController>      OutPC;     // private notices, sent at the end of each tick so they
var array<int>                   OutSwitch; // always arrive after any public announcement made in
var array<PlayerReplicationInfo> OutPRI1;   // the same tick (-1 switch = plain text, no top message)
var array<PlayerReplicationInfo> OutPRI2;
var array<string>                OutMsg;
var array<string>                OutDetail;
var array<byte>                  OutQuiet;  // 1 = screen only, no chat line (reminders)

var array<Controller> NoticeCtrl;       // moved players: told their new team again when they spawn
var array<int>        NoticeTeam;
var array<float>      NoticeExpire;
var array<float>      NoticeStart;      // when they were told the first time
var array<int>        NoticeSwitch;     // which "you" notice (MSG_YOUMOVED, MSG_YOUNEWPLAYER, MSG_YOUSWAPNEW)
var array<PlayerReplicationInfo> NoticePRI2;   // the new player, for MSG_YOUSWAPNEW

var array<Controller> RespawnCtrl;      // taken out (SwitchNow): respawned on the new team at RespawnTime
var array<float>      RespawnTime;

var float MatchStartTime;               // when this map's match started (0 = not yet)
var int   MatchMoves, MatchSwaps, MatchCancelled;   // this match, for the summary line
var float GapSum, GapMax;               // team gap, sampled every slow tick of the match
var int   GapSamples;
var bool  bSummaryDone;

var array<string> SetName;              // every setting, name and value (CollectSettings)
var array<string> SetVal;
var array<string> LastSetVal;           // values last logged, to log changes
var int   NumLineSettings;              // the settings line leaves out the notice texts
var Controller SwapPartner;             // the other player of the swap ExecuteMove is doing

var bool bMsgPackage;                   // MsgPackage is in the package map (clients have it)
var array<PlayerController> ChatPC;     // each player's TeamBalanceChat (chat lines with ChatSeconds)
var array<TeamBalanceChat>  ChatLink;
var bool bVotedOff;                     // the players voted balancing off for this map
var PlayerReplicationInfo MovingPRI;    // set while ExecuteMove changes this player's team
var PlayerReplicationInfo JudgedPRI;    // the own switch RefuseSwitch judged last (the game's line reaches it once per receiver)
var float JudgedTime;
var array<PlayerReplicationInfo> FixPRI;    // refused switches: their stats team line, written next tick (Tick)
var PlayerReplicationInfo IdlePRI;      // being moved to spectators for idling: the game's own line is held back (TeamBalanceBH)
var bool  bRoundReset;                 // Bombing Run's next round is counting down (ResetCountDown)...
var float RoundResetAt;                 // ...and it turned everyone's view then: no sign of the players (IdleActive)

var TeamBalanceHistory History;         // moves and line-ups of recent maps
var bool bPreStartDone;                 // the pre-start pass ran this map
var bool bLineupSaved;                  // this map's teams went into the history
var string TravelURL;                   // the map change the game started (ServerTraveling; "" = none)
var bool   bTravelLineup;               // ...and the line-up saved for it (undone if it fails: TravelFailed)
var string TravelFailMap;               // a map change that failed, told to everyone a moment later
var float  TravelFailedAt;              // ...when it failed (0 = nothing to tell)
var array<int>   CandA, CandB;          // FindBestAction: every acceptable move/swap
var array<float> CandG;                 // ...the gap it leaves
var array<int>   CandMax, CandSum;      // ...its players' recent moves (most-moved one, all)
var array<int>   CandCost;              // ...MixTeams: the line-up cost it leaves
var array<int>   PairW;                 // MixTeams: how often players i and j were teammates lately
var array<byte>  PairLast;              // ...1 = teammates on the last map
var Controller   MixA, MixB;            // the first swap MixTeams made
var array<PlayerReplicationInfo> SpecPRI;   // spectators, to catch them joining a team
var bool bNoMix;                        // RunBalance: a pre-start pass without MixTeams (team display)
var array<Controller> PassMoved;        // players moved in the current RunBalance pass (never twice in one)
var TeamBalanceGeo Geo;                 // the IP-to-country table (None: not read)
var float  NextTeamScores;              // TeamScores: when to work them out again
var string LastAvg0, LastAvg1, LastRatings, LastGapLine;

var bool  bTeamsPackage;                // TeamsPackage is in the package map (clients have it)
var bool  bHolding;                     // the countdown is held for the team display
var bool  bDisplay;                     // the teams show (until the match starts)
var bool  bDisplayShown;                // the teams were shown on this map
var float DisplayStart, DisplayEnd;     // when they first showed; when the hold ends at the latest
var int   DisplayPlayers;               // human players on teams at the last check (arrivals add time)
var int   DisplaySig;                   // DisplaySignature at the last check
var bool  bPreMatchPass;                // a balancing pass ran before the match on this map...
var int   PreMatchSig;                  // ...and left these players and teams (DisplaySignature): the match-start pass acts only if they changed
var bool  bHintsDirty;                  // the players' lines need working out again
var float NextHints;                    // ...and anyway at this time (ratings may have arrived)
var float NextLinkRefresh;              // during the match: RefreshLinks at this time
var bool bLinkBacklog;                  // a link's changed texts didn't all fit its budget (TakeBudget): refresh sooner
// The match timeline, for the team display during the match and at its end
// (TimelineTick, SendTimeline).
var bool   bTLStarted, bTLDone;         // recording since the match start / the match is over
var bool   bTLTimeUp;                   // the match ran out of time
var string TLStrength, TLLastValue;     // the gap where it changed, 3-character records (TimelineSample) / the last value
var string TLMoves;                     // ",312r,330b,": balancer moves, second of the match and the new team
var string TLCaps;                      // ",95r,410b,": flag captures, the same way
var string TLSizes, TLLastSizes;        // ",0=EE,95=FE,": team sizes when they changed / the last
var string TLSwitches, TLJoins, TLLeaves;   // ",312r,": own switches (to that team), joins, leaves
var string TLOnOff;                     // ",0f,312n,": balancing turned off (f) / on (n); "0f": off at the start
var bool   bTLOn;                       // ...as last recorded
var int    TLSwitchCount, TLJoinCount, TLLeaveCount;
var array<int>  TLPID;                  // during the match: who is on which team, as WatchTeams saw it last
var array<byte> TLTeam;                 // (the timeline's joins, leaves and switches, and own switches)
var array<string> TLName;               // ...and their names (a player who left is gone when WatchTeams sees it: NoteLeave's notice)
var bool   bTeamsNoted;                 // ...WatchTeams has noted the teams since the match started
var bool   bWarmupOn, bWarmupReset;     // UTComp's warmup was on at the match start; its end restarted the match's counts (GameReset)
var int    TLOvertime;                  // when overtime began (0: no overtime)
var int    TLValidCount;                // samples with both teams
var float  TLGapSum;                    // the gaps of those samples (for the average)
var int    TLLastCheck, TLDuration, TLMoveCount, TLMaxGapTime;
var float  TLScore0, TLScore1;          // the team scores last seen (a rise is a capture)
var float  TLMaxGap;                    // the biggest gap (signed: + Red stronger) and when
var float  TLGapNow;                    // the gap at the last sample (signed): the number at the line's end
var string TLNote;                      // the line under the timeline
var array<PlayerController> DisplayPC;    // each player's TeamBalanceTeams
var array<TeamBalanceTeams> DisplayLink;
var array<int>              DisplaySeen;  // its Requests counted so far
var array<int>              DisplayPinSeen;    // ...and its PinReports
var array<int>              DisplayBudget;     // ...the characters of text it may still get at this moment (TakeBudget),
var array<float>            DisplayBudgetAt;   // ...which moment that is,
var array<int>              DisplayWaiting;    // ...and its texts that didn't fit, as bits (LinkText numbers; SendTexts)
var array<byte>             DisplaySpecHint;   // ...and whether the player's spectator hint is done (HintSpecView)
var array<string>           SpecHintTold;      // HintSpecView: the GUIDs (RosterKey) told on this map
var string LinkWant[19];                // UpdateLinks: what each display text (LinkText) should be now
var bool  bByRequest;                   // ExecuteMove is doing a switch the player asked for
var array<int>  ReqAsk;                 // PrepareRequests: roster indexes of the players who asked
var array<byte> ReqOK;                  // ...1 = this roster player can still switch by request
var float ReqGLim;                      // ...gap allowed after switches by request
var int   ReqDLim;                      // ...team size difference allowed

//=============================================================================
// Setup
//=============================================================================
function PreBeginPlay()
{
    Super.PreBeginPlay();
    // Only works during game init, which is when mutators are spawned.
    // Needed for the top notices and for chat lines with their own time.
    bMsgPackage = bTopMessages || ChatSeconds > 0 || YouWaitSeconds > 0;
    if (bMsgPackage)
        AddToPackageMap(MsgPackage);
    // The team display before the match (TeamDisplaySeconds).
    bTeamsPackage = TeamDisplaySeconds > 0;
    if (bTeamsPackage)
        AddToPackageMap(TeamsPackage);
}

// Notice wording and font sizes from the settings. The server uses them for
// the chat line and the log; with top-of-screen messages on, a
// TeamBalanceSettings actor also sends them to every client.
function SetupMessages()
{
    local int i;

    if (bTopMessages)
    {
        MsgSettings = Spawn(class'TeamBalanceMsg_V3.TeamBalanceSettings');
        if (MsgSettings != None)
        {
            for (i = 0; i < ArrayCount(MsgSettings.Text); i++)
                MsgSettings.Text[i] = MsgText(i);
            MsgSettings.PublicFontSize = NoticeFontSize;
            MsgSettings.YouFontSize    = YouNoticeFontSize;
            MsgSettings.PublicSeconds  = Max(NoticeSeconds, 1);
            MsgSettings.YouSeconds     = Max(YouNoticeSeconds, 1);
            MsgSettings.Apply();
            return;
        }
    }
    // Not sent to clients (they don't have the package): server use only.
    for (i = 0; i < NumMsgTexts; i++)
        class'TeamBalanceMsg_V3.TeamBalanceMessage'.static.SetText(i, MsgText(i));
}

// Seconds a "you" notice stays on screen. Repeats to the same player come only
// after this, so the same line never shows twice at once.
function float RepeatGap()
{
    return Max(YouNoticeSeconds, 1);
}

// The same for the "you will switch" notice, which stays up for
// YouWaitSeconds: reminders at respawn come only once it has gone.
function float WaitRepeatGap()
{
    return Max(RepeatGap(), YouWaitSeconds);
}

// The configured wording for TeamBalanceMessage text index i ("" = built-in).
function string MsgText(int i)
{
    switch (i)
    {
        case 0:  return MsgQueued;
        case 1:  return MsgMoved;
        case 2:  return MsgStays;
        case 3:  return MsgSwapQueued;
        case 4:  return MsgSwapped;
        case 5:  return MsgBalanced;
        case 6:  return MsgEven;
        case 7:  return MsgOn;
        case 8:  return MsgOff;
        case 9:  return MsgYouQueued;
        case 10: return MsgYouMoved;
        case 11: return MsgYouStay;
        case 12: return MsgYouSwap;
        case 13: return MsgNewPlayer;
        case 14: return MsgYouNewPlayer;
        case 15: return MsgYouSwapNew;
    }
    return "";
}

function PostBeginPlay()
{
    Super.PostBeginPlay();

    Disable('Tick');    // only for a refused switch's stats line (RefuseSwitch)
    ChooseRatings();
    LoadRatings();
    FixWebAdminTexts();
    UpgradeOldTexts();
    SetupMessages();
    StartLiveRatings();
    LoadNames(Eval(class'TeamBalanceNames'.default.LoadedFrom != "", class'TeamBalanceNames'.default.LoadedFrom, "TeamBalanceNames.ini"));
    StartLiveNames();
    // A per-object config object reads the ini cache when it is made, so it
    // sees what the last map saved (class defaults would not).
    History = new(None, "History") class'TeamBalanceHistory';
    History.Prune(HistoryMaps);
    LastCmdTime    = -10000.0;
    LastActionTime = -10000.0;
    LastSlowTick   = -10000.0;
    LastRecheck    = 0.0;
    bWasActive     = BalancingActive();
    bWasWaiting    = Level.Game.bWaitingToStartMatch;
    HoldCountdown();

    // Always watch chat: admin commands work even when bChatCommands is off
    // (HandleChat applies that setting to the player commands).
    if (Level.Game.BroadcastHandler != None)
    {
        BH = Spawn(class'TeamBalanceBH');
        BH.Mut = Self;
        Level.Game.BroadcastHandler.RegisterBroadcastHandler(BH);
    }
    // every kill, for the rewards on the team display (sprees, multi-kills,
    // First Blood, Head Hunter)
    Rules = Spawn(class'TeamBalanceRules');
    if (Rules != None)
    {
        Rules.Mut = Self;
        Level.Game.AddGameModifier(Rules);
    }

    SetTimer(PollInterval, true);
    Log("[TeamBalance] v" $ Version $ " started. Score=" $ ScoreFormula()
        $ " Tolerance=" $ Fmt1(TolPts) $ WinNote(TolPts) $ " Target=" $ Fmt1(TargetPts) $ WinNote(TargetPts)
        $ " MinPlayers=" $ MinPlayersForBalance
        $ " Active=" $ bWasActive);
    LogSettings("map start");
    if (bTeamsPackage)
        ReadGeoTable();
}

// The country table for the flags on the team display (TeamBalanceGeo.ini,
// read by the engine at server start). Prepare takes a few milliseconds.
function ReadGeoTable()
{
    Geo = new(None) class'TeamBalanceGeo';
    if (Geo.Prepare())
        Log("[TeamBalance] country table: " $ Geo.RangeCount $ " ranges, " $ (Geo.CodeList.Length - 1)
            $ " countries (DB-IP " $ Geo.Month $ ")");
    else
    {
        Log("[TeamBalance] country table not used: " $ Geo.Problem $ " - no flags on the team display");
        Geo = None;
    }
}

// A player's country from their IP address ("" = none: unknown, local, a
// bot, or no table), looked up once per player.
function string CountryCode(Controller C)
{
    local int T;

    if (C == None || C.PlayerReplicationInfo == None)
        return "";
    T = TrackIndex(C.PlayerReplicationInfo.PlayerID);
    if (TrkCountryDone[T] == 0 && Geo != None && PlayerController(C) != None)
    {
        TrkCountryDone[T] = 1;
        TrkCountry[T] = Geo.CountryOf(PlayerController(C).GetPlayerNetworkAddress());
    }
    return TrkCountry[T];
}

//=============================================================================
// Settings in the server log, so matches can be compared
//=============================================================================
// Every setting as name/value pairs, in WebAdmin order. The notice texts come
// last and are left out of the settings line (only their changes are logged).
function CollectSettings()
{
    SetName.Length = 0;
    SetVal.Length  = 0;
    NoteSetting("bEnabled", string(bEnabled));
    NoteSetting("bTournamentMode", string(bTournamentMode));
    NoteSetting("bAutoTournamentOnPassword", string(bAutoTournamentOnPassword));
    NoteSetting("MinPlayersForBalance", string(MinPlayersForBalance));
    NoteSetting("bBalanceOnMatchStart", string(bBalanceOnMatchStart));
    NoteSetting("ToleranceMode", string(ToleranceMode));
    NoteSetting("ToleranceWinChance", Fmt1(ToleranceWinChance));
    NoteSetting("TargetWinChance", Fmt1(TargetWinChance));
    NoteSetting("Tolerance", Fmt2(Tolerance));
    NoteSetting("TargetGap", Fmt2(TargetGap));
    NoteSetting("bUnevenTotals", string(bUnevenTotals));
    NoteSetting("ExtraPlayerPoints", Fmt1(ExtraPlayerPoints));
    NoteSetting("EscalationFactor", Fmt2(EscalationFactor));
    NoteSetting("MoveCooldown", string(MoveCooldown));
    NoteSetting("JoinGraceSeconds", string(JoinGraceSeconds));
    NoteSetting("MaxMovesPerPlayer", string(MaxMovesPerPlayer));
    NoteSetting("EndGuardSeconds", string(EndGuardSeconds));
    NoteSetting("GoalGuardCaps", string(GoalGuardCaps));
    NoteSetting("MoveMode", string(MoveMode));
    NoteSetting("DeferredMoveTimeout", string(DeferredMoveTimeout));
    NoteSetting("SwapMode", string(SwapMode));
    NoteSetting("DeferredSwapTimeout", string(DeferredSwapTimeout));
    NoteSetting("bMixTeams", string(bMixTeams));
    NoteSetting("HistoryMaps", string(HistoryMaps));
    NoteSetting("HistoryIdleMinutes", string(HistoryIdleMinutes));
    NoteSetting("SpreadMargin", Fmt2(SpreadMargin));
    NoteSetting("bMidMatchBalance", string(bMidMatchBalance));
    NoteSetting("bJoinSwaps", string(bJoinSwaps));
    NoteSetting("bLeaveRebalance", string(bLeaveRebalance));
    NoteSetting("LeaveWaitSeconds", string(LeaveWaitSeconds));
    NoteSetting("bRefuseUnfairSwitches", string(bRefuseUnfairSwitches));
    NoteSetting("bNoMidMatchChanges", string(bNoMidMatchChanges));
    NoteSetting("IdleSeconds", string(IdleSeconds));
    NoteSetting("TeamDisplaySeconds", string(TeamDisplaySeconds));
    NoteSetting("TeamDisplayPerPlayer", string(TeamDisplayPerPlayer));
    NoteSetting("TeamDisplayJoinSeconds", string(TeamDisplayJoinSeconds));
    NoteSetting("bSwitchRequests", string(bSwitchRequests));
    NoteSetting("bCountryFlags", string(bCountryFlags));
    NoteSetting("bDisplayRatings", string(bDisplayRatings));
    NoteSetting("MultiKillsFrom", string(MultiKillsFrom));
    NoteSetting("TeamDisplayPeekSeconds", string(TeamDisplayPeekSeconds));
    NoteSetting("MuWeight", FmtW(MuWeight));
    NoteSetting("EloWeight", FmtW(EloWeight));
    NoteSetting("DefaultUnknownRating", Fmt2(DefaultUnknownRating));
    NoteSetting("DefaultUnknownElo", Fmt2(DefaultUnknownElo));
    NoteSetting("LiveRatingsURL", LiveRatingsURL);    // the addresses are never logged, see SettingText
    NoteSetting("LiveRatingsURL_BR", LiveRatingsURL_BR);
    NoteSetting("LiveRatingsURL_TAM", LiveRatingsURL_TAM);
    NoteSetting("bAnnounce", string(bAnnounce));
    NoteSetting("bNotifyMoved", string(bNotifyMoved));
    NoteSetting("bTopMessages", string(bTopMessages));
    NoteSetting("bCenterMessages", string(bCenterMessages));
    NoteSetting("NoticePlace", string(NoticePlace));
    NoteSetting("BottomNoticeY", string(BottomNoticeY));
    NoteSetting("BottomNoticeFontSize", string(BottomNoticeFontSize));
    NoteSetting("BottomYouNoticeFontSize", string(BottomYouNoticeFontSize));
    NoteSetting("NoticeFontSize", string(NoticeFontSize));
    NoteSetting("YouNoticeFontSize", string(YouNoticeFontSize));
    NoteSetting("NoticeSeconds", string(NoticeSeconds));
    NoteSetting("YouNoticeSeconds", string(YouNoticeSeconds));
    NoteSetting("YouWaitSeconds", string(YouWaitSeconds));
    NoteSetting("ChatSeconds", string(ChatSeconds));
    NoteSetting("ChatPrefix", ChatPrefix);
    NoteSetting("MinPlayersToShowRatings", string(MinPlayersToShowRatings));
    NoteSetting("bChatCommands", string(bChatCommands));
    NoteSetting("ChatCommandCooldown", string(ChatCommandCooldown));
    NoteSetting("bAllowVoteOff", string(bAllowVoteOff));
    NoteSetting("VoteOffPercent", string(VoteOffPercent));
    NoteSetting("bShowRankOnJoin", string(bShowRankOnJoin));
    NoteSetting("bRankAllForEveryone", string(bRankAllForEveryone));
    NoteSetting("bLogSightings", string(bLogSightings));
    NoteSetting("bLogSpectatorJoins", string(bLogSpectatorJoins));
    NoteSetting("bNameProtection", string(bNameProtection));
    NoteSetting("LiveNamesURL", LiveNamesURL);    // never logged, see SettingText
    NumLineSettings = SetName.Length;
    NoteSetting("MsgQueued", MsgQueued);
    NoteSetting("MsgMoved", MsgMoved);
    NoteSetting("MsgNewPlayer", MsgNewPlayer);
    NoteSetting("MsgStays", MsgStays);
    NoteSetting("MsgSwapQueued", MsgSwapQueued);
    NoteSetting("MsgSwapped", MsgSwapped);
    NoteSetting("MsgBalanced", MsgBalanced);
    NoteSetting("MsgEven", MsgEven);
    NoteSetting("MsgOn", MsgOn);
    NoteSetting("MsgOff", MsgOff);
    NoteSetting("MsgYouQueued", MsgYouQueued);
    NoteSetting("MsgYouMoved", MsgYouMoved);
    NoteSetting("MsgYouNewPlayer", MsgYouNewPlayer);
    NoteSetting("MsgYouStay", MsgYouStay);
    NoteSetting("MsgYouSwap", MsgYouSwap);
    NoteSetting("MsgYouSwapNew", MsgYouSwapNew);
}

function NoteSetting(string N, string V)
{
    SetName[SetName.Length] = N;
    SetVal[SetVal.Length]   = V;
}

// A value as it goes into the log. The live ratings addresses stay out of it
// (logs get shared); notice texts are quoted.
function string SettingText(int i, string V)
{
    if (SetName[i] == "LiveRatingsURL")
    {
        if (V == "")
            return "off";
        return "on";
    }
    if (IsLiveURLSetting(SetName[i]))    // a game type's or the names': empty = from LiveRatingsURL
    {
        if (V == "")
            return "auto";
        return "set";
    }
    if (i >= NumLineSettings)
        return "\"" $ V $ "\"";
    return V;
}

// Every balancing setting and the ratings file's date. The engine cuts a log
// line at about 950 characters, so a long list goes on in further lines
// ("settings (map start, more): ...", "settings (map start, more, more): ...");
// the ratings date ends the last one.
function LogSettings(string Label)
{
    local int i;
    local string S, P;

    CollectSettings();
    for (i = 0; i < NumLineSettings; i++)
    {
        P = " " $ SetName[i] $ "=" $ SettingText(i, SetVal[i]);
        if (Len(S) + Len(P) > 700)
        {
            Log("[TeamBalance] settings (" $ Label $ "):" $ S);
            Label = Label $ ", more";
            S = "";
        }
        S = S $ P;
    }
    Log("[TeamBalance] settings (" $ Label $ "):" $ S
        $ " | ratings " $ Eval(RatingsClass != class'TeamBalanceRatings', RatingsFile(RatingsClass) $ " ", "")
        $ "generated " $ RatingsClass.default.GeneratedAt);
    RememberSettings();
}

// After ReadLiveSettings: one line per setting changed since the last check
// (WebAdmin, or !balance on / off).
function LogSettingChanges()
{
    local int i;

    CollectSettings();
    if (LastSetVal.Length == SetVal.Length)
    {
        for (i = 0; i < SetVal.Length; i++)
        {
            if (SetVal[i] == LastSetVal[i])
                continue;
            if (IsLiveURLSetting(SetName[i]) && SetVal[i] != "" && LastSetVal[i] != "")
                Log("[TeamBalance] setting changed: " $ SetName[i] $ " (new address, used from the next map)");
            else
                Log("[TeamBalance] setting changed: " $ SetName[i] $ " " $ SettingText(i, LastSetVal[i])
                    $ " -> " $ SettingText(i, SetVal[i]));
        }
    }
    RememberSettings();
}

function RememberSettings()
{
    local int i;

    LastSetVal.Length = SetVal.Length;
    for (i = 0; i < SetVal.Length; i++)
        LastSetVal[i] = SetVal[i];
}

// Gap statistics for the summary: sampled every slow tick while the match runs
// (balancing on or off), with players on both teams.
function SampleGap()
{
    local float G;

    if (MatchStartTime <= 0.0 || Level.Game.bWaitingToStartMatch || Level.Game.bGameEnded)
        return;
    G = Gap();
    if (N0 == 0 || N1 == 0)
        return;
    GapSum += G;
    GapSamples++;
    if (G > GapMax)
        GapMax = G;
}

// One line at the end of the match, to compare matches played with different
// settings.
function LogMatchSummary()
{
    local GameReplicationInfo GRI;
    local string Caps, Avg;
    local int Secs;

    GRI = Level.Game.GameReplicationInfo;
    if (GRI != None && GRI.Teams[0] != None && GRI.Teams[1] != None)
        Caps = "Red " $ int(GRI.Teams[0].Score) $ " Blue " $ int(GRI.Teams[1].Score);
    else
        Caps = "unknown";
    if (GapSamples > 0)
        Avg = Fmt1(GapSum / GapSamples);
    else
        Avg = "n/a";
    // TimeSeconds runs at the game speed (UT2004: TimeDilation 1.1 x GameSpeed);
    // the match clock counts real seconds.
    Secs = int((Level.TimeSeconds - MatchStartTime) / FMax(Level.TimeDilation, 0.01));
    BuildRoster();
    Log("[TeamBalance] match summary: map " $ Left(string(Level), InStr(string(Level), "."))
        $ ", " $ (Secs / 60) $ ":" $ PadTwo(Secs - (Secs / 60) * 60)
        $ ", caps " $ Caps
        $ " | at end: " $ TeamSummary(true)
        $ " | average gap " $ Avg $ ", largest gap " $ Fmt1(GapMax)
        $ " | moves " $ MatchMoves $ ", swaps " $ MatchSwaps $ ", cancelled " $ MatchCancelled
        $ " | MuWeight=" $ FmtW(MuWeight) $ " EloWeight=" $ FmtW(EloWeight)
        $ " Tolerance=" $ Fmt2(TolPts) $ WinNote(TolPts) $ " TargetGap=" $ Fmt2(TargetPts) $ WinNote(TargetPts)
        $ " MoveMode=" $ MoveMode $ " SwapMode=" $ SwapMode $ " Active=" $ BalancingActive());
}

function LoadRatings()
{
    local int i, j, k, n, nBad, nDup, nBadNum, nUpper, nDefault, nShown;
    local string G;
    local float Mu, Sg, Rt;

    CacheGuid.Length   = 0;
    CacheElo.Length    = 0;
    CacheMu.Length     = 0;
    CacheSigma.Length  = 0;
    CacheRating.Length = 0;
    CacheSame.Length   = 0;

    n = RatingsClass.default.PlayerRatings.Length;
    for (i = 0; i < n; i++)
    {
        G  = RatingsClass.default.PlayerRatings[i].Guid;
        Mu = RatingsClass.default.PlayerRatings[i].Mu;
        Sg = RatingsClass.default.PlayerRatings[i].Sigma;
        Rt = RatingsClass.default.PlayerRatings[i].Rating;

        if (G != Locs(G))
            nUpper++;
        if (!IsGuid(G))
        {
            nBad++;
            if (nShown < 5)
            {
                Log("[TeamBalance] WARNING: ratings entry #" $ (i + 1) $ " has a bad GUID '" $ G
                    $ "' (needs 32 hex characters) - entry ignored. A malformed line usually shows up like this.");
                nShown++;
            }
            continue;
        }
        if (Sg <= 0.0 || Mu < 0.0 || Mu > 60.0 || Abs(Rt - (Mu - 3.0 * Sg)) > 0.5)
        {
            nBadNum++;
            if (nBadNum <= 5)
                Log("[TeamBalance] WARNING: ratings entry #" $ (i + 1) $ " (" $ G $ ") has odd numbers: Mu " $ Fmt2(Mu)
                    $ ", Sigma " $ Fmt2(Sg) $ ", Rating " $ Fmt2(Rt) $ " (Mu - 3 x Sigma = " $ Fmt2(Mu - 3.0 * Sg) $ "), Elo "
                    $ Fmt2(RatingsClass.default.PlayerRatings[i].Elo));
        }
        if (AtDefault(Mu, Sg))
            nDefault++;

        k = CacheGuid.Length;
        CacheGuid[k]   = Locs(G);
        CacheElo[k]    = RatingsClass.default.PlayerRatings[i].Elo;
        CacheMu[k]     = Mu;
        CacheSigma[k]  = Sg;
        CacheRating[k] = Rt;
    }

    // ---- nothing usable loaded ----
    if (CacheGuid.Length == 0)
    {
        RatingsInfo = "NO RATINGS LOADED (all players treated as unknown)";
        LogRatingsFailure();
        NumSpread = 0;
        UpdateGapLimits();
        return;
    }

    LastSig = -1;             // force a balance check with the real ratings
    // Before the match, the passes so far used the ratings before these: while
    // the teams show, they are balanced again at once (DisplayTick); else the
    // match-start pass checks them (not skipped as unchanged).
    if (bDisplay)
        DisplaySig = -1;
    else if (Level.Game.bWaitingToStartMatch)
        bPreMatchPass = false;
    Log("[TeamBalance] loaded " $ CacheGuid.Length $ " ratings"
        $ Eval(RatingsClass != class'TeamBalanceRatings', " from " $ RatingsFile(RatingsClass), ""));

    // duplicates (the first entry for a GUID wins)
    if (CacheGuid.Length <= 2000)
        for (i = 1; i < CacheGuid.Length; i++)
            for (j = 0; j < i; j++)
                if (CacheGuid[i] == CacheGuid[j]) { nDup++; break; }

    // one member's other GUIDs: same Mu, Sigma, Elo and Rating as an earlier entry
    for (i = 0; i < CacheGuid.Length; i++)
        CacheSame[i] = 0;
    if (CacheGuid.Length <= 2000)
        for (i = 1; i < CacheGuid.Length; i++)
            for (j = 0; j < i; j++)
                if (CacheMu[i] == CacheMu[j] && CacheSigma[i] == CacheSigma[j]
                    && CacheElo[i] == CacheElo[j] && CacheRating[i] == CacheRating[j])
                {
                    CacheSame[i] = 1;
                    break;
                }

    // optional integrity header written by Tools\GetPlayerRankings.ps1
    if (RatingsClass.default.FormatVersion == 0)
        Log("[TeamBalance] note: ratings file has no FormatVersion/ExpectedCount header lines (older script) - integrity check skipped");
    else
    {
        if (RatingsClass.default.FormatVersion > 1)
            Log("[TeamBalance] WARNING: ratings file format version " $ RatingsClass.default.FormatVersion
                $ " is newer than this mutator understands (1)");
        if (RatingsClass.default.ExpectedCount != n)
            Log("[TeamBalance] WARNING: ratings file says it has " $ RatingsClass.default.ExpectedCount
                $ " entries but the game read " $ n $ " - some lines were probably not understood (bad formatting?)");
    }

    if (nBad > 0)
        Log("[TeamBalance] WARNING: " $ nBad $ " ratings entries ignored because of a bad GUID");
    if (nDup > 0)
        Log("[TeamBalance] WARNING: " $ nDup $ " duplicate GUIDs in the ratings file (the first one is used)");
    if (nBadNum > 0)
        Log("[TeamBalance] WARNING: " $ nBadNum $ " entries have odd numbers (sigma <= 0, mu outside 0-60, or Rating not equal to Mu-3*Sigma)");
    if (nUpper > 0)
        Log("[TeamBalance] note: " $ nUpper $ " GUIDs were upper-case (handled automatically)");

    RatingsInfo = CacheGuid.Length $ " ratings (" $ (CacheGuid.Length - nDefault) $ " rated, " $ nDefault $ " at default)"
        $ ", generated " $ RatingsClass.default.GeneratedAt
        $ ", problems: " $ (nBad + nDup + nBadNum);
    Log("[TeamBalance] ratings summary: " $ RatingsInfo);
    NoteSpread();
    UpdateGapLimits();
}

//=============================================================================
// Gap limits: tolerance and target as win chances
//=============================================================================
// All stats logs replayed through the stats bot's rating code: the stronger
// team's win chance follows a logistic curve in the team gap, and its slope
// times the spread of the players' scores is about WinChanceSlope for any
// weighting of Mu and Elo (within a few percent for Elo weights of 0.15 to
// 0.5 x Mu, and Elo only; Mu only would get limits about 30% too tight). So a
// win chance can be turned into score points from the ratings alone, and the
// limits keep their meaning when the weights or the ratings change.

// The spread of the rated players' Mu and Elo. Each member once (CacheSame),
// players without an Elo left out (not rated in CTF), each weighted by
// 1/sigma^2, about the number of rated matches: regulars count most, as they
// do on the server.
function NoteSpread()
{
    local int i;
    local float W, SW, MM, ME, Dm, De;

    NumSpread = 0;
    VarMu     = 0.0;
    VarElo    = 0.0;
    CovMuElo  = 0.0;
    for (i = 0; i < CacheGuid.Length; i++)
    {
        if (CacheSame[i] != 0 || CacheElo[i] <= 0.0 || CacheSigma[i] <= 0.0)
            continue;
        W = 1.0 / (CacheSigma[i] * CacheSigma[i]);
        SW += W;
        MM += W * CacheMu[i];
        ME += W * CacheElo[i];
        NumSpread++;
    }
    if (NumSpread < MinSpreadPlayers)
    {
        NumSpread = 0;
        return;
    }
    MM /= SW;
    ME /= SW;
    for (i = 0; i < CacheGuid.Length; i++)
    {
        if (CacheSame[i] != 0 || CacheElo[i] <= 0.0 || CacheSigma[i] <= 0.0)
            continue;
        W  = 1.0 / (CacheSigma[i] * CacheSigma[i]);
        Dm = CacheMu[i] - MM;
        De = CacheElo[i] - ME;
        VarMu    += W * Dm * Dm;
        VarElo   += W * De * De;
        CovMuElo += W * Dm * De;
    }
    VarMu    /= SW;
    VarElo   /= SW;
    CovMuElo /= SW;
}

// Spread (standard deviation) of A x Mu + B x Elo over the rated players;
// 0 = not known.
function float ScoreSpread(float A, float B)
{
    if (NumSpread == 0)
        return 0.0;
    return Sqrt(FMax(A * A * VarMu + B * B * VarElo + 2.0 * A * B * CovMuElo, 0.0));
}

// The team gap at which the stronger team wins P percent of matches, for
// scores with spread S.
static function float WinChancePoints(float P, float S)
{
    P = FClamp(P, 50.0, 99.0) / 100.0;
    return Loge(P / (1.0 - P)) * S / WinChanceSlope;
}

// ...and the other way round: the stronger team's win chance (%) at gap G.
static function float GapWinChance(float G, float S)
{
    if (S <= 0.0)
        return 0.0;
    return 100.0 / (1.0 + Exp(-G * WinChanceSlope / S));
}

// " (60%)": the win chance at gap G, or "" while no spread is known.
function string WinNote(float G)
{
    local float S;
    local int P;

    S = ScoreSpread(MuWeight, EloWeight);
    if (S <= 0.0)
        return "";
    P = Round(GapWinChance(G, S));    // an int, or it prints as "60.00"
    return " (" $ P $ "%)";
}

// Tolerance, target and SpreadMargin in score points, after each ratings load
// and settings check. ToleranceMode 0 (win chance): from the spread of the
// scores; SpreadMargin, in points at RefMuWeight/RefEloWeight, is scaled the same
// way. ExtraPlayerPoints, in points at DefMuWeight/DefEloWeight, too.
// ToleranceMode 1, or too few rated players: the fixed points.
function UpdateGapLimits()
{
    local float S, R, D;
    local string L;

    S = ScoreSpread(MuWeight, EloWeight);
    R = ScoreSpread(RefMuWeight, RefEloWeight);
    D = ScoreSpread(DefMuWeight, DefEloWeight);
    if (ToleranceMode == 0 && S > 0.0 && R > 0.0 && D > 0.0)
    {
        TolPts    = WinChancePoints(ToleranceWinChance, S);
        TargetPts = FMin(WinChancePoints(TargetWinChance, S), TolPts);
        SpreadPts = SpreadMargin * S / R;
        ExtraPts  = ExtraPlayerPoints * S / D;
        L = "win chance";
    }
    else
    {
        TolPts    = Tolerance;
        TargetPts = TargetGap;
        SpreadPts = SpreadMargin;
        ExtraPts  = ExtraPlayerPoints;
        if (ToleranceMode == 0)
            L = "fixed points: win chance needs " $ MinSpreadPlayers $ " rated players in the ratings";
        else
            L = "fixed points";
    }
    L = "tolerance " $ Fmt1(TolPts) $ WinNote(TolPts) $ ", target " $ Fmt1(TargetPts) $ WinNote(TargetPts)
      $ ", spread moves " $ Fmt1(SpreadPts) $ Eval(bUnevenTotals, ", extra player " $ Fmt1(ExtraPts), "")
      $ " (" $ L $ ")";
    if (S > 0.0)
        L = L $ " | score spread " $ Fmt1(S) $ " over " $ NumSpread $ " rated players";
    if (L == LastGapLimits)
        return;
    LastGapLimits = L;
    Log("[TeamBalance] gap limits: " $ L);
}

// ---- ratings per game type --------------------------------------------------
// Each game type can have its own ratings file: TeamBalanceRatings.ini for CTF
// (and any other team game), TeamBalanceRatings_BR.ini for Bombing Run,
// TeamBalanceRatings_TAM.ini for Team Arena Master. The game's class decides,
// so InstaGib or UTComp versions count as the game they are. A game type's own
// file is used once MinSpreadPlayers of its players have more than a few
// games (IsSettled); until then that game is balanced with the CTF ratings,
// as before 1.3.0. A new game type's file has only a few such players,
// the rest with one or two games at most, on another scale than CTF:
// balancing with it would be close to random.
function ChooseRatings()
{
    local class<TeamBalanceRatingsBase> RC;
    local int n;

    RatingsClass = class'TeamBalanceRatings';
    GameSuffix = GameRatingsSuffix();
    if (GameSuffix == "")
        return;
    RC = GameRatingsClass();
    n = CountRated(RC);
    if (n >= MinSpreadPlayers)
        RatingsClass = RC;
    Log("[TeamBalance] " $ Level.Game.GameName $ ": " $ RatingsFile(RC) $ " has " $ n $ " players with more than a few games"
        $ Eval(n >= MinSpreadPlayers, " - using it", " (needs " $ MinSpreadPlayers $ ") - using the CTF ratings"));
}

function string GameRatingsSuffix()
{
    if (Level.Game.IsA('xBombingRun'))
        return "_BR";
    if (Level.Game.IsA('ReTAM'))
        return "_TAM";
    return "";
}

function class<TeamBalanceRatingsBase> GameRatingsClass()
{
    if (GameSuffix == "_BR")
        return class'TeamBalanceRatings_BR';
    if (GameSuffix == "_TAM")
        return class'TeamBalanceRatings_TAM';
    return class'TeamBalanceRatings';
}

static function string RatingsFile(class<TeamBalanceRatingsBase> RC)
{
    return string(RC.Name) $ ".ini";
}

// Rated players for choosing a file: an Elo, and a sigma under SettledSigma
// (more than a few games; the stats bot's OpenSkill starts at 8.33).
static function bool IsSettled(float Elo, float Sigma)
{
    return Elo > 0.0 && Sigma > 0.0 && Sigma < SettledSigma;
}

static function int CountRated(class<TeamBalanceRatingsBase> RC)
{
    local int i;
    local array<string> G;
    local array<float> E, M, S, R;

    for (i = 0; i < RC.default.PlayerRatings.Length; i++)
    {
        G[i] = RC.default.PlayerRatings[i].Guid;
        E[i] = RC.default.PlayerRatings[i].Elo;
        M[i] = RC.default.PlayerRatings[i].Mu;
        S[i] = RC.default.PlayerRatings[i].Sigma;
        R[i] = RC.default.PlayerRatings[i].Rating;
    }
    return CountSettled(G, E, M, S, R);
}

// Settled players (IsSettled) among these entries, each member once: a
// member's other GUIDs have the same Elo, Mu, Sigma and Rating as their first
// (as LoadRatings tells them apart: CacheSame), and bad GUIDs are left out.
static function int CountSettled(out array<string> G, out array<float> E, out array<float> M,
    out array<float> S, out array<float> R)
{
    local int i, j, n;
    local array<int> Seen;    // the settled entries counted so far

    for (i = 0; i < G.Length; i++)
    {
        if (!IsGuid(G[i]) || !IsSettled(E[i], S[i]))
            continue;
        for (j = 0; j < Seen.Length; j++)
            if (E[Seen[j]] == E[i] && M[Seen[j]] == M[i] && S[Seen[j]] == S[i] && R[Seen[j]] == R[i])
                break;
        if (j < Seen.Length)
            continue;
        Seen[Seen.Length] = i;
        n++;
    }
    return n;
}

// ---- live ratings -----------------------------------------------------------
// The engine reads the ratings files only when the server starts. With
// LiveRatingsURL set, the newest ratings are downloaded at each map start
// (TeamBalanceHttp) and, if they look complete, used for that map. If the
// download fails or looks wrong, the ratings already loaded are kept.
// LiveRatingsURL is the CTF file's address; in Bombing Run or TAM the game
// type's file comes first (GameLiveURL), and the CTF file after it when the
// game type's file can't be used.
function StartLiveRatings()
{
    if (LiveFetch != None)
        return;
    if (GameLiveURL() != "")
    {
        LiveStage = 1;
        StartLiveFetch(GameLiveURL());
    }
    else if (LiveRatingsURL != "")
    {
        LiveStage = 0;
        StartLiveFetch(LiveRatingsURL);
    }
}

// This game type's live ratings address: its own setting (LiveRatingsURL_BR,
// _TAM), or else LiveRatingsURL's folder and name with the suffix
// (".../TeamBalanceRatings.ini" -> ".../TeamBalanceRatings_BR.ini").
// "" in CTF and other games, or with no address at all.
function string GameLiveURL()
{
    if (GameSuffix == "_BR" && LiveRatingsURL_BR != "")
        return LiveRatingsURL_BR;
    if (GameSuffix == "_TAM" && LiveRatingsURL_TAM != "")
        return LiveRatingsURL_TAM;
    if (GameSuffix == "" || LiveRatingsURL == "")
        return "";
    return SuffixedURL(LiveRatingsURL, GameSuffix);
}

static function bool IsLiveURLSetting(string N)
{
    return Left(N, 14) == "LiveRatingsURL" || N == "LiveNamesURL";
}

// A game type's address that can't be used goes on to the CTF file's, as a
// failed download of it does (LiveRatingsDone), unless the server's own file
// for the game type is in use.
function StartLiveFetch(string URL)
{
    local bool bCTF;

    LiveFetch = Spawn(class'TeamBalanceHttp');
    if (LiveFetch == None)
        return;
    if (LiveFetch.Start(Self, URL))
        return;
    LiveFetch.Destroy();
    LiveFetch = None;
    bCTF = LiveStage == 1 && RatingsClass != GameRatingsClass() && LiveRatingsURL != "";
    Log("[TeamBalance] live ratings: " $ LiveURLName() $ " must look like http://host/path/file.ini"
        $ " (https is not possible in UT2004) - " $ Eval(bCTF, "the CTF file's address instead",
        "using the ratings already loaded"));
    if (bCTF)
    {
        LiveStage = 0;
        StartLiveFetch(LiveRatingsURL);
    }
}

// The setting whose address is being downloaded (for the log: never the address).
function string LiveURLName()
{
    if (LiveStage == 0)
        return "LiveRatingsURL";
    if (GameSuffix == "_BR" && LiveRatingsURL_BR != "")
        return "LiveRatingsURL_BR";
    if (GameSuffix == "_TAM" && LiveRatingsURL_TAM != "")
        return "LiveRatingsURL_TAM";
    return "LiveRatingsURL with " $ GameSuffix;
}

// "http://host/x/TeamBalanceRatings.ini" + "_BR" -> "http://host/x/TeamBalanceRatings_BR.ini";
// a query or anchor after the name stays after it ("...Ratings_BR.ini?v=2");
// an address that doesn't end in .ini gets the suffix at the end (before
// a query).
static function string SuffixedURL(string URL, string Suffix)
{
    local int i;
    local string Tail;

    i = InStr(URL, "?");
    if (InStr(URL, "#") >= 0 && (i < 0 || InStr(URL, "#") < i))
        i = InStr(URL, "#");
    if (i >= 0)
    {
        Tail = Mid(URL, i);
        URL = Left(URL, i);
    }
    if (Right(Locs(URL), 4) == ".ini")
        return Left(URL, Len(URL) - 4) $ Suffix $ Right(URL, 4) $ Tail;
    return URL $ Suffix $ Tail;
}

// Called by TeamBalanceHttp when the download has finished (Reason "" = OK).
function LiveRatingsDone(TeamBalanceHttp H, string Reason)
{
    local int i, n, nRated;
    local class<TeamBalanceRatingsBase> RC;
    local bool bThin;

    LiveFetch = None;
    if (LiveStage == 1)
        RC = GameRatingsClass();
    else
        RC = class'TeamBalanceRatings';
    n = H.Guids.Length;
    if (Reason == "" && n == 0)
        Reason = "the file had no ratings in it";
    if (Reason == "" && H.ExpectedCount > 0 && H.ExpectedCount != n)
        Reason = "incomplete: " $ n $ " of " $ H.ExpectedCount $ " entries";
    // Same idea as the upload script's check: a sudden big drop is more
    // likely a broken file than real data (against this file's last copy).
    if (Reason == "" && RC.default.PlayerRatings.Length >= 50 && n < RC.default.PlayerRatings.Length * 0.8)
        Reason = "only " $ n $ " entries against " $ RC.default.PlayerRatings.Length $ " before";
    if (Reason == "" && LiveStage == 1)
    {
        nRated = CountSettled(H.Guids, H.Elos, H.Mus, H.Sigmas, H.Ratings);
        bThin = (nRated < MinSpreadPlayers);
        if (bThin)
            Reason = nRated $ " players with more than a few games (needs " $ MinSpreadPlayers $ ")";
    }
    if (Reason != "")
    {
        // A failed download keeps what is loaded: the CTF ratings, or this
        // game type's from the server's own file.
        if (LiveStage == 0 || (!bThin && RatingsClass == RC))
        {
            Log("[TeamBalance] live ratings NOT used (" $ Reason $ ") - keeping the "
                $ CacheGuid.Length $ " ratings already loaded");
            return;
        }
        // This game type's file can't be used: the CTF ratings instead, the
        // newest if they download (the server's copy until then).
        Log("[TeamBalance] live ratings: " $ RatingsFile(RC) $ " NOT used (" $ Reason $ ") - the CTF ratings instead");
        if (RatingsClass != class'TeamBalanceRatings')
        {
            RatingsClass = class'TeamBalanceRatings';
            LoadRatings();
        }
        LiveStage = 0;
        if (LiveRatingsURL != "")
            StartLiveFetch(LiveRatingsURL);
        return;
    }

    // Put them where the ini file's ratings live and load them the same way,
    // with the same checks and log lines. Not saved to disk.
    RC.default.PlayerRatings.Length = n;
    for (i = 0; i < n; i++)
    {
        RC.default.PlayerRatings[i].Guid   = H.Guids[i];
        RC.default.PlayerRatings[i].Elo    = H.Elos[i];
        RC.default.PlayerRatings[i].Mu     = H.Mus[i];
        RC.default.PlayerRatings[i].Sigma  = H.Sigmas[i];
        RC.default.PlayerRatings[i].Rating = H.Ratings[i];
    }
    RC.default.FormatVersion = H.FormatVersion;
    RC.default.GeneratedAt   = H.GeneratedAt;
    RC.default.ExpectedCount = H.ExpectedCount;
    Log("[TeamBalance] live ratings downloaded: " $ n $ " entries"
        $ Eval(RC != class'TeamBalanceRatings', " (" $ RatingsFile(RC) $ ")", "") $ ", generated " $ H.GeneratedAt);
    RatingsClass = RC;
    LoadRatings();
}

// Called when the ratings file gave no usable entries. The engine reads an
// ini file once per server process, so there is no point retrying.
function LogRatingsFailure()
{
    Log("[TeamBalance] ERROR: no ratings could be read. All players will be rated as unknown (default).");
    Log("[TeamBalance] A missing file and an empty/unreadable file look the same to the game. Check, in this order:");
    Log("[TeamBalance]   1) " $ RatingsFile(RatingsClass) $ " exists, is named exactly that, and is in the same System folder as MutTeamBalance.ini");
    Log("[TeamBalance]   2) the first line is exactly [TeamBalance." $ RatingsClass.Name $ "]");
    Log("[TeamBalance]   3) the file has no hidden BOM and is plain ASCII with Windows (CRLF) line endings");
    Log("[TeamBalance]   4) every line looks like PlayerRatings=(Guid=\"32 hex\",Elo=0.0,Mu=25.0,Sigma=8.333,Rating=0.0)");
    Log("[TeamBalance]   5) the server was fully stopped and started after the file was uploaded");
}

static function bool IsGuid(string S)
{
    local int i;

    if (Len(S) != 32)
        return false;
    S = Locs(S);
    for (i = 0; i < 32; i++)
        if (InStr("0123456789abcdef", Mid(S, i, 1)) < 0)
            return false;
    return true;
}

// ---- name protection ---------------------------------------------------------
// Players take other players' names, for fun or worse; the stats bot then
// counts that name for their GUID too (its GUID checks link GUIDs by name, and
// a profile shows the last name used). With bNameProtection, a player who uses
// a registered player's name (TeamBalanceNames: every name of a member with
// each of their GUIDs, from the stats bot) with a GUID that isn't listed for
// it is renamed "Player" + their player ID within a tick, and told why,
// each time they take such a name. The game already refuses a name someone
// online is using, so this covers names whose owner is away. A name listed
// for NoOwnerGuid is reserved: nobody else keeps it, and the player is told
// so. Names compare by their letters and digits (NameKey). The joining name
// is in the stats log once (the game writes it before the GUID is known); the
// rename follows it.
// The names come from the server's TeamBalanceNames.ini, then from the
// download at each map start (LiveNamesURL, or TeamBalanceNames.ini next to
// LiveRatingsURL); a failed download keeps what is loaded.

// The names in TeamBalanceNames' defaults (the ini file, or a download put
// there) into ProtKey, ProtGuid and ProtShown.
function LoadNames(string From)
{
    local int i, nBad, nReserved;
    local string N, G, K;

    ProtKey.Length   = 0;
    ProtGuid.Length  = 0;
    ProtShown.Length = 0;
    for (i = 0; i < class'TeamBalanceNames'.default.NameOwner.Length; i++)
    {
        N = Unescape(class'TeamBalanceNames'.default.NameOwner[i].PlayerName);
        G = Locs(class'TeamBalanceNames'.default.NameOwner[i].Guid);
        K = NameKey(N);
        if (!IsGuid(G) || Len(K) < 3 || IsDefaultName(K))
        {
            nBad++;
            continue;
        }
        ProtKey[ProtKey.Length]     = K;
        ProtGuid[ProtGuid.Length]   = G;
        ProtShown[ProtShown.Length] = N;
        if (G == NoOwnerGuid)
            nReserved++;
    }
    for (i = 0; i < NameSeen.Length; i++)
        NameSeen[i] = "";    // everyone is checked again against these names
    if (class'TeamBalanceNames'.default.NameOwner.Length == 0)
    {
        Log("[TeamBalance] names: none in " $ From
            $ Eval(bNameProtection && NamesURL() != "", " - name protection waits for the download", " - name protection has nothing to do"));
        return;
    }
    if (class'TeamBalanceNames'.default.FormatVersion > 1)
        Log("[TeamBalance] WARNING: names file format version " $ class'TeamBalanceNames'.default.FormatVersion
            $ " is newer than this mutator understands (1)");
    if (class'TeamBalanceNames'.default.ExpectedCount > 0
        && class'TeamBalanceNames'.default.ExpectedCount != class'TeamBalanceNames'.default.NameOwner.Length)
        Log("[TeamBalance] WARNING: names file has " $ class'TeamBalanceNames'.default.NameOwner.Length $ " of "
            $ class'TeamBalanceNames'.default.ExpectedCount $ " entries - partly read? (plain ASCII, CRLF, no BOM)");
    Log("[TeamBalance] names: " $ ProtKey.Length $ " name/GUID pairs"
        $ Eval(nReserved > 0, " (" $ nReserved $ " reserved)", "") $ " from " $ From
        $ Eval(class'TeamBalanceNames'.default.GeneratedAt != "", ", generated " $ class'TeamBalanceNames'.default.GeneratedAt, "")
        $ Eval(nBad > 0, " (" $ nBad $ " lines ignored: a bad GUID, or under 3 letters or digits in the name)", "")
        $ Eval(bNameProtection, "", " - bNameProtection is off"));
}

// The names download, at each map start (as the live ratings).
function StartLiveNames()
{
    local string URL;

    if (!bNameProtection || NamesFetch != None)
        return;
    URL = NamesURL();
    if (URL == "")
        return;
    NamesFetch = Spawn(class'TeamBalanceHttp');
    if (NamesFetch == None)
        return;
    if (NamesFetch.StartNames(Self, URL))
        return;
    NamesFetch.Destroy();
    NamesFetch = None;
    Log("[TeamBalance] live names: " $ Eval(LiveNamesURL != "", "LiveNamesURL", "LiveRatingsURL")
        $ " must look like http://host/path/file.ini - keeping the names already loaded");
}

// LiveNamesURL, or else TeamBalanceNames.ini in LiveRatingsURL's folder; "" = none.
function string NamesURL()
{
    if (LiveNamesURL != "")
        return LiveNamesURL;
    if (LiveRatingsURL == "")
        return "";
    return SiblingURL(LiveRatingsURL, "TeamBalanceNames.ini");
}

// "http://host/x/TeamBalanceRatings.ini?k=1" + "TeamBalanceNames.ini" ->
// "http://host/x/TeamBalanceNames.ini?k=1" (a query or anchor stays).
static function string SiblingURL(string URL, string File)
{
    local int i;
    local string Tail;

    i = InStr(URL, "?");
    if (InStr(URL, "#") >= 0 && (i < 0 || InStr(URL, "#") < i))
        i = InStr(URL, "#");
    if (i >= 0)
    {
        Tail = Mid(URL, i);
        URL = Left(URL, i);
    }
    for (i = Len(URL) - 1; i >= 0; i--)
        if (Mid(URL, i, 1) == "/")
            break;
    if (i < 7)    // only the slashes of "http://": no path
        return URL $ "/" $ File $ Tail;
    return Left(URL, i + 1) $ File $ Tail;
}

// Called by TeamBalanceHttp when the names download has finished (Reason "" = OK).
function LiveNamesDone(TeamBalanceHttp H, string Reason)
{
    local int i, n, nBefore;

    NamesFetch = None;
    n = H.OwnerGuids.Length;
    nBefore = class'TeamBalanceNames'.default.NameOwner.Length;
    if (Reason == "" && n == 0)
        Reason = "the file had no names in it";
    if (Reason == "" && H.ExpectedCount > 0 && H.ExpectedCount != n)
        Reason = "incomplete: " $ n $ " of " $ H.ExpectedCount $ " entries";
    if (Reason == "" && nBefore >= 50 && n < nBefore * 0.8)
        Reason = "only " $ n $ " entries against " $ nBefore $ " before";
    if (Reason != "")
    {
        Log("[TeamBalance] live names NOT used (" $ Reason $ ") - keeping the "
            $ ProtKey.Length $ " name/GUID pairs already loaded");
        return;
    }
    class'TeamBalanceNames'.default.NameOwner.Length = n;
    for (i = 0; i < n; i++)
    {
        class'TeamBalanceNames'.default.NameOwner[i].PlayerName = H.OwnerNames[i];
        class'TeamBalanceNames'.default.NameOwner[i].Guid       = H.OwnerGuids[i];
    }
    class'TeamBalanceNames'.default.FormatVersion = H.FormatVersion;
    class'TeamBalanceNames'.default.GeneratedAt   = H.GeneratedAt;
    class'TeamBalanceNames'.default.ExpectedCount = H.ExpectedCount;
    class'TeamBalanceNames'.default.LoadedFrom    = "an earlier map's download";
    LoadNames("the download");
}

// Each tick: a player who arrived or changed their name is checked, and a
// warning held back since they arrived goes out.
function WatchNames()
{
    local Controller C;
    local PlayerController PC;
    local int i;

    if (!bNameProtection || ProtKey.Length == 0)
        return;
    for (i = NameCtrl.Length - 1; i >= 0; i--)
        if (NameCtrl[i] == None || NameCtrl[i].PlayerReplicationInfo == None)
        {
            NameCtrl.Remove(i, 1);
            NameSeen.Remove(i, 1);
            NameSince.Remove(i, 1);
            NameWarn.Remove(i, 1);
        }
    for (C = Level.ControllerList; C != None; C = C.NextController)
    {
        PC = PlayerController(C);
        if (PC == None || PC.PlayerReplicationInfo == None || PC.IsA('MessagingSpectator'))
            continue;
        for (i = 0; i < NameCtrl.Length; i++)
            if (NameCtrl[i] == PC)
                break;
        if (i == NameCtrl.Length)
        {
            NameCtrl[i]  = PC;
            NameSeen[i]  = "";
            NameSince[i] = Level.TimeSeconds;
            NameWarn[i]  = "";
        }
        if (NameWarn[i] != "" && Level.TimeSeconds - NameSince[i] >= RankOnJoinDelay)
        {
            WarnName(PC, NameWarn[i]);
            NameWarn[i] = "";
        }
        if (NameSeen[i] == PC.PlayerReplicationInfo.PlayerName)
            continue;
        CheckName(i);
        NameSeen[i] = PC.PlayerReplicationInfo.PlayerName;    // after a rename: the new name
    }
}

// A registered player's name with a GUID not listed for it: renamed
// "Player" + the player ID at once, and told why (RankOnJoinDelay after they
// arrived at the earliest: a client that has just joined shows no messages).
function CheckName(int i)
{
    local PlayerController PC;
    local PlayerReplicationInfo PRI;
    local string Hash, Old, Whose;
    local int Hit;

    PC = NameCtrl[i];
    PRI = PC.PlayerReplicationInfo;
    Hash = Locs(PC.GetPlayerIDHash());
    Hit = NameTakenFrom(PRI.PlayerName, Hash);
    if (Hit < 0)
        return;
    Old = PRI.PlayerName;
    Whose = Eval(IsReservedName(Old), "a reserved name", ProtShown[Hit] $ "'s name");
    Level.Game.ChangeName(PC, "Player" $ PRI.PlayerID, true);
    if (PRI.PlayerName == Old)    // someone already has that name
        Level.Game.ChangeName(PC, "Player_" $ PRI.PlayerID, true);
    if (PRI.PlayerName == Old)
    {
        Log("[TeamBalance] name protection: " $ Old $ " (GUID " $ Hash $ ") is " $ Whose
            $ " - could not rename them");
        return;
    }
    Log("[TeamBalance] name protection: " $ Old $ " (GUID " $ Hash $ ") is " $ Whose
        $ Eval(IsReservedName(Old), "", ", not this GUID's") $ " - renamed to " $ PRI.PlayerName);
    if (Level.TimeSeconds - NameSince[i] < RankOnJoinDelay)
        NameWarn[i] = Old;    // WatchNames sends it
    else
        WarnName(PC, Old);
}

// The private warning, with the name they have now.
function WarnName(PlayerController PC, string Old)
{
    if (IsReservedName(Old))
        Tell(PC, Old $ " is a reserved name.",
            Chr(10) $ "You play as " $ PC.PlayerReplicationInfo.PlayerName $ " now. Please use your own name.");
    else
        Tell(PC, Old $ " is a registered player's name.",
            Chr(10) $ "You play as " $ PC.PlayerReplicationInfo.PlayerName $ " now. Please use your own name."
            $ Chr(10) $ "Is it yours? Ask an admin to link this CD key.");
}

// Whether name N is reserved: listed for NoOwnerGuid (and maybe some GUIDs).
function bool IsReservedName(string N)
{
    local string K;
    local int i;

    K = NameKey(N);
    for (i = 0; i < ProtKey.Length; i++)
        if (ProtKey[i] == K && ProtGuid[i] == NoOwnerGuid)
            return true;
    return false;
}

// The entry (ProtKey index) whose name N is, when GUID Hash isn't listed for
// that name; -1 when the name is theirs or nobody's.
function int NameTakenFrom(string N, string Hash)
{
    local string K;
    local int i, Hit;

    K = NameKey(N);
    if (Len(K) < 3)
        return -1;
    Hit = -1;
    for (i = 0; i < ProtKey.Length; i++)
        if (ProtKey[i] == K)
        {
            if (ProtGuid[i] == Hash)
                return -1;    // their own name
            Hit = i;
        }
    return Hit;
}

// A name as name protection compares it: its letters and digits, lower case,
// accents dropped ("Hawk_[X]" -> "hawkx", an accented e counts as e).
static function string NameKey(string S)
{
    local int i, c;
    local string K, Ch;

    for (i = 0; i < Len(S); i++)
    {
        c = Asc(Mid(S, i, 1));
        if (c >= 65 && c <= 90)
            K = K $ Chr(c + 32);
        else if ((c >= 97 && c <= 122) || (c >= 48 && c <= 57))
            K = K $ Chr(c);
        else if (c >= 192 && c <= 255)    // Latin-1 letters (- = not a letter)
        {
            Ch = Mid("aaaaaaaceeeeiiiidnooooo-ouuuuytsaaaaaaaceeeeiiiidnooooo-ouuuuyty", c - 192, 1);
            if (Ch != "-")
                K = K $ Ch;
        }
        else if (c > 255)
            K = K $ Locs(Mid(S, i, 1));
    }
    return K;
}

// The game's own names for a player without one ("Player", "Player12").
static function bool IsDefaultName(string K)
{
    local int i;

    if (Left(K, 6) != "player")
        return false;
    for (i = 6; i < Len(K); i++)
        if (InStr("0123456789", Mid(K, i, 1)) < 0)
            return false;
    return true;
}

// The names file's escapes: % and 4 hex digits is that character
// ("Hawk%00bb[X]"). Anything else is kept as it is.
static function string Unescape(string S)
{
    local int i, v;
    local string R;

    i = InStr(S, "%");
    while (i >= 0)
    {
        if (HexValue(Mid(S, i + 1, 4), v))
        {
            R = R $ Left(S, i) $ Chr(v);
            S = Mid(S, i + 5);
        }
        else
        {
            R = R $ Left(S, i + 1);
            S = Mid(S, i + 1);
        }
        i = InStr(S, "%");
    }
    return R $ S;
}

// Exactly 4 hex digits.
static function bool HexValue(string H, out int V)
{
    local int i, d;

    V = 0;
    if (Len(H) != 4)
        return false;
    H = Locs(H);
    for (i = 0; i < 4; i++)
    {
        d = InStr("0123456789abcdef", Mid(H, i, 1));
        if (d < 0)
            return false;
        V = V * 16 + d;
    }
    return V > 0;
}

// How many of the players currently connected have a real rating?
function LogRatingCoverage()
{
    local int i, nUnknown;
    local float Elo, Mu, Sg, Rt;

    for (i = 0; i < GCtrl.Length; i++)
        if (!LookupRating(Locs(PlayerController(GCtrl[i]).GetPlayerIDHash()), Elo, Mu, Sg, Rt))
            nUnknown++;
    Log("[TeamBalance] ratings coverage: " $ (GCtrl.Length - nUnknown) $ " of " $ GCtrl.Length
        $ " players have ratings; " $ nUnknown $ " treated as unknown");
}

// Admin-only in-game status line.
function ShowStatus(PlayerController PC)
{
    local string S;

    if (PC.PlayerReplicationInfo == None || !PC.PlayerReplicationInfo.bAdmin)
    {
        Tell(PC, Cmd("!balance status") $ " is for admins only.");
        return;
    }
    // One short line each: state, then settings, ratings and votes
    S = Chr(10) $ "Score " $ ScoreFormula() $ " | Tolerance " $ Fmt1(TolPts) $ WinNote(TolPts)
      $ Chr(10) $ "Ratings: " $ RatingsInfo $ ".";
    if (bNoMidMatchChanges)
        S = S $ Chr(10) $ "Mid-match: no team changes at all.";
    else if (!bMidMatchBalance && bJoinSwaps && bLeaveRebalance)
        S = S $ Chr(10) $ "Mid-match: team sizes 2 or more apart are fixed. Joins and leaves are checked.";
    else if (!bMidMatchBalance && bLeaveRebalance)
        S = S $ Chr(10) $ "Mid-match: team sizes 2 or more apart are fixed. Leaves are checked.";
    else if (!bMidMatchBalance && bJoinSwaps)
        S = S $ Chr(10) $ "Mid-match: team sizes 2 or more apart are fixed, and a joiner may be swapped.";
    else if (!bMidMatchBalance)
        S = S $ Chr(10) $ "Mid-match: only team sizes 2 or more apart are fixed.";
    if (IdleSeconds > 0)
        S = S $ Chr(10) $ "Idle players: moved to spectators after " $ Max(IdleSeconds, MinIdleSeconds) $ " seconds.";
    if (bAllowVoteOff)
    {
        BuildRoster();
        S = S $ Chr(10) $ VoteText();
    }
    if (BalancingActive())
        Tell(PC, "Team Balance v" $ Version $ ". Balancing is ON.", S);
    else
        Tell(PC, "Team Balance v" $ Version $ ". Balancing is OFF (" $ InactiveReason() $ ").", S);
}

//=============================================================================
// Active / tournament mode
//=============================================================================
function bool PasswordSet()
{
    return (Level.Game.AccessControl != None && Level.Game.AccessControl.RequiresPassword());
}

function bool BalancingActive()
{
    if (!bEnabled) return false;
    if (bTournamentMode) return false;
    if (bAutoTournamentOnPassword && PasswordSet()) return false;
    if (bVotedOff) return false;
    return true;
}

function string InactiveReason()
{
    if (!bEnabled) return "switched off";
    if (bTournamentMode) return "tournament mode";
    if (bAutoTournamentOnPassword && PasswordSet()) return "tournament mode, a server password is set";
    if (bVotedOff) return "voted off by the players for this map";
    return "";
}

// The match runs and bNoMidMatchChanges is on: the balancer changes no teams
// (RunBalance, ProcessDeferred, RefuseSwitch) and announces no checks
// (NoticeCheckDue). UTComp's warmup comes before the match, so it balances
// then as usual.
function bool ChangesFrozen()
{
    return bNoMidMatchChanges && !Level.Game.bWaitingToStartMatch && !(bWarmupOn && !bWarmupReset);
}

// Off for a reason the players' vote can't change (admin, tournament mode).
function bool OffByAdmin()
{
    return !bEnabled || bTournamentMode || (bAutoTournamentOnPassword && PasswordSet());
}

//=============================================================================
// Main loop
//=============================================================================
function Timer()
{
    if (Level.bLevelChange && Level.NextURL == "")
        TravelFailed();   // a map change failed: the game goes on, kills too
    if (TravelFailedAt > 0.0 && Level.TimeSeconds >= TravelFailedAt + TravelNoteDelay)
        TellTravelFailed();
    // UTComp's warmup, as soon as the match (its warmup) has started: SlowTimer's
    // start step can come up to SlowInterval later, and the checks that leave
    // the warmup alone (RefuseSwitch, ChangesFrozen, IdleChecksNow) run before.
    if (!bWarmupOn && !bWarmupReset && MatchStartTime <= 0.0 && !Level.Game.bWaitingToStartMatch)
        bWarmupOn = UTCompWarmup();
    ProcessDeferred();    // cheap; runs every tick so queued moves happen right at death
    ProcessRespawns();    // players taken out a moment ago
    ProcessNotices();
    WatchIdle();          // before WatchTeams, which sees an idle player's leave this tick
    WatchSpectators();
    WatchTeams();         // own switches: before any balancing this tick
    WatchNames();
    DisplayTick();
    TimelineTick();
    RefreshLinks();
    PollPins();
    HintSpecView();

    if (Level.TimeSeconds - LastSlowTick >= SlowInterval)
    {
        LastSlowTick = Level.TimeSeconds;
        SlowTimer();
    }
    if (PreStartDue())
    {
        bPreStartDone = true;
        if (BalancingActive() && bBalanceOnMatchStart)
        {
            RunBalance(false, None, true);
            NotePreMatchPass();
            LastRecheck = Level.TimeSeconds;
        }
    }
    FlushTells();         // private notices last, after any public announcement
}

// The last PreStartCountDown seconds of the countdown before the match: the
// teams are as complete as they get before the start, and nobody has spawned
// yet (the game spawns everyone at the start), so switches are instant and
// quiet. The pre-start pass balances to TargetGap and mixes up recent
// line-ups (MixTeams); the match-start pass after it then usually finds the
// teams even and only deals with players who arrived since.
function bool PreStartDue()
{
    local DeathMatch DM;

    if (bPreStartDone || !Level.Game.bWaitingToStartMatch)
        return false;
    DM = DeathMatch(Level.Game);
    // bWaitForNetPlayers: everyone left, so the countdown stopped; it starts
    // again from the top when someone joins.
    return DM != None && DM.bStartedCountDown && !DM.bWaitForNetPlayers
        && DM.CountDown <= PreStartCountDown;
}

//=============================================================================
// Team display before the match (TeamDisplaySeconds, bSwitchRequests)
//   The countdown is held from the map start: while the game's
//   bReviewingJumpSpots is set, it takes no countdown step, and the waiting
//   screen says "You are NOT READY. Press Fire!" / "You are READY". When the
//   game would start counting down (enough players in, NetWait), every player
//   sees the teams (TeamBalanceTeams_V3) for TeamDisplaySeconds, or until
//   every player has clicked Ready (at least MinDisplaySeconds); then the
//   countdown runs (3, 2, 1) and the teams stay up until the match starts.
//   The pre-start pass runs when the teams show, so the teams on screen are
//   the teams that play; players who arrive meanwhile are balanced in at
//   once (no mixing then, so the teams only change for a reason). Nobody has
//   spawned yet, so every switch is instant.
//=============================================================================
// From the map start: hold the countdown, if the teams may show.
// DisplayTick lets go at once if the match is under way.
function HoldCountdown()
{
    if (!bTeamsPackage || DeathMatch(Level.Game) == None || Level.NetMode == NM_Standalone)
        return;
    DeathMatch(Level.Game).bReviewingJumpSpots = true;
    bHolding = true;
}

function ReleaseHold(string Note)
{
    if (DeathMatch(Level.Game) != None)
        DeathMatch(Level.Game).bReviewingJumpSpots = false;
    bHolding = false;
    if (Note != "")
        Log("[TeamBalance] " $ Note);
}

// Every fast tick (0.25 s).
function DisplayTick()
{
    local DeathMatch DM;
    local string Why;

    if (bDisplay && !Level.Game.bWaitingToStartMatch)
    {
        EndDisplay();    // the match has started
        return;
    }
    DM = DeathMatch(Level.Game);
    if (bHolding && !bDisplay)
    {
        if (DM == None || !Level.Game.bWaitingToStartMatch)
        {
            ReleaseHold("");
            return;
        }
        if (DM.bWaitForNetPlayers)
            return;    // the game is still waiting for players: nothing would count down
        Why = DisplaySkipReason();
        if (Why != "")
        {
            ReleaseHold("team display skipped: " $ Why);
            return;
        }
        StartDisplay();
    }
    if (!bDisplay)
        return;

    UpdateDisplayLinks();
    PollRequests();
    if (DisplaySignature() != DisplaySig)
    {
        NoteArrivals();
        BalanceArrivals();
        GrantRequests();
        DisplaySig = DisplaySignature();
        if (bPreMatchPass)
            PreMatchSig = DisplaySignature(true);    // granted requests stand too
        bHintsDirty = true;
    }
    // While the game waits for players again (everyone left), the hold stays.
    if (bHolding && DM != None && !DM.bWaitForNetPlayers
        && (Level.TimeSeconds >= DisplayEnd || TeamDisplaySeconds <= 0
            || (Level.TimeSeconds - DisplayStart >= MinDisplaySeconds && AllReady())))
        EndHold();
    UpdateLinks();
    if (bHintsDirty || Level.TimeSeconds >= NextHints)
        UpdateHints();
}

// Why the teams don't show on this map ("" = they do).
function string DisplaySkipReason()
{
    local int Need;

    if (TeamDisplaySeconds <= 0)
        return "TeamDisplaySeconds is 0";
    if (TeamGame(Level.Game) == None)
        return "not a team game";
    if (DeathMatch(Level.Game).bTournament)
        return "the game's tournament mode (it waits for a full server)";
    if (UTCompWarmup())
        return "UTComp's warmup is on (it starts the match at once)";
    Need = Max(MinPlayersForBalance, 2);
    if (BuildRoster() < Need)
        return "players on teams: " $ GCtrl.Length $ ", needs " $ Need;
    return "";
}

// UTComp's warmup (bEnableWarmup) starts the match at once and restarts it
// after its own countdown, so the countdown the display waits for never
// comes. Found by class name: the mutator doesn't depend on UTComp.
function bool UTCompWarmup()
{
    local ReplicationInfo RI;

    foreach DynamicActors(class'ReplicationInfo', RI)
        if (RI.IsA('UTComp_Warmup'))
            return true;
    return false;
}

function StartDisplay()
{
    bDisplay       = true;
    bDisplayShown  = true;
    DisplayStart   = Level.TimeSeconds;
    DisplayPlayers = BuildRoster();    // human players on teams (the test build counts its bots)
    DisplayEnd     = Level.TimeSeconds + DisplayLength(DisplayPlayers);
    Log("[TeamBalance] team display: " $ GCtrl.Length $ " players, " $ DisplayLength(DisplayPlayers)
        $ " s before the countdown (at most " $ TeamDisplaySeconds $ " s)");
    // The pre-start pass now, so the teams on screen are the teams that play.
    if (!bPreStartDone)
    {
        bPreStartDone = true;
        if (BalancingActive() && bBalanceOnMatchStart)
        {
            RunBalance(false, None, true);
            NotePreMatchPass();
            LastRecheck = Level.TimeSeconds;
        }
    }
    DisplaySig = DisplaySignature();
    bHintsDirty = true;    // DisplayTick goes on with the links
}

// How long the teams show for this many human players: DisplayBaseSeconds
// plus TeamDisplayPerPlayer each, or OffDisplaySeconds while balancing is off
// (nothing to do but look), never more than TeamDisplaySeconds.
function int DisplayLength(int nPlayers)
{
    if (!BalancingActive())
        return Min(OffDisplaySeconds, TeamDisplaySeconds);
    return Min(DisplayBaseSeconds + TeamDisplayPerPlayer * nPlayers, TeamDisplaySeconds);
}

// A player arrived while the countdown is held: TeamDisplayJoinSeconds more,
// so they can see the teams and ask to switch, but never past
// TeamDisplaySeconds from the start (joiners can't hold the match forever).
function NoteArrivals()
{
    local int nPlayers;
    local float NewEnd;

    nPlayers = BuildRoster();
    if (nPlayers > DisplayPlayers && bHolding && BalancingActive() && TeamDisplayJoinSeconds > 0)
    {
        NewEnd = FMin(DisplayEnd + TeamDisplayJoinSeconds * (nPlayers - DisplayPlayers),
                      DisplayStart + TeamDisplaySeconds);
        if (NewEnd > DisplayEnd)
        {
            DisplayEnd = NewEnd;
            Log("[TeamBalance] team display: " $ (nPlayers - DisplayPlayers) $ " player(s) arrived, countdown in "
                $ int(DisplayEnd - Level.TimeSeconds + 0.99) $ " s");
        }
    }
    DisplayPlayers = nPlayers;
}

// The countdown runs from here; the teams stay up until the match starts.
function EndHold()
{
    local int nReady, nPlayers;
    local string Note;

    CountReady(nReady, nPlayers);
    if (nPlayers > 0 && nReady >= nPlayers)
        Note = "everyone is ready";
    else
        Note = nReady $ " of " $ nPlayers $ " players ready";
    ReleaseHold("team display: countdown starts after " $ int(Level.TimeSeconds - DisplayStart)
        $ " s (" $ Note $ ")");
}

// The match has started: the teams go away (bShow), but the links stay for
// the whole map, so players can bring the teams up again (!teams, or a key
// bound to TeamsDisplay). Each player's own line is about switching before
// the match, so it goes.
function EndDisplay()
{
    local int i;

    bDisplay = false;
    for (i = 0; i < TrkAsk.Length; i++)
        TrkAsk[i] = 0;
    for (i = 0; i < DisplayLink.Length; i++)
        if (DisplayLink[i] != None && DisplayLink[i].Hint != "")
            DisplayLink[i].Hint = "";
    UpdateLinks();
}

// !teams menu / "mutate tbmenu": the player's team display settings, a
// window on their client (TeamBalanceTeams_V3.TeamBalanceMenu; the client's
// own "TeamsDisplay menu" opens it too).
function OpenDisplayMenu(PlayerController PC)
{
    if (bTeamsPackage && PC != None)
        PC.ClientOpenMenu(TeamsPackage $ ".TeamBalanceMenu");
}

// !teams / "mutate teamsdisplay": that player's team display opens, or closes
// if it is open (their client keeps it up for a few seconds). With bPin
// (!teams pin): it stays up while they are dead or spectating, until closed.
function PeekDisplay(PlayerController PC, optional bool bPin)
{
    local int i;

    if (!bTeamsPackage)
        return;
    UpdateDisplayLinks();
    for (i = 0; i < DisplayPC.Length; i++)
        if (DisplayPC[i] == PC && DisplayLink[i] != None)
        {
            UpdateLinks();
            if (bPin)
                DisplayLink[i].Pins++;
            else
                DisplayLink[i].Peeks++;
        }
}

// During the match, every 2 s: a link for each new player (so their key
// works), and what the displays show kept current (flags, averages, moves)
// for any player who brings the teams up. Only what changed is sent.
function RefreshLinks()
{
    if (!bTeamsPackage || bDisplay || Level.Game.bWaitingToStartMatch || Level.TimeSeconds < NextLinkRefresh)
        return;
    NextLinkRefresh = Level.TimeSeconds + 2.0;
    UpdateDisplayLinks();
    UpdateLinks();
    if (bLinkBacklog)    // a text waits for its link's next update: in half a second, not 2
        NextLinkRefresh = Level.TimeSeconds + 0.5;
}

//=============================================================================
// Match timeline
//   Recorded during the match and sent to the team displays as it grows
//   (for !teams), complete once the match is over (SendTimeline):
//   the gap between the team averages where it changed (the same score
//   the balancer uses), the team sizes when they change, the balancer's
//   moves, the flag captures, and when overtime began. Times are the game's
//   own match clock (DeathMatch.ElapsedTime, overtime too).
//=============================================================================
const TLMaxChanges = 80;     // changes of the strength kept (3 characters each)
const TLMaxEvents  = 40;     // moves, captures and size changes, each
const TLChars      = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";

function TimelineTick()
{
    local DeathMatch DM;
    local GameReplicationInfo GRI;
    local int T;

    DM = DeathMatch(Level.Game);
    GRI = Level.Game.GameReplicationInfo;
    if (!bTeamsPackage || bTLDone || DM == None || GRI == None || TeamGame(Level.Game) == None
        || Level.Game.bWaitingToStartMatch || GRI.Teams[0] == None || GRI.Teams[1] == None)
        return;
    T = DM.ElapsedTime;
    if (!bTLStarted)
    {
        bTLStarted = true;
        TLScore0 = GRI.Teams[0].Score;
        TLScore1 = GRI.Teams[1].Score;
        TLLastCheck = -1;
        bTLOn = BalancingActive();
        if (!bTLOn)
            TimelineOnOff(T, false);    // off from the start
    }
    // balancing turned on or off (an admin, WebAdmin, a password, the vote)
    if (BalancingActive() != bTLOn)
    {
        bTLOn = !bTLOn;
        TimelineOnOff(T, bTLOn);
    }
    if (GRI.Teams[0].Score > TLScore0)
        TimelineEvent(TLCaps, T, 0);
    if (GRI.Teams[1].Score > TLScore1)
        TimelineEvent(TLCaps, T, 1);
    TLScore0 = GRI.Teams[0].Score;
    TLScore1 = GRI.Teams[1].Score;
    if (Level.Game.bOverTime && TLOvertime == 0)
        TLOvertime = Max(T, 1);
    if (T != TLLastCheck)    // once a game second; kept only when it changed
    {
        TLLastCheck = T;
        TimelineSample(T);
    }
    if (Level.Game.bGameEnded)
    {
        TLDuration = Max(T, 1);    // > 0: what the displays wait for
        // ran out of time: the clock is at 0 and no overtime (an overtime
        // match ends with a capture)
        bTLTimeUp = Level.Game.TimeLimit > 0 && DM.RemainingTime <= 0 && !Level.Game.bOverTime;
        bTLDone = true;
        TLNote = TimelineNote();
        Log("[TeamBalance] match timeline: " $ TLDuration $ " s, " $ (Len(TLStrength) / 3) $ " strength changes, "
            $ TLMoveCount $ " moves, " $ TLSwitchCount $ " own switches, " $ TLJoinCount $ " joins, "
            $ TLLeaveCount $ " leaves, " $ ItemCount(TLCaps) $ " caps, " $ ItemCount(TLOnOff) $ " on/off, " $ ItemCount(TLSizes)
            $ " sizes, overtime at " $ TLOvertime $ ", time up " $ bTLTimeUp
            $ " | " $ Repl(TLNote, Chr(10), " "));
        UpdateLinks();    // the displays open now: send it with them
    }
}

// Who is on which team, checked every tick during the match (Timer), with or
// without the team display: a player new on a team joined it, one gone left,
// one on the other team switched themselves (NoteOwnSwitch; the balancer's
// moves update TLTeam in ExecuteMove, so they don't count here). The joins,
// leaves and switches go on the match timeline while it runs, and a leave
// starts the wait for the leave pass (NoteLeave). The first check of the
// match (and after UTComp's warmup: GameReset) only notes the teams.
function WatchTeams()
{
    local Controller C;
    local PlayerReplicationInfo PRI;
    local array<byte> Seen;
    local int i, Team, T;
    local bool bFirst, bTimeline;

    if (Level.Game.bWaitingToStartMatch || Level.Game.bGameEnded || TeamGame(Level.Game) == None)
        return;
    bFirst = !bTeamsNoted;
    bTeamsNoted = true;
    bTimeline = bTLStarted && !bTLDone;
    T = DeathMatch(Level.Game).ElapsedTime;
    Seen.Length = TLPID.Length;
    for (C = Level.ControllerList; C != None; C = C.NextController)
    {
        PRI = C.PlayerReplicationInfo;
        // a kicked or banned player leaves now, not when the connection closes
        if (PRI == None || PRI.Team == None || PRI.bOnlySpectator || !TimelinePlayer(PRI) || BeingRemoved(C))
            continue;
        Team = PRI.Team.TeamIndex;
        for (i = 0; i < TLPID.Length; i++)
            if (TLPID[i] == PRI.PlayerID)
                break;
        Seen[i] = 1;
        TLName[i] = PRI.PlayerName;
        if (i == TLPID.Length)
        {
            TLPID[i] = PRI.PlayerID;
            TLTeam[i] = Team;
            if (!bFirst && bTimeline)
            {
                TimelineEvent(TLJoins, T, Team);
                TLJoinCount++;
            }
            if (!bFirst)
            {
                // Joined now, for the joiner check (IsNewPlayer) too. A player
                // back from spectating keeps their PlayerID, so their tracking
                // started before the match and they were never a joiner.
                TrkJoin[TrackIndex(PRI.PlayerID)] = Level.TimeSeconds;
                NoteJoin(PRI.PlayerName, Team);
            }
        }
        else if (TLTeam[i] != Team)
        {
            TLTeam[i] = Team;
            NoteOwnSwitch(C, Team);
            if (bTimeline)
            {
                TimelineEvent(TLSwitches, T, Team);
                TLSwitchCount++;
            }
        }
    }
    i = 0;
    while (i < TLPID.Length)
    {
        if (Seen[i] != 0)
        {
            i++;
            continue;
        }
        if (bTimeline)
        {
            TimelineEvent(TLLeaves, T, TLTeam[i]);
            TLLeaveCount++;
        }
        NoteJoinerLeft(TLPID[i], TLName[i]);
        NoteLeave(TLName[i], TLTeam[i]);
        TLPID.Remove(i, 1);
        TLTeam.Remove(i, 1);
        TLName.Remove(i, 1);
        Seen.Remove(i, 1);
    }
}

// A player who joined during the match (PID) left or went to spectate: a
// player swapped for them within JoinGraceSeconds no longer counts that move
// (TrkMoves), so the size fix or the leave check can send them back to their
// team if that leaves the smallest gap. Without this they came last: players
// not moved yet are tried first (Movable, bPreferOthers), so another player
// could go instead, where sending the swapped player back left a smaller gap.
function NoteJoinerLeft(int PID, string Who)
{
    local int i;
    local Controller C;

    for (i = 0; i < TrkID.Length; i++)
    {
        if (TrkSwapFor[i] != PID)
            continue;
        TrkSwapFor[i] = -1;
        if (Level.TimeSeconds - TrkSwapAt[i] > JoinGraceSeconds || TrkMoves[i] <= 0)
            continue;
        TrkMoves[i]--;
        for (C = Level.ControllerList; C != None; C = C.NextController)
            if (C.PlayerReplicationInfo != None && C.PlayerReplicationInfo.PlayerID == TrkID[i])
                Log("[TeamBalance] " $ Who $ " left " $ int(Level.TimeSeconds - TrkSwapAt[i]) $ " s after their join swap: "
                    $ C.PlayerReplicationInfo.PlayerName $ " no longer counts as moved and may go back");
    }
}

// A player left a team during the match (WatchTeams): with bLeaveRebalance
// the teams are checked LeaveWaitSeconds after the last leave (SlowTimer), so
// a player who reconnects, or someone who takes the free place, comes first.
// Each player who left allows one switch (LeaveSwitches). A player moved to
// spectators for idling waits too (until 1.3.2 only the cooldown, though one
// may come back seconds later, after others have been swapped for them).
function NoteLeave(string Who, int Team)
{
    if (!bLeaveRebalance)
        return;
    LeaveDue = Level.TimeSeconds + Max(LeaveWaitSeconds, 0);
    LeaveCount++;
    LeaveSwitches++;
    NoticeCheckDue(Who, Team, false, Max(int(LeaveDue - Level.TimeSeconds + 0.99), CooldownLeft()));
}

// A player joined a team. The joiner check (bJoinSwaps, or mid-match
// balancing) comes as soon as the cooldown allows: everyone is told if it
// will act. While leave passes are to come, with bJoinSwaps the joiner check
// deals with the joiner (a swap with them if needed), so they take the place
// of one player who left: one switch fewer. Each join lets one joiner pass
// escalate (JoinEscalations, EscalatesAt).
function NoteJoin(string Who, int Team)
{
    if (bJoinSwaps && !SkillChecksNow())
        JoinEscalations++;
    if (bJoinSwaps || bMidMatchBalance)
        NoticeCheckDue(Who, Team, true, CooldownLeft());
    if (LeaveDue <= 0.0 || !bJoinSwaps)
        return;
    LeaveSwitches--;
    if (LeaveSwitches > 0)
    {
        Log("[TeamBalance] a player joined after " $ LeaveCount $ PlayerWord(LeaveCount) $ " left: "
            $ LeaveSwitches $ " leave " $ Eval(LeaveSwitches == 1, "switch", "switches") $ " still allowed");
        return;
    }
    EndLeavePasses();
    Log("[TeamBalance] a player joined after a leave: the joiner check comes instead of the leave check");
}

function EndLeavePasses()
{
    LeaveDue = 0.0;
    LeaveCount = 0;
    LeaveSwitches = 0;
}

// Whole seconds until MoveCooldown has passed since the last switch (0: now).
function int CooldownLeft()
{
    return Max(int(LastActionTime + MoveCooldown - Level.TimeSeconds + 0.99), 0);
}

// A player joined or left a team during the match, and the gap is now over
// the tolerance, so a check will act in Secs seconds (the joiner check, or
// the leave check): everyone is told at the top, "Sam left Red - Teams
// checked in 30s" / "Sam joined Blue - Checking teams". Nothing when the
// teams stay within the tolerance, when the sizes are 2 or more apart (fixed
// at once, with its own notice), near the end, with balancing off, while a
// switch is still waiting, or when the check would switch nobody
// (WouldSwitch); in the last two cases only the log says so.
// TeamBalanceMsg_V3 has no such notice and can't change: the text goes
// through each player's link (LinkNotice), as all notices do once it is
// there. Players without one yet, and everyone with bTopMessages off, get it
// as a chat line.
function NoticeCheckDue(string Who, int Team, bool bJoined, int Secs)
{
    local Controller C;
    local string Top, Line, When, Verb;

    if (!bAnnounce || !BalancingActive() || ChangesFrozen() || NearEnd() || Team < 0 || Team > 1)
        return;
    // The match has just started, and SlowTimer's start step is still to
    // come: its match-start pass checks the teams with this player and says
    // what it does. (The joiner check's guess would be wrong: before the
    // start step nobody counts as a joiner, IsNewPlayer.)
    if (bWasWaiting && !Level.Game.bWaitingToStartMatch && bBalanceOnMatchStart)
    {
        Log("[TeamBalance] " $ Who $ Eval(bJoined, " joined ", " left ") $ TeamName(Team)
            $ " as the match started: the match-start check comes next");
        return;
    }
    BuildRoster();
    if (GCtrl.Length < MinPlayersForBalance || UnevenTeams() || Gap() <= TolPts)
        return;
    // A switch still waiting comes first, and the check only after it: it
    // often leaves the teams within the tolerance, so no telling yet.
    if (PendCtrl.Length > 0)
    {
        Log("[TeamBalance] " $ Who $ Eval(bJoined, " joined ", " left ") $ TeamName(Team)
            $ ": no notice, a switch is still waiting - " $ TeamSummary());
        return;
    }
    if (!WouldSwitch(!bJoined))
    {
        Log("[TeamBalance] " $ Who $ Eval(bJoined, " joined ", " left ") $ TeamName(Team)
            $ ": no notice, the check would find no switch - " $ TeamSummary());
        return;
    }
    if (Secs <= 1)    // a joiner's check: as soon as the cooldown allows (within 2 s)
        When = "Checking teams";
    else
        When = "Teams checked in " $ Secs $ "s";
    Verb = " left ";
    if (bJoined)
        Verb = " joined ";
    // as TeamBalanceMsg_V3 writes its notices: white, the team in its colour
    if (Team == 0)
        Top = Chr(27) $ Chr(255) $ Chr(64) $ Chr(64) $ "Red";
    else
        Top = Chr(27) $ Chr(80) $ Chr(140) $ Chr(255) $ "Blue";
    Top = Who $ Chr(27) $ Chr(255) $ Chr(255) $ Chr(255) $ Verb $ Top
        $ Chr(27) $ Chr(255) $ Chr(255) $ Chr(255) $ " - " $ When;
    Line = Who $ Verb $ TeamName(Team) $ ". " $ When $ ".";
    for (C = Level.ControllerList; C != None; C = C.NextController)
        if (PlayerController(C) != None && !LinkNotice(PlayerController(C), Top))
            SendChatLine(PlayerController(C), Prefixed(Line));
    Log("[TeamBalance] " $ Who $ Verb $ TeamName(Team) $ " - " $ When $ " | " $ TeamSummary(true));
}

// A notice for one player through their display link, for texts
// TeamBalanceMsg_V3 doesn't have (bYou: for this player, "You ..."). False
// with bTopMessages off, when their link isn't there yet (NoticeLink), or
// when they have the notices in chat only: the caller sends a chat line.
function bool LinkNotice(PlayerController PC, string Top, optional bool bYou)
{
    local TeamBalanceTeams L;

    if (!bTopMessages)
        return false;
    L = NoticeLink(PC);
    if (L == None || L.NoticeChoice == 3)
        return false;
    L.ClientNotice(Top, byte(bYou));
    return true;
}

// PC's display link once their client has the view and has said where the
// player has the notices (TeamBalanceTeams_V3: ServerNoticePlace, the link's
// NoticeChoice), so every notice can go there and show where the player
// wants it (TeamBalanceNotice), or not at all (chat only); else None
// (TeamBalanceMsg_V3 at the top, as before 1.3.0).
function TeamBalanceTeams NoticeLink(PlayerController PC)
{
    local int i;

    if (!bTeamsPackage || PC == None)
        return None;
    for (i = 0; i < DisplayPC.Length; i++)
        if (DisplayPC[i] == PC)
        {
            if (DisplayLink[i] != None && DisplayLink[i].bNoticesOK)
                return DisplayLink[i];
            return None;
        }
    return None;
}

//=============================================================================
// Idle players (IdleSeconds)
//=============================================================================
// Watched only while it counts: the live match (not before it, in UTComp's
// warmup, while paused, in overtime or after the end), in games a spectator
// can rejoin (no lives limit), and not with balancing off by an admin or
// tournament mode. The players' vote and bNoMidMatchChanges don't stop it:
// the balancer changes no team here, the player leaves the game.
function bool IdleChecksNow()
{
    return IdleSeconds > 0 && !OffByAdmin() && TeamGame(Level.Game) != None
        && Level.Game.GameReplicationInfo != None && Level.Game.GameReplicationInfo.bMatchHasBegun
        && !Level.Game.bWaitingToStartMatch && !Level.Game.bGameEnded && !Level.Game.bOverTime
        && Level.Pauser == None && Level.Game.MaxLives <= 0 && !(bWarmupOn && !bWarmupReset);
}

// During the live match (IdleChecksNow), a player on a team who doesn't move,
// turn, fire or chat for IdleSeconds is moved to spectators (MoveIdle); one
// who stays dead that long without respawning too. A private warning comes
// IdleWarnSeconds before, and any of those calls it off. Never the flag
// carrier. The game's own idle time (LastActiveTime) is no use here: it
// counts only while the player is dead, and only moving and chat (an
// InstaGib defender stands still and shoots).
function WatchIdle()
{
    local Controller C;
    local array<Controller> Due;
    local PlayerReplicationInfo PRI;
    local int T, Limit;
    local bool bActive;

    // Bombing Run's new round (xBombingRun: ResetCountDown down to 1, then 0)
    // turns everyone's view to their start spot, and their clients send it
    // back a moment later (IdleActive).
    if (Level.Game.ResetCountDown > 0)
        bRoundReset = true;
    else if (bRoundReset)
    {
        bRoundReset = false;
        RoundResetAt = Level.TimeSeconds;
    }
    if (!IdleChecksNow())
        return;    // TrkIdleSeen gets old: everyone's idle time starts again when the checks are back
    Limit = Max(IdleSeconds, MinIdleSeconds);
    for (C = Level.ControllerList; C != None; C = C.NextController)
    {
        if (!IdleWatched(C))
            continue;
        PRI = C.PlayerReplicationInfo;
        T = TrackIndex(PRI.PlayerID);
        // back on a team (from spectating), or the checks are back
        bActive = Level.TimeSeconds - TrkIdleSeen[T] > 1.0 || PRI.HasFlag != None || PRI.bOutOfLives;
        TrkIdleSeen[T] = Level.TimeSeconds;
        if (IdleActive(C, T) || bActive)
        {
            TrkActive[T] = Level.TimeSeconds;
            TrkIdleWarned[T] = 0;
        }
        else if (TrkIdleWarned[T] == 0)
        {
            if (Level.TimeSeconds - TrkActive[T] < Limit - IdleWarnSeconds)
                continue;
            TrkIdleWarned[T] = 1;
            TrkActive[T] = Level.TimeSeconds - (Limit - IdleWarnSeconds);    // the full warning time, even if this one is late
            WarnIdle(C, IdleWarnSeconds);
        }
        else if (Level.TimeSeconds - TrkActive[T] >= Limit)
            Due[Due.Length] = C;    // after the loop: a kick takes C out of the list
    }
    for (T = 0; T < Due.Length; T++)
        MoveIdle(Due[T], Limit);
}

// A human player on a team (not one being kicked or banned).
function bool IdleWatched(Controller C)
{
    return PlayerController(C) != None && C.PlayerReplicationInfo != None && C.PlayerReplicationInfo.Team != None
        && !C.PlayerReplicationInfo.bOnlySpectator && !C.PlayerReplicationInfo.bBot && !BeingRemoved(C);
}

// Whether C did anything since WatchIdle looked last: moved (the pawn
// accelerates only while a movement key is held; a vehicle has throttle or
// steering), turned, fired (a weapon's next fire times change only when it
// fires; a weapon switch counts too) or respawned. Dead, nothing counts
// until they respawn. A respawn the game forces (bForceRespawn) is no sign
// of the player: their view and weapon are only taken as they are then.
// Nor is a turn just after Bombing Run's new round, which turns everyone.
function bool IdleActive(Controller C, int T)
{
    local float Fire;
    local bool bActive;

    Fire = FireTimes(C.Pawn);
    if (C.Pawn != TrkPawn[T])
        bActive = C.Pawn != None && (DeathMatch(Level.Game) == None || !DeathMatch(Level.Game).bForceRespawn);
    else if (C.Pawn != None)
        bActive = C.Pawn.Acceleration != vect(0,0,0) || Fire != TrkFire[T]
            || ((C.Rotation.Yaw != TrkYaw[T] || C.Rotation.Pitch != TrkPitch[T])
                && (RoundResetAt <= 0.0 || Level.TimeSeconds - RoundResetAt > RoundTurnSeconds))
            || (Vehicle(C.Pawn) != None && (Vehicle(C.Pawn).Throttle != 0.0 || Vehicle(C.Pawn).Steering != 0.0));
    TrkPawn[T] = C.Pawn;
    TrkYaw[T] = C.Rotation.Yaw;
    TrkPitch[T] = C.Rotation.Pitch;
    TrkFire[T] = Fire;
    return bActive;
}

static function float FireTimes(Pawn P)
{
    local WeaponFire F;
    local float S;

    if (P == None || P.Weapon == None)
        return 0.0;
    F = P.Weapon.GetFireMode(0);
    if (F != None)
        S = F.NextFireTime;
    F = P.Weapon.GetFireMode(1);
    if (F != None)
        S += F.NextFireTime;
    return S;
}

// Chat counts as activity too, while alive (dead and not respawning is idle
// all the same).
function NoteChat(PlayerController PC)
{
    local int T;

    if (PC.Pawn == None || PC.PlayerReplicationInfo == None || PC.PlayerReplicationInfo.bOnlySpectator)
        return;
    T = TrackIndex(PC.PlayerReplicationInfo.PlayerID);
    TrkActive[T] = Level.TimeSeconds;
    TrkIdleWarned[T] = 0;
}

// The private warning, on screen where the player has the notices (through
// the display link: none without it, or with chat only) and in chat. With
// the spectator slots full it says they will be kicked (MoveIdle; an admin
// never is). A switch waiting for them is called off: they would likely go
// to spectators from the team it put them on.
function WarnIdle(Controller C, int Secs)
{
    local PlayerController PC;
    local int i;
    local bool bKick;

    PC = PlayerController(C);
    bKick = Level.Game.NumSpectators >= Level.Game.MaxSpectators && PC != None && !IsAdmin(PC);
    Log("[TeamBalance] idle: " $ C.PlayerReplicationInfo.PlayerName $ " on "
        $ TeamName(C.PlayerReplicationInfo.Team.TeamIndex) $ " warned, "
        $ Eval(bKick, "kicked in " $ Secs $ " s (spectator slots full)", "to spectators in " $ Secs $ " s"));
    for (i = 0; i < PendCtrl.Length; i++)
        if (PendCtrl[i] == C || PendPartner[i] == C)
        {
            CancelPending(i, C.PlayerReplicationInfo.PlayerName $ " seems to be away");
            break;
        }
    if (PC == None)
        return;
    if (bKick)
    {
        LinkNotice(PC, "You seem to be away - kicked in " $ Secs $ "s", true);
        Tell(PC, "You seem to be away.", Chr(10) $ "You will be kicked in " $ Secs $ " seconds: the spectator slots are full.");
        return;
    }
    LinkNotice(PC, "You seem to be away - moved to spectators in " $ Secs $ "s", true);
    Tell(PC, "You seem to be away.", Chr(10) $ "You will be moved to spectators in " $ Secs $ " seconds.");
}

// Moves an idle player to spectators, or kicks them when the spectator slots
// are full (the game's idle kick: "Kicked for idling."). Either is a leave,
// checked LeaveWaitSeconds later like any (NoteLeave). The game's own
// "Sam became a spectator." gives way to our line, which says why. An admin
// is never kicked: their idle time starts again. A kicked player's
// controller stays until the connection closes (BeingRemoved).
function MoveIdle(Controller C, int Limit)
{
    local PlayerController PC;
    local PlayerReplicationInfo PRI;
    local Controller O;
    local string Who, From, Line;
    local int T;

    PC = PlayerController(C);
    PRI = C.PlayerReplicationInfo;
    Who = PRI.PlayerName;
    From = TeamName(PRI.Team.TeamIndex);
    T = TrackIndex(PRI.PlayerID);
    if (Level.Game.NumSpectators < Level.Game.MaxSpectators)
    {
        if (bAnnounce)
            IdlePRI = PRI;
        PC.BecomeSpectator();
        IdlePRI = None;
    }
    if (PRI.bOnlySpectator)
    {
        Line = Who $ " was idle for " $ Limit $ " seconds and moved to spectators.";
        Tell(PC, "You were idle for " $ Limit $ " seconds and moved to spectators.",
            Chr(10) $ "Press Esc and click Join to play again.");
        Log("[TeamBalance] idle: " $ Who $ " moved from " $ From $ " to spectators after " $ Limit $ " s");
    }
    else
    {
        Level.Game.KickIdler(PC);
        if (!BeingRemoved(PC))
        {
            TrkActive[T] = Level.TimeSeconds;
            TrkIdleWarned[T] = 0;
            Log("[TeamBalance] idle: " $ Who $ " on " $ From $ " could not be moved to spectators or kicked;"
                $ " their idle time starts again");
            return;
        }
        Line = Who $ " was idle for " $ Limit $ " seconds and kicked: the spectator slots are full.";
        Log("[TeamBalance] idle: " $ Who $ " kicked from " $ From $ " after " $ Limit $ " s (spectator slots full)");
    }
    if (bAnnounce)
        for (O = Level.ControllerList; O != None; O = O.NextController)
            if (PlayerController(O) != None && O != C)
                SendChatLine(PlayerController(O), Prefixed(Line));
}

// Over Tolerance x EscalationFactor during the match, established players can
// be moved, and even teams fixed by a swap. A joiner pass (mid-match
// balancing off) escalates once per player who joined (JoinEscalations): it
// never did before 1.3.2, and swapping the joiner alone can't even out an
// extra player (a join that makes a 3 v 3 a 4 v 3).
function bool EscalatesAt(float GapNow)
{
    return EscalationFactor > 0.0 && GapNow > TolPts * EscalationFactor && (!bJoinerPass || JoinEscalations > 0);
}

// A dry run of the check that follows a join (the joiner pass, or a normal
// pass with mid-match balancing on) or a leave (the leave pass): would it find
// a move or swap now? Nothing is switched; the pass flags are put back. The
// teams can still change before the check, so this is the best guess when
// the notice goes out. Before 1.3.0 many of these notices were followed by
// "no move found".
function bool WouldSwitch(bool bLeave)
{
    local int A, B;
    local float GapNow;
    local bool bFound, bOldJoiner, bOldLeave, bOldEscalated, bOldStart, bOldUneven;

    bOldJoiner = bJoinerPass;
    bOldLeave = bLeavePass;
    bOldEscalated = bEscalated;
    bOldStart = bStartPass;
    bOldUneven = bUneven;
    BuildRoster();
    GapNow = Gap();
    PassMoved.Length = 0;    // only means anything inside a pass (RunBalance clears it too)
    bUneven = UnevenTeams();
    bLeavePass = bLeave;
    bJoinerPass = !bLeave && !SkillChecksNow();
    bEscalated = EscalatesAt(GapNow);    // as RunBalance: a leave pass too
    bStartPass = false;
    bPreferOthers = true;
    bFound = FindBestAction(GapNow, false, A, B);
    if (!bFound)
    {
        bPreferOthers = false;
        bFound = FindBestAction(GapNow, false, A, B);
    }
    bPreferOthers = false;
    bJoinerPass = bOldJoiner;
    bLeavePass = bOldLeave;
    bEscalated = bOldEscalated;
    bStartPass = bOldStart;
    bUneven = bOldUneven;
    return bFound;
}

// The team display shows bots' pings too (only the test build, which can
// give them one: bots have none).
function bool ShowBotPings()
{
    return false;
}

// Players the timeline follows: humans (the test build: bots too, as its
// balancer counts them).
function bool TimelinePlayer(PlayerReplicationInfo PRI)
{
    return !PRI.bBot;
}

// The balancer moved this player (ExecuteMove): not a switch of their own.
function TimelineSetTeam(int PlayerID, int Team)
{
    local int i;

    for (i = 0; i < TLPID.Length; i++)
        if (TLPID[i] == PlayerID)
        {
            TLTeam[i] = Team;
            return;
        }
}

// A move (from ExecuteMove) or a capture at second T, for team Team.
function TimelineEvent(out string List, int T, int Team)
{
    if (List == "")
        List = ",";
    if (ItemCount(List) >= TLMaxEvents)
        return;
    if (Team == 0)
        List = List $ T $ "r,";
    else
        List = List $ T $ "b,";
}

// Balancing turned on (n) or off (f) at second T.
function TimelineOnOff(int T, bool bOn)
{
    if (TLOnOff == "")
        TLOnOff = ",";
    if (ItemCount(TLOnOff) >= TLMaxEvents)
        return;
    if (bOn)
        TLOnOff = TLOnOff $ T $ "n,";
    else
        TLOnOff = TLOnOff $ T $ "f,";
}

// Items in a list like ",312r,330b," (2 here).
static function int ItemCount(string List)
{
    local int i, n;

    for (i = 1; i < Len(List); i++)
        if (Mid(List, i, 1) == ",")
            n++;
    return n;
}

// The gap Red minus Blue in half points, as one character of TLChars (32 =
// even, from -16 to +15.5 points; "." when a team has nobody to compare),
// checked once a second and kept only when it changed: TLStrength holds
// 3-character records, the second in two TLChars (up to 4095) and the value,
// so the timeline steps exactly where a join, leave or switch changed it.
// Also the team sizes when they changed (TLSizes: ",95=FE," = at 95 s, 5 v 4
// as TLChars indexes), what the summary needs: the biggest gap, and the
// average gap over the match's seconds, and the gap now to a tenth (TLGapNow:
// the number at the line's end).
function TimelineSample(int T)
{
    local float G;
    local int V;
    local string Sizes, Value;

    BuildRoster();
    Recompute();
    Sizes = Mid(TLChars, Clamp(N0, 0, 63), 1) $ Mid(TLChars, Clamp(N1, 0, 63), 1);
    if (Sizes != TLLastSizes)
    {
        TLLastSizes = Sizes;
        if (TLSizes == "")
            TLSizes = ",";
        if (ItemCount(TLSizes) < TLMaxEvents)
            TLSizes = TLSizes $ T $ "=" $ Sizes $ ",";
    }
    if (N0 == 0 || N1 == 0)
        Value = ".";
    else
    {
        G = SignedGap(Sum0, N0, Sum1, N1);
        TLGapNow = G;
        if (Abs(G) > Abs(TLMaxGap))
        {
            TLMaxGap = G;
            TLMaxGapTime = T;
        }
        TLValidCount++;
        TLGapSum += Abs(G);
        if (G >= 0)
            V = int(G * 2 + 0.5);
        else
            V = -int(-G * 2 + 0.5);
        Value = Mid(TLChars, Clamp(V + 32, 0, 63), 1);
    }
    if (Value == TLLastValue || Len(TLStrength) >= TLMaxChanges * 3)
        return;
    TLLastValue = Value;
    T = Min(T, 4095);
    TLStrength = TLStrength $ Mid(TLChars, T / 64, 1) $ Mid(TLChars, T - (T / 64) * 64, 1) $ Value;
}

// Two lines under the timeline:
//   "The balancer moved 4 players. 2 switched themselves. 3 joined, 2 left."
//   "Biggest gap 6.1 for Red, at 8:00. Average gap 1.4. Tolerance 4.1."
function string TimelineNote()
{
    local string S, Line2;

    if (!BalancingActive() && TLMoveCount == 0)
        S = "Team balancing was off (" $ InactiveReason() $ ").";
    else if (TLMoveCount == 0)
        S = "The balancer moved no one.";
    else if (TLMoveCount == 1)
        S = "The balancer moved 1 player.";
    else
        S = "The balancer moved " $ TLMoveCount $ " players.";
    if (!BalancingActive() && TLMoveCount > 0)    // turned off during the match
        S = Left(S, Len(S) - 1) $ ", then it was turned off (" $ InactiveReason() $ ").";
    if (TLSwitchCount > 0)
        S = S $ " " $ TLSwitchCount $ " switched themselves.";
    if (TLJoinCount > 0 || TLLeaveCount > 0)
        S = S $ " " $ TLJoinCount $ " joined, " $ TLLeaveCount $ " left.";
    if (TLValidCount > 0 && TLMaxGap >= 0.05)
        Line2 = "Biggest gap " $ Fmt1(TLMaxGap) $ " for Red, at " $ ClockText(TLMaxGapTime) $ ". ";
    else if (TLValidCount > 0 && TLMaxGap <= -0.05)
        Line2 = "Biggest gap " $ Fmt1(-TLMaxGap) $ " for Blue, at " $ ClockText(TLMaxGapTime) $ ". ";
    if (TLValidCount > 0)
        Line2 = Line2 $ "Average gap " $ Fmt1(TLGapSum / TLValidCount) $ ". ";
    return S $ Chr(10) $ Line2 $ "Tolerance " $ Fmt1(TolPts) $ ".";
}

// "8:05" (UnrealScript's % is float-only).
static function string ClockText(int T)
{
    local int M;

    M = T / 60;
    return M $ ":" $ Right("0" $ (T - M * 60), 2);
}

//=============================================================================
// Sprees, multi-kills, First Blood and Head Hunter (the rewards after the
// names on the team display)
//   Counted as the game counts them (DeathMatch.Killed, UnrealPlayer
//   .LogMultiKills), bots too: a spree is the enemy kills of one life (5
//   Killing Spree, 10 Rampage, 15 Dominating, 20 Unstoppable, 25 Godlike,
//   30 Wicked Sick); a multi-kill is enemy kills each within MultiKillWindow
//   of the one before (2 Double ... 8 or more Holy Shit). Each spree and each
//   multi-kill counts once, at the highest level it reached: a 12-kill spree
//   is one Rampage, not a Killing Spree and a Rampage. First Blood is the
//   match's first enemy kill; Head Hunter is HeadHunterShots enemy kills by
//   headshot in the match (a damage type with "Headshot" in its name: the
//   sniper rifle's, the classic one's, UTComp's InstaGib one). From the match
//   start (and again after UTComp's warmup: TeamBalanceRules.Reset). The
//   Hat Trick (3 captures) needs nothing here: the client has the captures.
//=============================================================================
const MultiKillWindow = 4.0;    // seconds, as UnrealPlayer.LogMultiKills
const HeadHunterShots = 15;     // headshots for Head Hunter, as the game's own award

// A kill (TeamBalanceRules.ScoreKill). The victim's spree ends with their
// life; a teamkill or suicide ends the killer's multi-kill, as in the game.
function NoteKill(Controller Killer, Controller Killed)
{
    local int K;
    local class<DamageType> Type;

    Type = DeathType;    // this death's (Rules.PreventDeath), used once
    DeathType = None;
    if (Level.Game.bWaitingToStartMatch || Level.Game.bGameEnded)
        return;
    if (Killed != None && Killed.PlayerReplicationInfo != None)
        TrkSpree[TrackIndex(Killed.PlayerReplicationInfo.PlayerID)] = 0;
    if (Killer == None || Killer.PlayerReplicationInfo == None)
        return;
    K = TrackIndex(Killer.PlayerReplicationInfo.PlayerID);
    if (Killer == Killed || Killed == None || Killed.PlayerReplicationInfo == None
        || Killer.PlayerReplicationInfo.Team == Killed.PlayerReplicationInfo.Team)
    {
        TrkChain[K] = 0;
        return;
    }
    if (Killer.Pawn != None)    // a shot that lands after the killer died starts no spree
        SpreeKill(K);
    ChainKill(K, Level.TimeSeconds - TrkLastKill[K] < MultiKillWindow);
    TrkLastKill[K] = Level.TimeSeconds;
    if (!bFirstBloodDone)
    {
        bFirstBloodDone = true;
        AddReward(K, 13, 1);
    }
    if (Type != None && InStr(Caps(string(Type.Name)), "HEADSHOT") >= 0)
        HeadshotKill(K);
}

// One more headshot kill by player T: Head Hunter at HeadHunterShots.
function HeadshotKill(int T)
{
    TrkHeads[T]++;
    if (TrkHeads[T] == HeadHunterShots)
        AddReward(T, 14, 1);
}

// One more kill in player T's spree; a new level replaces the one before.
function SpreeKill(int T)
{
    TrkSpree[T]++;
    ReachLevel(T, 0, Min((TrkSpree[T] - 1) / 5, 6), Min(TrkSpree[T] / 5, 6));
}

// One more enemy kill by player T: with bQuick (within MultiKillWindow) the
// multi-kill goes up a level, which replaces the one before; else it starts
// again.
function ChainKill(int T, bool bQuick)
{
    if (!bQuick)
    {
        TrkChain[T] = 0;
        return;
    }
    TrkChain[T]++;
    ReachLevel(T, 6, Min(TrkChain[T] - 1, 7), Min(TrkChain[T], 7));
}

// Player T's spree (Base 0) or multi-kill (Base 6) went from level From to
// To (1 = the first, 0 = none): To counts, From no longer.
function ReachLevel(int T, int Base, int From, int To)
{
    if (To == From)
        return;
    if (From > 0)
        AddReward(T, Base + From - 1, -1);
    if (To > 0)
        AddReward(T, Base + To - 1, 1);
}

// Count Index (0 to 14) of player T's rewards, changed by Delta: 0 to 5 the
// sprees, 6 to 12 the multi-kills, 13 First Blood, 14 Head Hunter.
function AddReward(int T, int Index, int Delta)
{
    local string S;
    local int N;

    S = TrkRewards[T];
    if (S == "")
        S = "AAAAAAAAAAAAAAA";    // 15 zeros
    N = Clamp(InStr(TLChars, Mid(S, Index, 1)) + Delta, 0, 63);
    TrkRewards[T] = Left(S, Index) $ Mid(TLChars, N, 1) $ Mid(S, Index + 1);
}

// A player's rewards (their 15 counts, TrkRewards) for the display, only the
// ones they have: for each, which (its index 0 to 14) and how many, both in
// TLChars - "BBHC" is one Rampage and two Multi Kills ("" = none). Most
// players have two or three, so a full server's list stays short
// (TakeBudget). Multi-kills of fewer than MultiKillsFrom kills are left out
// (by default the double kills, which nearly everyone gets).
function string ShortRewards(string Counts)
{
    local int k;
    local string C, S;

    for (k = 0; k < Len(Counts); k++)
    {
        C = Mid(Counts, k, 1);
        if (C == "A")    // A: 0
            continue;
        if (k >= 6 && k <= 12 && k - 4 < Clamp(MultiKillsFrom, 2, 9))    // index 6 = a double kill (2 kills)
            continue;
        S = S $ Mid(TLChars, k, 1) $ C;
    }
    return S;
}

// No rewards yet (the match start; UTComp's warmup ended).
function ResetRewards()
{
    local int i;

    bFirstBloodDone = false;
    for (i = 0; i < TrkRewards.Length; i++)
    {
        TrkSpree[i] = 0;
        TrkChain[i] = 0;
        TrkLastKill[i] = -10000.0;
        TrkHeads[i] = 0;
        TrkRewards[i] = "";
    }
}

// Human players on a team, and how many of them have clicked Ready.
function CountReady(out int nReady, out int nPlayers)
{
    local Controller C;
    local PlayerReplicationInfo PRI;

    nReady = 0;
    nPlayers = 0;
    for (C = Level.ControllerList; C != None; C = C.NextController)
    {
        PRI = C.PlayerReplicationInfo;
        if (PlayerController(C) == None || PRI == None || PRI.bOnlySpectator || PRI.bBot || PRI.Team == None)
            continue;
        nPlayers++;
        if (PRI.bReadyToPlay)
            nReady++;
    }
}

function bool AllReady()
{
    local int nReady, nPlayers;

    CountReady(nReady, nPlayers);
    return nPlayers > 0 && nReady >= nPlayers;
}

// Changes when anyone joins, leaves or changes team (cheap: no scores).
// bBalanced: only the players the balancer balances (TimelinePlayer: no bots
// outside the test build; the game adds its bots only at the start).
function int DisplaySignature(optional bool bBalanced)
{
    local Controller C;
    local PlayerReplicationInfo PRI;
    local int Sig;

    for (C = Level.ControllerList; C != None; C = C.NextController)
    {
        PRI = C.PlayerReplicationInfo;
        if (PRI != None && PRI.Team != None && !PRI.bOnlySpectator && (!bBalanced || TimelinePlayer(PRI)))
            Sig += 1000 + (PRI.PlayerID * 7 + 1) * (PRI.Team.TeamIndex + 1);
    }
    return Sig;
}

// Someone arrived, left or changed team while the teams show: balance to the
// target again, without mixing. Team sizes 2 or more apart are always fixed.
// With balancing off now, nobody is balanced in: the match-start pass checks
// the teams again then (if balancing is back on by then).
function BalanceArrivals()
{
    if (!BalancingActive())
    {
        bPreMatchPass = false;
        return;
    }
    BuildRoster();
    if (!bBalanceOnMatchStart && !UnevenTeams())
        return;
    bNoMix = true;
    RunBalance(false, None, true);
    bNoMix = false;
    NotePreMatchPass();
    LastRecheck = Level.TimeSeconds;
}

// After a pass before the match: the match-start pass acts only if the
// players it balances or their teams change after this (RunBalance).
function NotePreMatchPass()
{
    bPreMatchPass = true;
    PreMatchSig = DisplaySignature(true);
}

// A TeamBalanceTeams for each player (for the whole map: the teams show
// before the match, and on request during it), none for players who left.
function UpdateDisplayLinks()
{
    local Controller C;
    local PlayerController PC;
    local TeamBalanceTeams L;
    local int i;

    i = 0;
    while (i < DisplayPC.Length)
    {
        if (DisplayPC[i] == None || DisplayPC[i].bDeleteMe || DisplayLink[i] == None)
        {
            if (DisplayLink[i] != None)
                DisplayLink[i].Destroy();
            DisplayPC.Remove(i, 1);
            DisplayLink.Remove(i, 1);
            DisplaySeen.Remove(i, 1);
            DisplayPinSeen.Remove(i, 1);
            DisplayBudget.Remove(i, 1);
            DisplayBudgetAt.Remove(i, 1);
            DisplayWaiting.Remove(i, 1);
            DisplaySpecHint.Remove(i, 1);
        }
        else
            i++;
    }
    for (C = Level.ControllerList; C != None; C = C.NextController)
    {
        PC = PlayerController(C);
        if (PC == None || PC.Player == None)    // WebAdmin's spectator has no connection
            continue;
        for (i = 0; i < DisplayPC.Length; i++)
            if (DisplayPC[i] == PC)
                break;
        if (i < DisplayPC.Length)
            continue;
        L = Spawn(class'TeamBalanceTeams_V3.TeamBalanceTeams', PC);
        if (L == None)
            continue;
        L.OwnerPRI = PC.PlayerReplicationInfo;    // only that player's client draws it
        NoticeValues(L);    // with the link's first update: its notices may come before the next UpdateLinks
        DisplayPC[i]   = PC;
        DisplayLink[i] = L;
        DisplaySeen[i] = 0;
        DisplayPinSeen[i] = 0;
        DisplayBudget[i] = LinkBudget;
        DisplayBudgetAt[i] = -1;
        DisplayWaiting[i] = 0;
        DisplaySpecHint[i] = 0;
        bHintsDirty = true;
    }
}

// What every player's display shows besides the game's own player list.
function UpdateLinks()
{
    local Controller C;
    local PlayerReplicationInfo PRI;
    local DeathMatch DM;
    local string M, A, S, Note, CC, Countries, Avg0, Avg1, Ratings, CapList, Voters, Rewards, Kills, Item;
    local int i, T, Secs, Peek, Budget, N;
    local bool bOpen, bFlags, bOver, bOff, bTimeline;

    Peek = Clamp(TeamDisplayPeekSeconds, 3, 60);
    bOpen = RequestsOpen();    // else the AltFire key stays the game's (Ready)
    bOff = !BalancingActive();    // the "no" sign in the corners instead of the logo
    bFlags = bCountryFlags && Geo != None;
    M = ",";
    A = ",";
    S = ",";
    Countries = ",";
    CapList = ",";
    Voters = ",";
    Rewards = ",";
    Kills = ",";
    for (C = Level.ControllerList; C != None; C = C.NextController)
    {
        PRI = C.PlayerReplicationInfo;
        if (PRI == None || PRI.Team == None || PRI.bOnlySpectator)
            continue;
        T = TrackIndex(PRI.PlayerID);
        // moved: before the match (TrkWarm), or during it (the counts start
        // again at the match start). Once the match has started (!teams, and
        // the display at the end), only moves made during it, and no
        // switches made before it.
        bOver = !Level.Game.bWaitingToStartMatch;
        if (TrkChose[T] != 0 && !bOver)
            S = S $ PRI.PlayerID $ ",";
        else if (TrkAsk[T] != 0)
            A = A $ PRI.PlayerID $ ",";
        else if ((TrkWarm[T] != 0 && !bOver) || (!Level.Game.bWaitingToStartMatch && TrkMoves[T] > 0))
            M = M $ PRI.PlayerID $ ",";
        // "3=2": flag captures this match (the game counts them on the server only)
        if (PRI.GoalsScored > 0)
            CapList = CapList $ PRI.PlayerID $ "=" $ PRI.GoalsScored $ ",";
        // "3=BBHC": sprees, multi-kills, First Blood and Head Hunter
        // (NoteKill), only the ones they have (ShortRewards); "3=12": enemy
        // kills this match (the game's own count, PRI.Kills, kept on the
        // server only)
        Item = ShortRewards(TrkRewards[T]);
        if (Item != "")
            Rewards = Rewards $ PRI.PlayerID $ "=" $ Item $ ",";
        if (PRI.Kills > 0)
            Kills = Kills $ PRI.PlayerID $ "=" $ PRI.Kills $ ",";
        // voted balancing off (!voteoff): a red sign after the name
        if (bAllowVoteOff && TrkVoteOff[T] != 0)
            Voters = Voters $ PRI.PlayerID $ ",";
        // "3=us": players with no country (and bots) are left out: the UT2004 logo
        if (bFlags)
        {
            CC = CountryCode(C);
            if (CC != "")
                Countries = Countries $ PRI.PlayerID $ "=" $ CC $ ",";
        }
    }
    // Seconds to the start: the rest of the hold, then the game's countdown
    // (3 steps of a second after the hold).
    DM = DeathMatch(Level.Game);
    if (bHolding)
        Secs = int(FMax(DisplayEnd - Level.TimeSeconds, 0.0) + 0.99) + 3;
    else if (DM != None)
        Secs = Min(DM.CountDown, 3);
    TeamScores(Avg0, Avg1, Ratings);
    Note = DisplayNote();    // after TeamScores: its gap line and roster
    // the texts (LinkText), the most needed first; the kills (9) are set for
    // each link below
    LinkWant[0] = Note;
    LinkWant[1] = M;
    LinkWant[2] = A;
    LinkWant[3] = S;
    LinkWant[4] = Voters;
    LinkWant[5] = CapList;
    LinkWant[6] = Countries;
    LinkWant[7] = Ratings;
    LinkWant[8] = Rewards;
    LinkWant[10] = TLStrength;
    LinkWant[11] = TLSizes;
    LinkWant[12] = TLCaps;
    LinkWant[13] = TLMoves;
    LinkWant[14] = TLSwitches;
    LinkWant[15] = TLOnOff;
    LinkWant[16] = TLJoins;
    LinkWant[17] = TLLeaves;
    LinkWant[18] = TLNote;
    for (i = 0; i < DisplayLink.Length; i++)
    {
        if (DisplayLink[i] == None)
            continue;
        // the numbers and flags first (small), then the texts within the
        // link's budget for this moment (TakeBudget): UpdateLinks can run
        // several times in one Timer call, and they share it
        if (DisplayBudgetAt[i] != Level.TimeSeconds)
        {
            DisplayBudgetAt[i] = Level.TimeSeconds;
            DisplayBudget[i] = LinkBudget;
        }
        Budget = DisplayBudget[i];
        if (DisplayLink[i].bShow != bDisplay)   DisplayLink[i].bShow = bDisplay;
        if (DisplayLink[i].Avg0 != Avg0)        DisplayLink[i].Avg0 = Avg0;
        if (DisplayLink[i].Avg1 != Avg1)        DisplayLink[i].Avg1 = Avg1;
        if (DisplayLink[i].bRequests != bOpen) DisplayLink[i].bRequests = bOpen;
        if (DisplayLink[i].SecondsLeft != Secs) DisplayLink[i].SecondsLeft = Secs;
        if (DisplayLink[i].Version == "")       DisplayLink[i].Version = "v" $ Version;
        if (DisplayLink[i].ChatPrefix != ChatPrefix) DisplayLink[i].ChatPrefix = ChatPrefix;
        if (DisplayLink[i].TalkSeconds != SpecTalkSeconds) DisplayLink[i].TalkSeconds = SpecTalkSeconds;
        if (DisplayLink[i].bFlags != bFlags)    DisplayLink[i].bFlags = bFlags;
        if (DisplayLink[i].bBotPings != ShowBotPings()) DisplayLink[i].bBotPings = ShowBotPings();
        if (DisplayLink[i].bBalancingOff != bOff) DisplayLink[i].bBalancingOff = bOff;
        if (DisplayLink[i].PeekSeconds != Peek) DisplayLink[i].PeekSeconds = Peek;
        NoticeValues(DisplayLink[i]);
        // the kills only to spectators: only their view shows them, and they
        // change with nearly every kill
        if (DisplayPC[i] != None && DisplayPC[i].PlayerReplicationInfo != None
            && DisplayPC[i].PlayerReplicationInfo.bOnlySpectator)
            LinkWant[9] = Kills;
        else
            LinkWant[9] = ",";
        // the timeline: during the match as it grows, then once complete
        N = 10;
        bTimeline = bTLStarted && (!bTLDone || DisplayLink[i].TLDuration != TLDuration);
        if (bTimeline)
        {
            TimelineValues(DisplayLink[i]);
            N = 18;
            if (bTLDone)
                N = 19;    // ...and the line under it
        }
        SendTexts(i, N, Budget);
        DisplayBudget[i] = Budget;
        // the final timeline (TLDuration, what the display waits for) only
        // once all of its texts are there, so it never shows half sent
        if (bTimeline && bTLDone && (DisplayWaiting[i] & TimelineTexts) == 0)
        {
            DisplayLink[i].bTLTimeUp = bTLTimeUp;
            DisplayLink[i].TLDuration = TLDuration;
        }
    }
    bLinkBacklog = false;
    for (i = 0; i < DisplayLink.Length; i++)
        if (DisplayWaiting[i] != 0)
            bLinkBacklog = true;
}

// Where and how the link's client shows the notices (TeamBalanceNotice): the
// server's place (the player's own pick goes first), sizes and times.
function NoticeValues(TeamBalanceTeams L)
{
    local byte Place;

    Place = 1 + Clamp(NoticePlace, 0, 2);
    if (L.NoticePlace != Place)                          L.NoticePlace = Place;
    if (L.NoticeBottomY != Clamp(BottomNoticeY, 30, 95)) L.NoticeBottomY = Clamp(BottomNoticeY, 30, 95);
    if (L.NoticeSizes[0] != NoticeFontSize)             L.NoticeSizes[0] = NoticeFontSize;
    if (L.NoticeSizes[1] != YouNoticeFontSize)          L.NoticeSizes[1] = YouNoticeFontSize;
    if (L.NoticeSizes[2] != BottomNoticeFontSize)       L.NoticeSizes[2] = BottomNoticeFontSize;
    if (L.NoticeSizes[3] != BottomYouNoticeFontSize)    L.NoticeSizes[3] = BottomYouNoticeFontSize;
    if (L.NoticeSeconds != Max(NoticeSeconds, 1))       L.NoticeSeconds = Max(NoticeSeconds, 1);
    if (L.YouNoticeSeconds != Max(YouNoticeSeconds, 1)) L.YouNoticeSeconds = Max(YouNoticeSeconds, 1);
}

const LinkBudget    = 500;       // characters of changed text a display link gets at one moment (TakeBudget)
const TimelineTexts = 523264;    // LinkText's timeline texts, 10 to 18, as bits (DisplayWaiting)
const SpecTalkSeconds = 30;      // the spectator view's talk (say, team say) stays this long, twice its "[TB]" lines on a server with ChatSeconds 12 (sent: TalkSeconds)

// Whether a link may get Value, a text of its display that changed, now,
// using up Budget: each link gets at most LinkBudget characters of changed
// text at one moment (one Timer call, however often UpdateLinks runs in it),
// so no update of it is too big to send. (A player who joins during the
// match would get every text at once: the timeline, and the countries,
// ratings, rewards and kills of a full server - over 2,000 characters, too
// much for one of the engine's network messages, and the client's
// connection stalls before the game reaches it: stuck loading.) The first
// text always goes, however long (then nothing more at that moment); what
// doesn't fit waits for the next update, which comes sooner then
// (bLinkBacklog, RefreshLinks), and goes first in it (SendTexts).
function bool TakeBudget(out int Budget, string Value)
{
    if (Budget < LinkBudget && Len(Value) > Budget)
        return false;
    Budget = Max(Budget - Len(Value), 0);
    return true;
}

// The changed texts 0 to N - 1 (LinkText, set from LinkWant) to display
// link i, within Budget (TakeBudget): first the ones that had to wait last
// time (DisplayWaiting), then the rest, each group the most needed first -
// so a text that keeps not fitting behind texts that change all the time
// (the kills, the rewards in a busy fight) still goes at the next update.
function SendTexts(int i, int N, out int Budget)
{
    local TeamBalanceTeams L;
    local int Pass, k, Bit;

    L = DisplayLink[i];
    for (Pass = 0; Pass < 2; Pass++)
    {
        for (k = 0; k < N; k++)
        {
            Bit = 1 << k;
            if (((DisplayWaiting[i] & Bit) != 0) != (Pass == 0))
                continue;
            if (LinkText(L, k) == LinkWant[k])
                DisplayWaiting[i] = DisplayWaiting[i] & ~Bit;
            else if (TakeBudget(Budget, LinkWant[k]))
            {
                SetLinkText(L, k, LinkWant[k]);
                DisplayWaiting[i] = DisplayWaiting[i] & ~Bit;
            }
            else
                DisplayWaiting[i] = DisplayWaiting[i] | Bit;
        }
    }
}

// Text k of a display link: 0 Note, 1 Moved, 2 Asked, 3 Switched, 4
// VotedOff, 5 CapCounts, 6 Countries, 7 Ratings, 8 Rewards, 9 KillCounts,
// then the timeline's: 10 TLStrength, 11 TLSizes, 12 TLCaps, 13 TLMoves, 14
// TLSwitches, 15 TLOnOff, 16 TLJoins, 17 TLLeaves, 18 TLNote.
function string LinkText(TeamBalanceTeams L, int k)
{
    switch (k)
    {
    case 0:  return L.Note;
    case 1:  return L.Moved;
    case 2:  return L.Asked;
    case 3:  return L.Switched;
    case 4:  return L.VotedOff;
    case 5:  return L.CapCounts;
    case 6:  return L.Countries;
    case 7:  return L.Ratings;
    case 8:  return L.Rewards;
    case 9:  return L.KillCounts;
    case 10: return L.TLStrength;
    case 11: return L.TLSizes;
    case 12: return L.TLCaps;
    case 13: return L.TLMoves;
    case 14: return L.TLSwitches;
    case 15: return L.TLOnOff;
    case 16: return L.TLJoins;
    case 17: return L.TLLeaves;
    }
    return L.TLNote;
}

function SetLinkText(TeamBalanceTeams L, int k, string Value)
{
    switch (k)
    {
    case 0:  L.Note = Value;       break;
    case 1:  L.Moved = Value;      break;
    case 2:  L.Asked = Value;      break;
    case 3:  L.Switched = Value;   break;
    case 4:  L.VotedOff = Value;   break;
    case 5:  L.CapCounts = Value;  break;
    case 6:  L.Countries = Value;  break;
    case 7:  L.Ratings = Value;    break;
    case 8:  L.Rewards = Value;    break;
    case 9:  L.KillCounts = Value; break;
    case 10: L.TLStrength = Value; break;
    case 11: L.TLSizes = Value;    break;
    case 12: L.TLCaps = Value;     break;
    case 13: L.TLMoves = Value;    break;
    case 14: L.TLSwitches = Value; break;
    case 15: L.TLOnOff = Value;    break;
    case 16: L.TLJoins = Value;    break;
    case 17: L.TLLeaves = Value;   break;
    default: L.TLNote = Value;
    }
}

// The timeline's numbers to a display (its texts go with the others,
// SendTexts): during the match as it grows, with the clock (TLNow), so
// !teams shows it up to now; when the match is over once more, then
// TLDuration (UpdateLinks, once all of the texts are there). Only what
// changed is sent: the lists change with a join, leave, switch, move or
// capture, the clock every 2 s (RefreshLinks).
function TimelineValues(TeamBalanceTeams L)
{
    local int Peak;

    Peak = -1;    // stayed even: no marker
    if (Abs(TLMaxGap) > TargetPts)
        Peak = TLMaxGapTime;
    if (L.TLEven != int(TargetPts * 2 + 0.5)) L.TLEven = int(TargetPts * 2 + 0.5);
    if (L.TLTol != int(TolPts * 2 + 0.5))     L.TLTol = int(TolPts * 2 + 0.5);
    if (L.TLOvertime != TLOvertime)           L.TLOvertime = TLOvertime;
    if (L.TLPeakTime != Peak)                 L.TLPeakTime = Peak;
    if (L.TLGap != Round(TLGapNow * 10))       L.TLGap = Round(TLGapNow * 10);
    if (L.TLNow != Max(TLLastCheck, 1))       L.TLNow = Max(TLLastCheck, 1);
}

// For the display: the team averages ("" below MinPlayersToShowRatings
// players, as in the chat team line), and with bDisplayRatings every player's
// score (",3=33.7,"). Also the gap line for DisplayNote (LastGapLine). Worked
// out at most once a second (BuildRoster looks up every player's rating).
function TeamScores(out string Avg0, out string Avg1, out string Ratings)
{
    local int i;

    if (Level.TimeSeconds < NextTeamScores)
    {
        Avg0 = LastAvg0;
        Avg1 = LastAvg1;
        Ratings = LastRatings;
        return;
    }
    NextTeamScores = Level.TimeSeconds + 1.0;
    BuildRoster();
    Recompute();
    Avg0 = "";
    Avg1 = "";
    if (N0 + N1 >= MinPlayersToShowRatings && N0 > 0 && N1 > 0)
    {
        Avg0 = Fmt1(Sum0 / N0);
        Avg1 = Fmt1(Sum1 / N1);
    }
    // "Gap 3.0 | Tolerance 4.1", as at the end of the chat team line (none
    // while a team has nobody to compare), "| Red +1 player" with uneven sizes
    LastGapLine = "";
    if (N0 > 0 && N1 > 0)
        LastGapLine = "Gap " $ Fmt1(Abs(SignedGap(Sum0, N0, Sum1, N1))) $ " | Tolerance " $ Fmt1(TolPts) $ SizeTag();
    Ratings = "";
    if (bDisplayRatings)
    {
        Ratings = ",";
        for (i = 0; i < GCtrl.Length; i++)
            Ratings = Ratings $ GCtrl[i].PlayerReplicationInfo.PlayerID $ "=" $ Fmt1(GScore[i]) $ ",";
    }
    LastAvg0 = Avg0;
    LastAvg1 = Avg1;
    LastRatings = Ratings;
}

// The lines for everyone under the players' own: the gap and tolerance (as in
// the chat team line; the display at the end has its own), bots still to come, what happens
// during the match, and the votes to turn balancing off (the red sign after a
// voter's name). With balancing off the teams still show, but nobody is
// moved and nobody can ask to switch.
function string DisplayNote()
{
    local string S;
    local int N, V0, V1, S0, S1;

    if (!Level.Game.bGameEnded && LastGapLine != "")
        S = LastGapLine $ Chr(10);
    N = BotsAtStart();
    if (N == 1)
        S = S $ "+1 bot joins at the start." $ Chr(10);
    else if (N > 1)
        S = S $ "+" $ N $ " bots join at the start." $ Chr(10);
    if (bVotedOff && !OffByAdmin())
        return S $ "Team Balancing is OFF (voted off for this map).";
    if (!BalancingActive())
        return S $ "Team Balancing is OFF.";
    if (bNoMidMatchChanges)
        S = S $ "Mid-match balancing: OFF, no team changes.";
    else if (bMidMatchBalance)
        S = S $ "Mid-match balancing: ON, balanced by rating.";
    else if (bJoinSwaps && bLeaveRebalance)
        S = S $ "Mid-match balancing: Uneven teams (2+ players apart), joins and leaves.";
    else if (bJoinSwaps)
        S = S $ "Mid-match balancing: Uneven teams (2+ players apart) and players who join.";
    else if (bLeaveRebalance)
        S = S $ "Mid-match balancing: Uneven teams (2+ players apart) and players who leave.";
    else
        S = S $ "Mid-match balancing: Uneven teams only (2+ players apart).";
    if (bAllowVoteOff)    // the roster of the last BuildRoster (at most a second old)
    {
        VotePasses(V0, V1, S0, S1);
        if (V0 + V1 > 0)
            S = S $ Chr(10) $ "Votes to turn balancing off: Red " $ V0 $ " of " $ S0 $ ", Blue " $ V1 $ " of " $ S1
                $ " (needs over " $ VoteOffPercent $ "% of each team).";
    }
    return S;
}

// Bots the game adds when the match starts, as DeathMatch.StartMatch does
// (NeedPlayers, at most 16): before the match, MinPlayers and "admin addbots"
// only raise the count, so these bots aren't on the teams yet.
function int BotsAtStart()
{
    local DeathMatch DM;
    local int N;

    DM = DeathMatch(Level.Game);
    if (DM == None || !DM.bWaitingToStartMatch || Level.NetMode == NM_Standalone)
        return 0;
    if (DM.bPlayersVsBots)
        N = Min(16, DM.BotRatio * DM.NumPlayers) - DM.NumBots;
    else
        N = DM.MinPlayers - (DM.NumPlayers + DM.NumBots);
    return Clamp(N, 0, 16);
}

// Players can ask to switch: before the match, while balancing is on.
function bool RequestsOpen()
{
    return bSwitchRequests && BalancingActive() && Level.Game.bWaitingToStartMatch;
}

// Pins and unpins since the last tick (!teams pin, a key bound to
// "TeamsDisplay pin", or !teams while pinned): the player's client keeps the
// pin and reports it, and the player is told which it is now.
function PollPins()
{
    local int i;

    for (i = 0; i < DisplayLink.Length; i++)
    {
        if (DisplayLink[i] == None || DisplayLink[i].PinReports == DisplayPinSeen[i])
            continue;
        DisplayPinSeen[i] = DisplayLink[i].PinReports;
        if (DisplayLink[i].bPinnedNow)
            Tell(DisplayPC[i], "Team display pinning is on.");
        else
            Tell(DisplayPC[i], "Team display pinning is off.");
    }
}

// Spectating during the match, the player's client can show the spectator
// view (TeamBalanceTeamsView.SpectatorView; off until they turn it on, and
// the client keeps that); the first time they spectate during the match
// (or the match starts while they do), how to show it, or how to hide it
// when it is on (the client says which: the link's bSpecViewOn; till then no
// hint). Once a map for each GUID (SpecHintTold): not again when they play
// and spectate again or reconnect, nor for more spectators from the same
// game (a livestream's cameras). None for a player who turned the
// reminders off in the settings window (the link's bNoReminders).
function HintSpecView()
{
    local int i, k;
    local PlayerReplicationInfo PRI;
    local bool bOn;
    local string Key;

    bOn = !Level.Game.bGameEnded && Level.Game.GameReplicationInfo != None
        && Level.Game.GameReplicationInfo.bMatchHasBegun;
    if (!bOn)
        return;
    for (i = 0; i < DisplayLink.Length; i++)
    {
        if (DisplayLink[i] == None || DisplayPC[i] == None || DisplaySpecHint[i] != 0)
            continue;
        PRI = DisplayPC[i].PlayerReplicationInfo;
        if (PRI == None || !PRI.bOnlySpectator || DisplayLink[i].bShow || !DisplayLink[i].bSpecKnown)
            continue;
        DisplaySpecHint[i] = 1;
        if (DisplayLink[i].bNoReminders)
            continue;
        Key = RosterKey(DisplayPC[i]);
        for (k = 0; k < SpecHintTold.Length; k++)
            if (SpecHintTold[k] == Key)
                break;
        if (k < SpecHintTold.Length)
            continue;    // told already on this map
        SpecHintTold[k] = Key;
        if (DisplayLink[i].bSpecViewOn)
            Tell(DisplayPC[i], Cmd("!teams") $ " hides or shows the spectator view.");
        else
            Tell(DisplayPC[i], "Use " $ Cmd("!teams") $ " to display the enhanced spectator view.");
    }
}

// Right-clicks that arrived since the last tick, and players who hid the
// teams after Ready or brought them back (NoteTeamsHidden). A player who hid
// them can't ask to switch (their client keeps the right-click from them).
function PollRequests()
{
    local int i;

    for (i = 0; i < DisplayLink.Length; i++)
    {
        if (DisplayLink[i] == None)
            continue;
        if (DisplayLink[i].bTeamsHidden != DisplayLink[i].bHiddenSeen)
        {
            DisplayLink[i].bHiddenSeen = DisplayLink[i].bTeamsHidden;
            NoteTeamsHidden(DisplayPC[i], DisplayLink[i].bTeamsHidden);
        }
        if (DisplayLink[i].Requests == DisplaySeen[i])
            continue;
        DisplaySeen[i] = DisplayLink[i].Requests;
        if (!DisplayLink[i].bTeamsHidden)
            HandleRequest(DisplayPC[i]);
    }
}

// Before the match a player hid the teams (another left-click once ready;
// they see the moves as during the match: notices and chat), or brought them
// back (!teams, the key). Hidden, their request to switch is dropped: the
// lines that go with it are on the display.
function NoteTeamsHidden(PlayerController PC, bool bHidden)
{
    local int T;

    if (PC == None || PC.PlayerReplicationInfo == None)
        return;
    Log("[TeamBalance] team display: " $ PC.PlayerReplicationInfo.PlayerName
        $ Eval(bHidden, " hid the teams", " shows the teams again"));
    T = TrackIndex(PC.PlayerReplicationInfo.PlayerID);
    if (bHidden && TrkAsk[T] != 0)
    {
        TrkAsk[T] = 0;
        Log("[TeamBalance] " $ PC.PlayerReplicationInfo.PlayerName $ " no longer asks to switch: hid the teams");
        bHintsDirty = true;
    }
}

// A right-click: ask to switch, or cancel. Clicks closer together than
// RequestCooldown are ignored. A click does nothing (the player's line says
// why) when no switch could go through, after a switch by request this map,
// or for a spectator.
function HandleRequest(PlayerController PC)
{
    local PlayerReplicationInfo PRI;
    local int T, i, nWith, nSame;

    if (PC == None || PC.PlayerReplicationInfo == None || !RequestsOpen())
        return;
    PRI = PC.PlayerReplicationInfo;
    T = TrackIndex(PRI.PlayerID);
    if (Level.TimeSeconds - TrkAskTime[T] < RequestCooldown)
        return;
    TrkAskTime[T] = Level.TimeSeconds;
    if (TrkChose[T] != 0 || PRI.bOnlySpectator || PRI.Team == None)
        return;
    if (TrkAsk[T] != 0)
    {
        TrkAsk[T] = 0;
        Log("[TeamBalance] " $ PRI.PlayerName $ " no longer asks to switch");
    }
    else
    {
        PrepareRequests();
        i = RosterIndexOf(PC);
        if (i < 0 || ReqOK[i] == 0 || SwitchChance(i, nWith, nSame) == 0)
            return;
        TrkAsk[T] = 1;
        Log("[TeamBalance] " $ PRI.PlayerName $ " asks to switch to " $ TeamName(1 - PRI.Team.TeamIndex));
    }
    GrantRequests();
    bHintsDirty = true;
}

// How a switch could come about for roster player i (needs PrepareRequests):
// 2 = now, alone (nWith 0) or with players who asked (nWith of them, nSame of
// those on i's team; the smallest such group); 1 = only if one or two more
// players switch too; 0 = no way.
function int SwitchChance(int i, out int nWith, out int nSame)
{
    local int k, Mask, dN, n, s;
    local float dS, G;
    local bool bFound, bSelf;

    nWith = 0;
    nSame = 0;
    for (Mask = 0; Mask < (1 << ReqAsk.Length); Mask++)
    {
        dN = 0;
        dS = 0.0;
        n = 0;
        s = 0;
        bSelf = false;
        AddSwitch(i, dN, dS);
        for (k = 0; k < ReqAsk.Length; k++)
        {
            if ((Mask & (1 << k)) == 0)
                continue;
            if (ReqAsk[k] == i)
                bSelf = true;
            n++;
            if (GTeam[ReqAsk[k]] == GTeam[i])
                s++;
            AddSwitch(ReqAsk[k], dN, dS);
        }
        if (bSelf || !SwitchFits(dN, dS, G))
            continue;
        if (!bFound || n < nWith)
        {
            bFound = true;
            nWith = n;
            nSame = s;
        }
    }
    if (bFound)
        return 2;
    if (FitsWithOthers(i))
        return 1;
    return 0;
}

// Requests that can no longer go through (a player who fitted left or
// switched) are cancelled (needs PrepareRequests; prepares again).
function PruneRequests()
{
    local int k, nWith, nSame;
    local bool bPruned;
    local PlayerReplicationInfo PRI;

    for (k = 0; k < ReqAsk.Length; k++)
    {
        if (SwitchChance(ReqAsk[k], nWith, nSame) != 0)
            continue;
        PRI = GCtrl[ReqAsk[k]].PlayerReplicationInfo;
        TrkAsk[TrackIndex(PRI.PlayerID)] = 0;
        bPruned = true;
        Log("[TeamBalance] " $ PRI.PlayerName $ " no longer asks to switch: no switch fits any more");
    }
    if (bPruned)
        PrepareRequests();
}

// Roster, team sums and the limits for switches by request: sizes at most 1
// apart and the gap within the target - or, if the teams are already further
// apart, no worse than now.
function PrepareRequests()
{
    local int i, T;

    BuildRoster();
    ReqAsk.Length = 0;
    ReqOK.Length = GCtrl.Length;
    for (i = 0; i < GCtrl.Length; i++)
    {
        T = TrackIndex(GCtrl[i].PlayerReplicationInfo.PlayerID);
        ReqOK[i] = 0;
        if (TrkChose[T] == 0 && GCtrl[i].Pawn == None && !IsPending(GCtrl[i]))
            ReqOK[i] = 1;
        if (ReqOK[i] != 0 && TrkAsk[T] != 0 && ReqAsk.Length < MaxAskers)
            ReqAsk[ReqAsk.Length] = i;
    }
    ReqGLim = FMax(TargetPts, Gap());    // Gap() leaves N0, N1, Sum0, Sum1 for SwitchFits
    ReqDLim = Max(1, IAbs(N0 - N1));
}

// Adds roster player i's switch to a change of Red's size (dN) and score sum (dS).
function AddSwitch(int i, out int dN, out float dS)
{
    if (GTeam[i] == 0)
    {
        dN--;
        dS -= GScore[i];
    }
    else
    {
        dN++;
        dS += GScore[i];
    }
}

// The teams after a change of Red's size and score sum (from N0, N1, Sum0,
// Sum1): within the limits of PrepareRequests? G = the gap then.
function bool SwitchFits(int dN, float dS, out float G)
{
    local int A, B;

    A = N0 + dN;
    B = N1 - dN;
    if (A < 1 || B < 1 || IAbs(A - B) > ReqDLim)
        return false;
    G = Abs(SignedGap(Sum0 + dS, A, Sum1 - dS, B));
    return G <= ReqGLim + 0.001;
}

// Everyone who asked is switched if their switches together keep the teams
// even. Every combination of the players who asked is tried (moves, swaps,
// 2-for-1 alike); the biggest group that fits wins, then the smallest gap.
function GrantRequests()
{
    local int k, Mask, Best, BestN, n, dN, nDone, NewTeam, DoneTeam;
    local float dS, G, BestG;
    local string MovedText, Names, Last;

    if (!RequestsOpen())
        return;
    PrepareRequests();
    if (ReqAsk.Length == 0)
        return;
    for (Mask = 1; Mask < (1 << ReqAsk.Length); Mask++)
    {
        n = 0;
        dN = 0;
        dS = 0.0;
        for (k = 0; k < ReqAsk.Length; k++)
            if ((Mask & (1 << k)) != 0)
            {
                n++;
                AddSwitch(ReqAsk[k], dN, dS);
            }
        if (!SwitchFits(dN, dS, G))
            continue;
        if (Best == 0 || n > BestN || (n == BestN && G < BestG))
        {
            Best  = Mask;
            BestN = n;
            BestG = G;
        }
    }
    if (Best == 0)
        return;

    bByRequest = true;
    for (k = 0; k < ReqAsk.Length; k++)
    {
        if ((Best & (1 << k)) == 0)
            continue;
        NewTeam = 1 - GTeam[ReqAsk[k]];
        if (!MovePlayer(ReqAsk[k], NewTeam, MovedText))
            continue;
        nDone++;
        DoneTeam = NewTeam;
        // "A", "A and B", "A, B and C"
        if (Last != "")
        {
            if (Names != "")
                Names = Names $ ", ";
            Names = Names $ Last;
        }
        Last = GCtrl[ReqAsk[k]].PlayerReplicationInfo.PlayerName;
    }
    bByRequest = false;
    if (nDone == 0)
        return;
    MatchMoves += nDone;
    if (Names != "")
        Names = Names $ " and " $ Last;
    else
        Names = Last;
    if (nDone == 1)
        Announce(Names $ " switched to " $ TeamName(DoneTeam) $ " at their own request.", ShortDetails());
    else
        Announce(Names $ " switched teams at their own request.", ShortDetails());
    bHintsDirty = true;
}

// Every player's own line on the display.
function UpdateHints()
{
    local int i;
    local string S;

    bHintsDirty = false;
    NextHints = Level.TimeSeconds + 2.0;
    if (!RequestsOpen())    // e.g. voted off while the teams show
        for (i = 0; i < TrkAsk.Length; i++)
            TrkAsk[i] = 0;
    PrepareRequests();
    PruneRequests();
    GrantRequests();    // the scores may have changed (live ratings)
    PrepareRequests();
    for (i = 0; i < DisplayLink.Length; i++)
    {
        if (DisplayLink[i] == None)
            continue;
        S = HintFor(DisplayPC[i]);
        if (DisplayLink[i].Hint != S)
            DisplayLink[i].Hint = S;
    }
}

// Whether a switch is possible for this player (needs PrepareRequests).
// Lines that say what the AltFire key does start with "[AltFire]": each
// player's display puts their own key there ("[Right-Click]" by default) and
// shows the key in yellow, and "Red" and "Blue" in their team's colour.
// A player waiting is waiting for the other team: with team sizes at most 1
// apart, a switch that has to wait always takes a player from the other team
// back (two players of one team alone would shift the sizes by 4).
function string HintFor(PlayerController PC)
{
    local PlayerReplicationInfo PRI;
    local int i, T, nWith, nSame, Chance;
    local string Other;

    PRI = PC.PlayerReplicationInfo;
    if (!RequestsOpen() || PRI == None || PRI.bOnlySpectator || PRI.Team == None)
        return "";
    T = TrackIndex(PRI.PlayerID);
    if (TrkChose[T] != 0)
        return "You switched to " $ TeamName(PRI.Team.TeamIndex) $ ". One switch per map.";
    i = RosterIndexOf(PC);
    if (i < 0 || ReqOK[i] == 0)
        return "";
    Other = TeamName(1 - GTeam[i]);
    if (TrkAsk[T] != 0)
        return "You asked to switch to " $ Other $ " - Waiting for " $ Other $ " player. [AltFire] to cancel.";
    Chance = SwitchChance(i, nWith, nSame);
    if (Chance == 2 && nWith == 0)
        return "[AltFire] to switch to " $ Other $ ". The teams stay even.";
    if (Chance == 2 && nSame > 0)
        return "Players who asked to switch fit with you."
            $ Chr(10) $ "[AltFire] to switch to " $ Other $ ".";
    if (Chance == 2 && nWith == 1)
        return "A " $ Other $ " player wants to swap teams with you."
            $ Chr(10) $ "[AltFire] to switch to " $ Other $ ".";
    if (Chance == 2)
        return Other $ " players want to swap teams with you."
            $ Chr(10) $ "[AltFire] to switch to " $ Other $ ".";
    if (Chance == 1)
        return "[AltFire] to ask to switch to " $ Other $ ".";
    return "";    // nothing possible: no line (a right-click does nothing either)
}

// Player i and one or two others who could switch: would the teams stay even?
function bool FitsWithOthers(int i)
{
    local int j, l, dN, dN2;
    local float dS, dS2, G;

    for (j = 0; j < GCtrl.Length; j++)
    {
        if (j == i || ReqOK[j] == 0)
            continue;
        dN = 0;
        dS = 0.0;
        AddSwitch(i, dN, dS);
        AddSwitch(j, dN, dS);
        if (SwitchFits(dN, dS, G))
            return true;
        for (l = j + 1; l < GCtrl.Length; l++)
        {
            if (l == i || ReqOK[l] == 0)
                continue;
            dN2 = dN;
            dS2 = dS;
            AddSwitch(l, dN2, dS2);
            if (SwitchFits(dN2, dS2, G))
                return true;
        }
    }
    return false;
}

// A spectator who joins a team gets a stats "connect" line from the game
// (PlayerController.BecomeActivePlayer), but no name line and no team line:
// it changes team with bNewTeam=false, which logs nothing, and the stats
// skipped them while they were spectating. The stats bot then counts them on
// Red whatever team they play on. Write the two lines a normal join gets.
function WatchSpectators()
{
    local Controller C;
    local PlayerReplicationInfo PRI;
    local int i;

    for (i = SpecPRI.Length - 1; i >= 0; i--)    // left the server
        if (SpecPRI[i] == None)
            SpecPRI.Remove(i, 1);
    for (C = Level.ControllerList; C != None; C = C.NextController)
    {
        PRI = C.PlayerReplicationInfo;
        if (PlayerController(C) == None || PRI == None)
            continue;
        for (i = 0; i < SpecPRI.Length; i++)
            if (SpecPRI[i] == PRI)
                break;
        if (PRI.bOnlySpectator)
        {
            if (i == SpecPRI.Length)
                SpecPRI[i] = PRI;
        }
        else if (i < SpecPRI.Length && PRI.Team != None)
        {
            SpecPRI.Remove(i, 1);
            if (bLogSpectatorJoins && Level.Game.GameStats != None)
            {
                Level.Game.GameStats.GameEvent("NameChange", PRI.PlayerName, PRI);
                Level.Game.GameStats.GameEvent("TeamChange", string(PRI.Team.TeamIndex), PRI);
                Log("[TeamBalance] " $ PRI.PlayerName $ " joined " $ TeamName(PRI.Team.TeamIndex)
                    $ " from spectating: stats name and team lines written");
            }
        }
    }
}

// WebAdmin stores a changed setting in the class defaults (and the ini) at
// once, but this running copy read its settings at map start. Copy them again
// so changes apply within a couple of seconds instead of from the next map.
// Only bTopMessages needs a new map (the client package is set up then).
function ReadLiveSettings()
{
    local int i;

    bEnabled                  = default.bEnabled;
    MuWeight                  = default.MuWeight;
    EloWeight                 = default.EloWeight;
    ChatCommandCooldown       = default.ChatCommandCooldown;
    bBalanceOnMatchStart      = default.bBalanceOnMatchStart;
    MinPlayersForBalance      = default.MinPlayersForBalance;
    DefaultUnknownRating      = default.DefaultUnknownRating;
    DefaultUnknownElo         = default.DefaultUnknownElo;
    ToleranceMode             = default.ToleranceMode;
    ToleranceWinChance        = default.ToleranceWinChance;
    TargetWinChance           = default.TargetWinChance;
    Tolerance                 = default.Tolerance;
    TargetGap                 = default.TargetGap;
    MoveCooldown              = default.MoveCooldown;
    bTournamentMode           = default.bTournamentMode;
    bAutoTournamentOnPassword = default.bAutoTournamentOnPassword;
    bChatCommands             = default.bChatCommands;
    bAnnounce                 = default.bAnnounce;
    bLogSightings             = default.bLogSightings;
    bShowRankOnJoin           = default.bShowRankOnJoin;
    bRankAllForEveryone       = default.bRankAllForEveryone;
    MinPlayersToShowRatings   = default.MinPlayersToShowRatings;
    JoinGraceSeconds          = default.JoinGraceSeconds;
    MaxMovesPerPlayer         = default.MaxMovesPerPlayer;
    EndGuardSeconds           = default.EndGuardSeconds;
    GoalGuardCaps             = default.GoalGuardCaps;
    DeferredMoveTimeout       = default.DeferredMoveTimeout;
    bNotifyMoved              = default.bNotifyMoved;
    bCenterMessages           = default.bCenterMessages;
    EscalationFactor          = default.EscalationFactor;
    DeferredSwapTimeout       = default.DeferredSwapTimeout;
    SwapMode                  = default.SwapMode;
    MoveMode                  = default.MoveMode;
    LiveRatingsURL            = default.LiveRatingsURL;    // used from the next map start
    LiveRatingsURL_BR         = default.LiveRatingsURL_BR;
    LiveRatingsURL_TAM        = default.LiveRatingsURL_TAM;
    bNameProtection           = default.bNameProtection;
    LiveNamesURL              = default.LiveNamesURL;    // used from the next map start
    NoticePlace              = default.NoticePlace;    // the links take these over (UpdateLinks)
    BottomNoticeY             = default.BottomNoticeY;
    BottomNoticeFontSize      = default.BottomNoticeFontSize;
    BottomYouNoticeFontSize   = default.BottomYouNoticeFontSize;
    NoticeFontSize            = default.NoticeFontSize;
    YouNoticeFontSize         = default.YouNoticeFontSize;
    NoticeSeconds             = default.NoticeSeconds;
    YouNoticeSeconds          = default.YouNoticeSeconds;
    YouWaitSeconds            = default.YouWaitSeconds;
    ChatSeconds               = default.ChatSeconds;    // 0 <-> more needs a new map if the package is not loaded
    ChatPrefix                = default.ChatPrefix;
    bAllowVoteOff             = default.bAllowVoteOff;
    VoteOffPercent            = default.VoteOffPercent;
    bMixTeams                 = default.bMixTeams;
    HistoryMaps               = default.HistoryMaps;
    HistoryIdleMinutes        = default.HistoryIdleMinutes;
    SpreadMargin              = default.SpreadMargin;
    bLogSpectatorJoins        = default.bLogSpectatorJoins;
    bMidMatchBalance          = default.bMidMatchBalance;
    bJoinSwaps                = default.bJoinSwaps;
    bLeaveRebalance           = default.bLeaveRebalance;
    LeaveWaitSeconds          = default.LeaveWaitSeconds;
    bRefuseUnfairSwitches     = default.bRefuseUnfairSwitches;
    bNoMidMatchChanges        = default.bNoMidMatchChanges;
    IdleSeconds               = default.IdleSeconds;
    bUnevenTotals             = default.bUnevenTotals;
    ExtraPlayerPoints         = default.ExtraPlayerPoints;
    TeamDisplaySeconds        = default.TeamDisplaySeconds;    // 0 <-> more needs a new map (the client package)
    TeamDisplayPerPlayer      = default.TeamDisplayPerPlayer;
    TeamDisplayJoinSeconds    = default.TeamDisplayJoinSeconds;
    bSwitchRequests           = default.bSwitchRequests;
    bCountryFlags             = default.bCountryFlags;
    bDisplayRatings           = default.bDisplayRatings;
    MultiKillsFrom            = default.MultiKillsFrom;
    TeamDisplayPeekSeconds    = default.TeamDisplayPeekSeconds;
    MsgQueued                 = default.MsgQueued;
    MsgMoved                  = default.MsgMoved;
    MsgStays                  = default.MsgStays;
    MsgSwapQueued             = default.MsgSwapQueued;
    MsgSwapped                = default.MsgSwapped;
    MsgBalanced               = default.MsgBalanced;
    MsgEven                   = default.MsgEven;
    MsgOn                     = default.MsgOn;
    MsgOff                    = default.MsgOff;
    MsgYouQueued              = default.MsgYouQueued;
    MsgYouMoved               = default.MsgYouMoved;
    MsgYouStay                = default.MsgYouStay;
    MsgYouSwap                = default.MsgYouSwap;
    MsgNewPlayer              = default.MsgNewPlayer;
    MsgYouNewPlayer           = default.MsgYouNewPlayer;
    MsgYouSwapNew             = default.MsgYouSwapNew;
    FixWebAdminTexts();

    LogSettingChanges();
    UpdateGapLimits();    // the weights or the tolerance settings may have changed

    // Notice wording, sizes and times: only changed values are sent again, so
    // players see the change with the next notice.
    if (MsgSettings != None)
    {
        for (i = 0; i < ArrayCount(MsgSettings.Text); i++)
            MsgSettings.Text[i] = MsgText(i);
        MsgSettings.PublicFontSize = NoticeFontSize;
        MsgSettings.YouFontSize    = YouNoticeFontSize;
        MsgSettings.PublicSeconds  = Max(NoticeSeconds, 1);
        MsgSettings.YouSeconds     = Max(YouNoticeSeconds, 1);
        MsgSettings.Apply();    // server side: chat line and log
    }
    else
    {
        for (i = 0; i < NumMsgTexts; i++)
            class'TeamBalanceMsg_V3.TeamBalanceMessage'.static.SetText(i, MsgText(i));
    }
}

// Built-in wording that changed: an ini that still has the old text (saved
// with every setting) gets the new one. A text an admin wrote stays.
function UpgradeOldTexts()
{
    if (MsgEven != "Teams are even")
        return;
    MsgEven = "Teams are within tolerance";
    default.MsgEven = MsgEven;
    SaveConfig();
    Log("[TeamBalance] notice texts: MsgEven had the old wording, now \"" $ MsgEven $ "\" (saved)");
}

// UT2004's WebAdmin shows a text setting with every space as "&nbsp;", so the
// browser sends non-breaking spaces (character 160) back when the page is
// saved - for every text field on the page, even if only a number was
// changed. The game's fonts draw nothing for them ("Youarenowon Red"). They
// are turned back into spaces here, in the running copy and in the ini.
function FixWebAdminTexts()
{
    local bool bFixed;

    bFixed = FixSpaces(MsgQueued) || bFixed;
    bFixed = FixSpaces(MsgMoved) || bFixed;
    bFixed = FixSpaces(MsgStays) || bFixed;
    bFixed = FixSpaces(MsgSwapQueued) || bFixed;
    bFixed = FixSpaces(MsgSwapped) || bFixed;
    bFixed = FixSpaces(MsgBalanced) || bFixed;
    bFixed = FixSpaces(MsgEven) || bFixed;
    bFixed = FixSpaces(MsgOn) || bFixed;
    bFixed = FixSpaces(MsgOff) || bFixed;
    bFixed = FixSpaces(MsgYouQueued) || bFixed;
    bFixed = FixSpaces(MsgYouMoved) || bFixed;
    bFixed = FixSpaces(MsgYouStay) || bFixed;
    bFixed = FixSpaces(MsgYouSwap) || bFixed;
    bFixed = FixSpaces(MsgNewPlayer) || bFixed;
    bFixed = FixSpaces(MsgYouNewPlayer) || bFixed;
    bFixed = FixSpaces(MsgYouSwapNew) || bFixed;
    bFixed = FixSpaces(ChatPrefix) || bFixed;
    if (!bFixed)
        return;

    // ReadLiveSettings copies the defaults every 2 s: fix those too, then save
    default.MsgQueued       = MsgQueued;
    default.MsgMoved        = MsgMoved;
    default.MsgStays        = MsgStays;
    default.MsgSwapQueued   = MsgSwapQueued;
    default.MsgSwapped      = MsgSwapped;
    default.MsgBalanced     = MsgBalanced;
    default.MsgEven         = MsgEven;
    default.MsgOn           = MsgOn;
    default.MsgOff          = MsgOff;
    default.MsgYouQueued    = MsgYouQueued;
    default.MsgYouMoved     = MsgYouMoved;
    default.MsgYouStay      = MsgYouStay;
    default.MsgYouSwap      = MsgYouSwap;
    default.MsgNewPlayer    = MsgNewPlayer;
    default.MsgYouNewPlayer = MsgYouNewPlayer;
    default.MsgYouSwapNew   = MsgYouSwapNew;
    default.ChatPrefix      = ChatPrefix;
    SaveConfig();
    Log("[TeamBalance] notice texts: WebAdmin saved spaces as non-breaking spaces; turned back into spaces and saved");
}

// True if S had non-breaking spaces (now plain spaces).
static function bool FixSpaces(out string S)
{
    if (InStr(S, Chr(160)) < 0)
        return false;
    S = Repl(S, Chr(160), " ");
    return true;
}

function SlowTimer()
{
    local bool bActive, bStart;
    local int Sig, i;
    local float ActedBefore;

    ReadLiveSettings();
    UpdateChatLinks();
    if (bTeamsPackage && !bDisplay)
    {
        // Links for players who arrived since, and fresh flags, notes and
        // averages for !teams (while the teams show, DisplayTick does this).
        UpdateDisplayLinks();
        UpdateLinks();
    }
    BuildRoster();
    CountVotes();    // players may have joined, left or changed team
    bActive = BalancingActive();
    if (bActive != bWasActive)
    {
        bWasActive = bActive;
        AnnounceOnOff(bActive);
    }

    SampleGap();
    // Players are playing: the history stays (HistoryIdleMinutes).
    if (MatchStartTime > 0.0 && !Level.Game.bGameEnded && GCtrl.Length > 0 && HistoryReady())
        History.Played(NowMinute());
    if (bLogSightings)
        RecordSightings();
    if (bShowRankOnJoin || bChatCommands)
        ShowRanksOnJoin();

    bStart = (bWasWaiting && !Level.Game.bWaitingToStartMatch);
    bWasWaiting = Level.Game.bWaitingToStartMatch;

    if (bStart)
    {
        // Warmup moves are free (nobody has a pawn); don't count them against
        // the match, nor switches made before it.
        for (i = 0; i < TrkMoves.Length; i++)
        {
            TrkMoves[i] = 0;
            TrkOwnSwitch[i] = 0;
        }
        ResetRewards();
        bWarmupOn = UTCompWarmup();    // it starts the match at once; its end restarts it (GameReset)
        MatchStartTime = Level.TimeSeconds;
        MatchMoves     = 0;
        MatchSwaps     = 0;
        MatchCancelled = 0;
        GapSum         = 0.0;
        GapMax         = 0.0;
        GapSamples     = 0;
        LogSettings("match start");
        AnnounceOnOff(bActive);
        LogRatingCoverage();
    }

    ProcessPending();

    if (Level.Game.bGameEnded && MatchStartTime > 0.0 && !bSummaryDone)
    {
        bSummaryDone = true;
        LogMatchSummary();
        SaveLineup();
    }
    if (!bActive || Level.Game.bGameEnded)
    {
        EndLeavePasses();    // none for a leave while balancing was off
        return;
    }

    Sig = RosterSignature();
    BuildRoster();    // ProcessPending may have changed teams
    bUneven = UnevenTeams();
    if (!JoinerOnTeam())
        JoinEscalations = 0;    // only for players who still count as joiners
    if (bStart && bBalanceOnMatchStart)
    {
        RunBalance(true, None);
        LastRecheck = Level.TimeSeconds;
    }
    else if (!bDisplay && !bHolding && !bUneven && LeaveDue > 0.0 && Level.TimeSeconds >= LeaveDue
             && PendCtrl.Length == 0 && Level.TimeSeconds - LastActionTime >= MoveCooldown)
    {
        // A player left LeaveWaitSeconds ago (bLeaveRebalance): one move or
        // swap of anyone, if the gap is over the tolerance. Sizes 2 or more
        // apart are fixed first (next branch), this pass after the cooldown.
        // One switch per player who left: while some are still allowed, the
        // next pass comes once this switch is done (PendCtrl) and the
        // cooldown is over. A pass that switches nobody ends them (within
        // the tolerance, no move would help, or too late in the match).
        bLeavePass = true;
        RunBalance(false, None);
        bLeavePass = false;
        LastRecheck = Level.TimeSeconds;
        LeaveSwitches--;
        if (PendCtrl.Length == 0 || LeaveSwitches <= 0)
            EndLeavePasses();
    }
    else if (!bDisplay && !bHolding    // the team display balances, once it shows (DisplayTick)
             && (bUneven    // sizes 2 or more apart: act now, no cooldown
                 || (SkillChecksNow()
                     && (Sig != LastSig || Level.TimeSeconds - LastRecheck >= RecheckInterval)
                     && Level.TimeSeconds - LastActionTime >= MoveCooldown)))
    {
        RunBalance(false, None);
        LastRecheck = Level.TimeSeconds;
    }
    else if (!bDisplay && !bHolding && bJoinSwaps && !SkillChecksNow() && JoinerOnTeam()
             && (Sig != LastSig || Level.TimeSeconds - LastRecheck >= RecheckInterval)
             && Level.TimeSeconds - LastActionTime >= MoveCooldown)
    {
        // Mid-match balancing off: a pass only for a player who joined, who
        // may be swapped with one player (FindBestAction). Over the
        // escalation gap, one pass per player who joined may switch anyone
        // (EscalatesAt): the joiner alone can't even out an extra player.
        ActedBefore = LastActionTime;
        bJoinerPass = true;
        RunBalance(false, None);
        bJoinerPass = false;
        if (bEscalated && LastActionTime != ActedBefore)
            JoinEscalations--;
        LastRecheck = Level.TimeSeconds;
    }
    LastSig = Sig;
}

// A player who joined during the match lately (IsNewPlayer) is on a team, so
// bJoinSwaps may swap them. Uses the roster as built last.
function bool JoinerOnTeam()
{
    local int i;

    for (i = 0; i < GCtrl.Length; i++)
        if (IsNewPlayer(GCtrl[i]))
            return true;
    return false;
}

// Balancing by skill (the team gap) right now: always before the match, and
// during it only with bMidMatchBalance. Team sizes 2 or more apart are fixed
// either way.
function bool SkillChecksNow()
{
    return bMidMatchBalance || Level.Game.bWaitingToStartMatch;
}

// The map is changing: a match cut short (map vote, admin) still counts as a
// line-up for mixing.
function ServerTraveling(string URL, bool bItems)
{
    TravelURL = URL;
    bTravelLineup = !bLineupSaved;
    SaveLineup();
    bTravelLineup = bTravelLineup && bLineupSaved;
    Super.ServerTraveling(URL, bItems);
}

const TravelNoteDelay = 10.0;   // seconds after a failed map change before everyone is told (they are reconnecting)

// A map change failed - a map name that doesn't exist ("admin map
// CTF-Nope"), or a map whose packages are missing. The game had already sent
// everyone off to travel (they reconnect to this map) and ended its stats
// log; the engine stays on this map, but the game's LevelInfo.bLevelChange
// stays set (LevelInfo.ServerTravel sets it, nothing clears it), and while
// it is, Pawn.Died does nothing: shots hit, but no one dies, and the match
// can't go on. Cleared here (the first Timer after it: a quarter second), so
// it can. The line-up saved for the change is taken back unless the match is
// over (saved again when the map really ends), and everyone is told why
// they reconnected (TellTravelFailed).
function TravelFailed()
{
    local int i;

    Level.bLevelChange = false;
    i = InStr(TravelURL, "?");    // the map's name only, without the options after it
    if (i >= 0)
        TravelFailMap = Left(TravelURL, i);
    else
        TravelFailMap = TravelURL;
    Log("[TeamBalance] map change to " $ TravelFailMap $ " failed: the match goes on here (the game's stats log for this map has ended)");
    if (bTravelLineup && !Level.Game.bGameEnded && History != None)
    {
        History.UndoLineup();
        bLineupSaved = false;
    }
    bTravelLineup = false;
    TravelURL = "";
    TravelFailedAt = Level.TimeSeconds;
}

// Everyone told, once they are back: the map change failed (TravelFailed).
function TellTravelFailed()
{
    local Controller C;
    local string S;

    TravelFailedAt = 0.0;
    if (TravelFailMap == "")
        S = "The map change failed: the server can't load the map.";
    else
        S = "The map change to " $ TravelFailMap $ " failed: the server can't load it.";
    for (C = Level.ControllerList; C != None; C = C.NextController)
        if (PlayerController(C) != None)
            Tell(PlayerController(C), S, Chr(10) $ "The match goes on.");
}

// This map's teams, for MixTeams on the next maps. Only once the match ran.
function SaveLineup()
{
    if (bLineupSaved || MatchStartTime <= 0.0 || !HistoryReady())
        return;
    bLineupSaved = true;
    BuildRoster();
    History.AddLineup(GKey, GTeam, HistoryMaps, NowMinute());
}

// True if there is a history; first forgets it if nobody played for
// HistoryIdleMinutes (players start fresh after a break, usually a day).
function bool HistoryReady()
{
    if (History == None)
        return false;
    if (History.Expire(NowMinute(), HistoryIdleMinutes))
        Log("[TeamBalance] history cleared: no play for " $ HistoryIdleMinutes $ " minutes or more");
    return true;
}

// Minutes since 1970-01-01 by the server clock (TeamBalanceHistory.LastPlayed).
function int NowMinute()
{
    return (DaysFromCivil(Level.Year, Level.Month, Level.Day) * 24 + Level.Hour) * 60 + Level.Minute;
}

// Days since 1970-01-01 (H. Hinnant's days_from_civil).
static function int DaysFromCivil(int Y, int M, int D)
{
    local int Era, Yoe, Doy;

    if (M <= 2)
        Y--;
    Era = Y / 400;
    Yoe = Y - Era * 400;
    if (M > 2) Doy = (153 * (M - 3) + 2) / 5 + D - 1;
    else       Doy = (153 * (M + 9) + 2) / 5 + D - 1;
    return Era * 146097 + Yoe * 365 + Yoe / 4 - Yoe / 100 + Doy - 719468;
}

function int RosterSignature()
{
    local int i, Sig;

    Sig = GCtrl.Length * 1000;
    for (i = 0; i < GCtrl.Length; i++)
        if (GCtrl[i] != None && GCtrl[i].PlayerReplicationInfo != None)
            Sig += GCtrl[i].PlayerReplicationInfo.PlayerID;
    return Sig;
}

//=============================================================================
// Roster + scores
//=============================================================================
// A player the server is taking out: kicked or banned, they keep their
// controller and their team until the connection has closed, which can take
// most of a minute after a ban (the engine marks it bPendingDestroy).
// Gone for the balancer at once: not on the roster, nobody to switch with,
// their leave noted (WatchTeams).
function bool BeingRemoved(Controller C)
{
    return C == None || C.bDeleteMe || (PlayerController(C) != None && PlayerController(C).bPendingDestroy);
}

function int BuildRoster()
{
    local Controller C;
    local PlayerController PC;
    local int n;

    GCtrl.Length  = 0;
    GScore.Length = 0;
    GTeam.Length  = 0;
    GKey.Length   = 0;

    for (C = Level.ControllerList; C != None; C = C.NextController)
    {
        PC = PlayerController(C);
        if (PC == None || PC.PlayerReplicationInfo == None || BeingRemoved(PC))
            continue;
        if (PC.PlayerReplicationInfo.bOnlySpectator || PC.PlayerReplicationInfo.bBot)
            continue;
        if (PC.PlayerReplicationInfo.Team == None)
            continue;

        n = GCtrl.Length;
        TrackIndex(PC.PlayerReplicationInfo.PlayerID);   // remembers when we first saw them
        GCtrl[n]  = C;
        GTeam[n]  = PC.PlayerReplicationInfo.Team.TeamIndex;
        GScore[n] = ScoreFor(PC);
        GKey[n]   = RosterKey(C);
    }
    return GCtrl.Length;
}

// Who a player is in the history (moves, line-ups): their GUID.
function string RosterKey(Controller C)
{
    if (PlayerController(C) == None)
        return "";
    return Locs(PlayerController(C).GetPlayerIDHash());
}

// GRecent: how often each roster player was switched on this map and the
// HistoryMaps maps before it.
function NoteRecent()
{
    local int i;
    local bool bReady;

    bReady = HistoryReady();
    GRecent.Length = GCtrl.Length;
    for (i = 0; i < GCtrl.Length; i++)
    {
        GRecent[i] = 0;
        if (bReady && GKey[i] != "")
            GRecent[i] = History.RecentMoves(GKey[i], HistoryMaps);
    }
}

function float ScoreFor(PlayerController PC)
{
    local string Hash;
    local float Elo, Mu, Sigma, Rating;

    Hash = Locs(PC.GetPlayerIDHash());
    if (!LookupRating(Hash, Elo, Mu, Sigma, Rating))
        NoteUnknown(Hash, PC.PlayerReplicationInfo.PlayerName);
    return MetricScore(Elo, Mu);
}

function bool LookupRating(string Hash, out float Elo, out float Mu, out float Sigma, out float Rating)
{
    local int i;

    for (i = 0; i < CacheGuid.Length; i++)
    {
        if (CacheGuid[i] == Hash)
        {
            Elo = CacheElo[i];  Mu = CacheMu[i];
            Sigma = CacheSigma[i];  Rating = CacheRating[i];
            if (!AtDefault(Mu, Sigma) || Elo > 0.0)
                return true;
            break;    // at the bot's starting values, no Elo: not rated yet, scored as unknown
        }
    }
    // Unknown GUID, or not rated yet: the unknown-player settings.
    Mu     = DefaultUnknownRating;
    Sigma  = NewPlayerSigma;
    Elo    = DefaultUnknownElo;
    Rating = Mu - 3.0 * Sigma;
    return false;
}

function NoteUnknown(string Hash, string PlayerName)
{
    local int i;

    if (Hash == "")
        return;
    for (i = 0; i < UnknownGuid.Length; i++)
        if (UnknownGuid[i] == Hash)
            return;
    UnknownGuid[UnknownGuid.Length] = Hash;
    for (i = 0; i < CacheGuid.Length; i++)
        if (CacheGuid[i] == Hash)
        {
            Log("[TeamBalance] unrated GUID " $ Hash $ " (" $ PlayerName $ ") - at the stats bot's starting values, using default rating");
            return;
        }
    Log("[TeamBalance] unknown GUID " $ Hash $ " (" $ PlayerName $ ") - using default rating");
}

// ---- the one place that turns bot data into a balancing score ------------
// Mu is OpenSkill's best estimate of a player's skill. The file's Rating
// (mu - 3 sigma) is a cautious leaderboard number that counts players with
// few rated matches far too low, so balancing does not use it (see v1.1.2).
function float MetricScore(float Elo, float Mu)
{
    return MuWeight * Mu + EloWeight * Elo;
}

//=============================================================================
// Team math (works on the GTeam / GScore arrays)
//=============================================================================
function Recompute()
{
    local int i;

    Sum0 = 0.0;  Sum1 = 0.0;  N0 = 0;  N1 = 0;
    for (i = 0; i < GTeam.Length; i++)
    {
        if (GTeam[i] == 0) { Sum0 += GScore[i]; N0++; }
        else               { Sum1 += GScore[i]; N1++; }
    }
}

// The gap between the teams, either way round (SignedGap). Leaves N0, N1,
// Sum0 and Sum1 for the teams as they are now.
function float Gap()
{
    Recompute();
    return Abs(SignedGap(Sum0, N0, Sum1, N1));
}

// Red's lead over Blue in score points per player. Even sizes: the difference
// of the averages. Uneven sizes (bUnevenTotals): the difference of the team
// totals per player of an average-sized team, which is the same thing when
// the sizes are even. An extra player counts with their own score plus
// ExtraPts, so the bigger team needs the lower average. In the 2025-26 logs a
// team with one player more won 79% when the averages were within the
// tolerance (see v1.2.0), and 65% when the totals alone were even; the totals
// plus 13.4 points per extra player fit best (see v1.3.2). With an empty
// team: the other team's average, as before.
function float SignedGap(float S0, int Num0, float S1, int Num1)
{
    local float A0, A1;

    if (bUnevenTotals && Num0 != Num1 && Num0 > 0 && Num1 > 0)
        return (S0 - S1 + ExtraPts * (Num0 - Num1)) / (0.5 * (Num0 + Num1));
    if (Num0 > 0) A0 = S0 / Num0;
    if (Num1 > 0) A1 = S1 / Num1;
    return A0 - A1;
}

// With uneven sizes (and bUnevenTotals), a second chat line under the team
// line, so a small gap between very different averages makes sense: "Red has
// +1 player, Blue's average boosted." Starts with a line break.
function string SizeNote()
{
    local int D;

    Recompute();
    D = N0 - N1;
    if (!bUnevenTotals || D == 0 || N0 == 0 || N1 == 0)
        return "";
    if (D > 0)
        return Chr(10) $ "Red has +" $ D $ PlayerWord(D) $ ", Blue's average boosted.";
    return Chr(10) $ "Blue has +" $ (-D) $ PlayerWord(-D) $ ", Red's average boosted.";
}

// The same for the team display's gap line: " | Red +1 player".
function string SizeTag()
{
    local int D;

    Recompute();
    D = N0 - N1;
    if (!bUnevenTotals || D == 0 || N0 == 0 || N1 == 0)
        return "";
    if (D > 0)
        return " | Red +" $ D $ PlayerWord(D);
    return " | Blue +" $ (-D) $ PlayerWord(-D);
}

static function string PlayerWord(int N)
{
    if (N == 1)
        return " player";
    return " players";
}

// !balance while a queued switch is still waiting: say which one.
function string WaitingText()
{
    local string S;

    if (PendCtrl[0] == None || PendCtrl[0].PlayerReplicationInfo == None)
        return "A team switch is already waiting. No other change until it is done.";
    S = PendCtrl[0].PlayerReplicationInfo.PlayerName;
    if (PendPartner[0] != None && PendPartner[0].PlayerReplicationInfo != None)
        return "A swap is already waiting (" $ S $ " and "
            $ PendPartner[0].PlayerReplicationInfo.PlayerName $ "). No other change until it is done.";
    return "A move is already waiting (" $ S $ " to " $ TeamName(PendTeam[0]) $ "). No other change until it is done.";
}

// Team sizes 2 or more apart (e.g. 5 v 2, or 2 v 0): unfair whatever the
// averages say. Fixed at once - a living player is taken out (never a flag
// carrier) - with no cooldown, also late in the match, below
// MinPlayersForBalance and past MaxMovesPerPlayer. (With an empty team nobody
// can even be killed, so a switch at the next death would never come.)
// Uses the roster as built last.
function bool UnevenTeams()
{
    Recompute();
    return IAbs(N0 - N1) >= 2;
}

function int IAbs(int V)
{
    if (V < 0) return -V;
    return V;
}

function int TrackIndex(int PlayerID)
{
    local int i;

    for (i = 0; i < TrkID.Length; i++)
        if (TrkID[i] == PlayerID)
            return i;
    i = TrkID.Length;
    TrkID[i]    = PlayerID;
    TrkJoin[i]  = Level.TimeSeconds;
    TrkMoves[i] = 0;
    TrkWarm[i]  = 0;
    TrkTimedOut[i] = 0;
    TrkOwnSwitch[i] = 0;
    TrkRankShown[i] = 0;
    TrkVoteOff[i] = 0;
    TrkVoteTime[i] = -10000.0;
    TrkAsk[i] = 0;
    TrkChose[i] = 0;
    TrkSwapFor[i] = -1;
    TrkSwapAt[i] = -10000.0;
    TrkAskTime[i] = -10000.0;
    TrkCountry[i] = "";
    TrkCountryDone[i] = 0;
    TrkSpree[i] = 0;
    TrkChain[i] = 0;
    TrkLastKill[i] = -10000.0;
    TrkHeads[i] = 0;
    TrkRewards[i] = "";
    TrkActive[i] = Level.TimeSeconds;
    TrkIdleSeen[i] = -10000.0;
    TrkYaw[i] = 0;
    TrkPitch[i] = 0;
    TrkFire[i] = 0.0;
    TrkPawn[i] = None;
    TrkIdleWarned[i] = 0;
    return i;
}

function bool IsPending(Controller C)
{
    local int i;

    for (i = 0; i < PendCtrl.Length; i++)
        if (PendCtrl[i] == C || PendPartner[i] == C)
            return true;
    return false;
}

// C is waiting to be moved alone (a queued move, not one half of a swap).
function bool IsPendingMove(Controller C)
{
    local int i;

    for (i = 0; i < PendCtrl.Length; i++)
        if (PendCtrl[i] == C && PendPartnerTeam[i] < 0)
            return true;
    return false;
}

function int RosterIndexOf(Controller C)
{
    local int i;

    for (i = 0; i < GCtrl.Length; i++)
        if (GCtrl[i] == C)
            return i;
    return -1;
}

// During the match: C, seen on Team after the other one without the
// balancer moving them (WatchTeams), switched teams themselves. A fair
// switch - the team sizes still at most 1 apart, and the gap within the
// tolerance or no bigger than before it - is theirs to keep: for the rest of
// the map the balancer moves others first (TrkOwnSwitch, Movable), and them
// only if nobody else will do. An unfair one (onto the bigger team, or past
// the tolerance and making the gap bigger) is not protected, so the balancer
// may move them straight back. Only players it balances count (no bots outside
// the test build).
function NoteOwnSwitch(Controller C, int Team)
{
    local int T, i;
    local float GapAfter, GapBefore;
    local bool bFair;

    BuildRoster();
    i = RosterIndexOf(C);
    if (i < 0)
        return;
    T = TrackIndex(C.PlayerReplicationInfo.PlayerID);
    GTeam[i] = 1 - Team;    // as before the switch
    GapBefore = Gap();
    GTeam[i] = Team;
    GapAfter = Gap();       // last: N0, N1 are the sizes now
    bFair = !UnevenTeams() && (GapAfter <= TolPts || GapAfter <= GapBefore + 0.01);
    TrkOwnSwitch[T] = byte(bFair);
    Log("[TeamBalance] own switch: " $ C.PlayerReplicationInfo.PlayerName $ " to " $ TeamName(Team) $ " (" $ N0
        $ " v " $ N1 $ ", gap " $ Fmt1(GapBefore) $ " -> " $ Fmt1(GapAfter) $ ", tolerance " $ Fmt1(TolPts) $ "): "
        $ Eval(bFair, "fair, others are moved first this map", "not fair, may be moved back"));
}

// The game's ChangeTeam has just put PRI's player on NewTeam and is telling
// everyone "X is now on Blue." (TeamBalanceBH, at the first receiver). With
// bRefuseUnfairSwitches, during the match, a switch from the other team that
// would make the teams unfair (NoteOwnSwitch's rule: sizes 2 or more apart,
// or the gap over the tolerance and bigger than before) is undone here,
// before the game kills the pawn for it (ServerChangeTeam does that only if
// the team really changed): back on their team, alive, and told why.
// Always let through: a switch that brings the sizes closer, a move the
// balancer is waiting to make anyway (IsPendingMove), and below
// MinPlayersForBalance any that keeps the sizes at most 1 apart. One half of
// a swap that is waiting is judged like any switch: alone it can tip the
// teams, and if it goes through, the balancer makes only the other half
// (ProcessDeferred). Not in UTComp's warmup or while balancing is off. The
// balancer's own switches never come here (TeamBalanceBH: MovingPRI). True
// when refused: the BH holds the game's line back. The game writes its stats
// team line right after this; the corrected one follows next tick (Tick).
// Another mod's ChangeTeam for a player looks the same and is judged the
// same way.
function bool RefuseSwitch(PlayerReplicationInfo PRI, TeamInfo NewTeam)
{
    local Controller C;
    local TeamGame TG;
    local int i, Team, R0, R1;
    local float GapBefore, GapAfter;
    local string Why;

    if (PRI == JudgedPRI && Level.TimeSeconds == JudgedTime)
        return false;    // judged at an earlier receiver, and let through
    JudgedPRI = PRI;
    JudgedTime = Level.TimeSeconds;
    TG = TeamGame(Level.Game);
    C = Controller(PRI.Owner);
    if (!bRefuseUnfairSwitches || TG == None || C == None || Level.Game.bWaitingToStartMatch
        || Level.Game.bGameEnded || !BalancingActive() || ChangesFrozen() || (bWarmupOn && !bWarmupReset)
        || IsPendingMove(C))
        return false;
    Team = NewTeam.TeamIndex;
    if (Team < 0 || Team > 1 || TG.Teams[1 - Team] == None)
        return false;
    // a switch: on the other team at the last check (WatchTeams), not a joiner
    for (i = 0; i < TLPID.Length; i++)
        if (TLPID[i] == PRI.PlayerID)
            break;
    if (i == TLPID.Length || TLTeam[i] != 1 - Team)
        return false;
    BuildRoster();
    i = RosterIndexOf(C);
    if (i < 0)
        return false;
    GTeam[i] = 1 - Team;    // as before the switch
    GapBefore = Gap();
    R0 = N0;
    R1 = N1;
    GTeam[i] = Team;
    GapAfter = Gap();       // N0, N1: the sizes after it
    if (IAbs(N0 - N1) < IAbs(R0 - R1))
        return false;
    if (IAbs(N0 - N1) >= 2)
        Why = TeamName(Team) $ " would have " $ IAbs(N0 - N1) $ " players more than " $ TeamName(1 - Team) $ ".";
    else if (GCtrl.Length >= MinPlayersForBalance && GapAfter > TolPts && GapAfter > GapBefore + 0.01)
        Why = "The gap would be " $ Fmt1(GapAfter) $ " (now " $ Fmt1(GapBefore) $ ", tolerance " $ Fmt1(TolPts) $ ").";
    else
        return false;
    // The game took them off the old team (its size only) and added them to
    // the new one: undo both.
    NewTeam.RemoveFromTeam(C);
    TG.Teams[1 - Team].AddToTeam(C);
    GTeam[i] = 1 - Team;
    FixPRI[FixPRI.Length] = PRI;
    Enable('Tick');
    // Judged again if they try once more in this tick (a key bound to two
    // switches): the shortcut above is only for receivers of a switch let through.
    JudgedPRI = None;
    Log("[TeamBalance] own switch refused: " $ PRI.PlayerName $ " to " $ TeamName(Team) $ " (" $ R0 $ " v " $ R1
        $ " -> " $ N0 $ " v " $ N1 $ ", gap " $ Fmt1(GapBefore) $ " -> " $ Fmt1(GapAfter) $ ", tolerance "
        $ Fmt1(TolPts) $ "): stays on " $ TeamName(1 - Team));
    if (PlayerController(C) != None)
        Tell(PlayerController(C), "Your switch to " $ TeamName(Team) $ " was refused.", Chr(10) $ Why);
    return true;
}

// The stats team line of each switch refused since the last tick
// (RefuseSwitch): the game wrote the player on the new team after they were
// put back, so OLStats and the stats bot would credit them to it.
function Tick(float DeltaTime)
{
    local int i;

    for (i = 0; i < FixPRI.Length; i++)
        if (FixPRI[i] != None && FixPRI[i].Team != None && Level.Game.GameStats != None)
            Level.Game.GameStats.GameEvent("TeamChange", string(FixPRI[i].Team.TeamIndex), FixPRI[i]);
    FixPRI.Length = 0;
    Disable('Tick');
}

// Every actor's Reset(), passed on by TeamBalanceRules. With UTComp's warmup
// on, its end is one: the match restarts, so its counts start again - the
// moves and own switches (as at a match start), the rewards, and the teams
// noted afresh (no joins or switches from the warmup). Only that first one:
// a round-based game resets each round, and the match's counts carry on.
function GameReset()
{
    local int i;

    if (bWarmupReset || !(bWarmupOn || UTCompWarmup()))
        return;
    bWarmupReset = true;
    for (i = 0; i < TrkMoves.Length; i++)
    {
        TrkMoves[i] = 0;
        TrkOwnSwitch[i] = 0;
    }
    ResetRewards();
    TLPID.Length = 0;
    TLTeam.Length = 0;
    TLName.Length = 0;
    bTeamsNoted = false;
    EndLeavePasses();
    Log("[TeamBalance] UTComp's warmup is over: the match's moves, own switches and rewards start again");
}

// bAnyone = true at match start / warmup, when escalated, or when fixing a team-size gap.
function bool Movable(int i, bool bAnyone)
{
    local int T, Cap;

    if (GCtrl[i] == None || GCtrl[i].PlayerReplicationInfo == None)
        return false;
    if (GCtrl[i].PlayerReplicationInfo.HasFlag != None)   // never queue a flag carrier
        return false;
    if (IsPending(GCtrl[i]))
        return false;
    for (T = 0; T < PassMoved.Length; T++)    // moved in this pass already (else "A to Red, A to Blue")
        if (PassMoved[T] == GCtrl[i])
            return false;
    T = TrackIndex(GCtrl[i].PlayerReplicationInfo.PlayerID);
    if (TrkIdleWarned[T] != 0 && Level.TimeSeconds - TrkIdleSeen[T] <= 1.0)    // about to be moved to spectators (WatchIdle)
        return false;
    Cap = MaxMovesPerPlayer;
    if (bEscalated)
        Cap++;
    // Before the match, moves are free (the counts start again at the start),
    // so the limit is for the match only; preferring others still applies.
    if (TrkMoves[T] >= Cap && !bUneven && !bAdminCheck && !Level.Game.bWaitingToStartMatch)
        return false;
    if (bPreferOthers && (TrkTimedOut[T] != 0 || TrkOwnSwitch[T] != 0
        || (TrkMoves[T] > 0 && (!bMoveAgain || TrkChose[T] != 0))
        || (bStartPass && TrkWarm[T] != 0)))
        return false;
    if (!bAnyone && Level.TimeSeconds - TrkJoin[T] > JoinGraceSeconds)
        return false;
    return true;
}

function int CountMovable(bool bAnyone)
{
    local int i, n;

    for (i = 0; i < GCtrl.Length; i++)
        if (Movable(i, bAnyone))
            n++;
    return n;
}

// True when moving people would be unwelcome: overtime, last minutes of a
// timed match, or a team one capture from the goal score.
function bool NearEnd()
{
    local GameReplicationInfo GRI;
    local int i;

    if (Level.Game.bOverTime)
        return true;
    GRI = Level.Game.GameReplicationInfo;
    if (GRI == None)
        return false;
    if (EndGuardSeconds > 0 && GRI.TimeLimit > 0 && GRI.RemainingTime < EndGuardSeconds)
        return true;
    if (GoalGuardCaps > 0 && GRI.GoalScore > 0)
    {
        for (i = 0; i < 2; i++)
            if (GRI.Teams[i] != None && GRI.GoalScore - GRI.Teams[i].Score <= GoalGuardCaps)
                return true;
    }
    return false;
}

// Finds the best move (and, at match start/warmup or when escalated, the best swap).
// Size rule: teams must stay within 1 player of each other.
// bJoinSwaps: during the match, a player who joined lately (IsNewPlayer) may
// also be swapped with anyone movable on the other team. Under team totals a
// joiner tips the gap whichever team they join (or they can only fill the
// smaller team), so moving the joiner alone would rarely help.
// bLeavePass (bLeaveRebalance): after a leave, anyone may be moved or swapped
// (one switch a pass; one pass per player who left).
function bool FindBestAction(float GapNow, bool bFull, out int BestA, out int BestB)
{
    local int i, j, D0, D, Best;
    local float G, Limit;
    local bool bOpen, bJoinSwap;

    Recompute();
    NoteRecent();
    ClearCandidates();
    D0 = IAbs(N0 - N1);
    bOpen = (bFull || bEscalated || bLeavePass || bAdminCheck || D0 > 1);
    bJoinSwap = (bJoinSwaps && !bFull && !bEscalated && !bLeavePass && !bAdminCheck);
    if (D0 > 1)     Limit = 100000.0;         // size problem: any fixing move will do
    else if (bFull) Limit = GapNow - 0.05;    // match start: any real improvement
    else            Limit = GapNow * 0.75;    // mid-match: must cut the gap by 25%+

    // single moves
    for (i = 0; i < GCtrl.Length; i++)
    {
        if (!Movable(i, bOpen)) continue;
        if (bJoinerPass && !bEscalated && !IsNewPlayer(GCtrl[i])) continue;    // not someone there before the match
        GTeam[i] = 1 - GTeam[i];
        G = Gap();
        D = IAbs(N0 - N1);
        GTeam[i] = 1 - GTeam[i];
        if (D > 1 && D >= D0) continue;
        if (G < Limit) AddCandidate(i, -1, G);
    }

    // swaps: match start / warmup (immediate), escalated, after a leave, an
    // admin's !balance, or a joiner with anyone (bJoinSwap); mid-match they
    // wait for SwapMode
    if ((bFull || bEscalated || bLeavePass || bAdminCheck || bJoinSwap) && D0 <= 1)
    {
        for (i = 0; i < GCtrl.Length; i++)
        {
            if (GTeam[i] != 0 || !Movable(i, true)) continue;
            for (j = 0; j < GCtrl.Length; j++)
            {
                if (GTeam[j] != 1 || !Movable(j, true)) continue;
                if (bJoinSwap && !IsNewPlayer(GCtrl[i]) && !IsNewPlayer(GCtrl[j])) continue;
                GTeam[i] = 1;  GTeam[j] = 0;
                G = Gap();
                GTeam[i] = 0;  GTeam[j] = 1;
                if (G < Limit) AddCandidate(i, j, G);
            }
        }
    }

    Recompute();
    Best = PickCandidate();
    if (Best < 0)
        return false;
    BestA = CandA[Best];
    BestB = CandB[Best];
    return true;
}

function ClearCandidates()
{
    CandA.Length   = 0;
    CandB.Length   = 0;
    CandG.Length   = 0;
    CandMax.Length = 0;
    CandSum.Length = 0;
    CandCost.Length = 0;
}

// A move (B = -1) or swap that would leave gap G. Needs NoteRecent.
function AddCandidate(int A, int B, float G)
{
    local int n;

    n = CandA.Length;
    CandA[n]   = A;
    CandB[n]   = B;
    CandG[n]   = G;
    CandMax[n] = GRecent[A];
    CandSum[n] = GRecent[A];
    if (B >= 0)
    {
        CandMax[n] = Max(GRecent[A], GRecent[B]);
        CandSum[n] += GRecent[B];
    }
}

// Spreading moves over players: of the candidates whose gap is within
// SpreadMargin of the smallest, the one whose players were switched least in
// this map and the last HistoryMaps (its most-switched player first, then all of them
// together), then the smallest gap. With nobody switched lately this is
// simply the smallest gap; on a tie the first found (single moves come
// before swaps).
function int PickCandidate()
{
    local int k, Best;
    local float Least;

    if (CandG.Length == 0)
        return -1;
    Least = CandG[0];
    for (k = 1; k < CandG.Length; k++)
        Least = FMin(Least, CandG[k]);
    Best = -1;
    for (k = 0; k < CandG.Length; k++)
    {
        if (CandG[k] > Least + FMax(SpreadPts, 0.0))
            continue;
        if (Best < 0 || SpreadsBetter(k, Best))
            Best = k;
    }
    return Best;
}

function bool SpreadsBetter(int k, int Best)
{
    if (CandMax[k] != CandMax[Best])
        return CandMax[k] < CandMax[Best];
    if (CandSum[k] != CandSum[Best])
        return CandSum[k] < CandSum[Best];
    return CandG[k] < CandG[Best];
}

// Actually switches a player's team. Callers make sure it is a good moment
// (dead/awaiting respawn, or match start/warmup).
function bool ExecuteMove(Controller C, int NewTeam, out string MovedText)
{
    local int T, YouSwitch;
    local TeamGame TG;
    local bool bOldRule, bChanged;
    local PlayerReplicationInfo P2;

    if (C == None || C.PlayerReplicationInfo == None)
        return false;
    // Never switch a live pawn: the game would have to kill it, and that is
    // logged as a suicide (K line with no killer, -1 self_frag). Live players
    // are queued instead and switched at their next death.
    if (C.Pawn != None)
        return false;
    // The stock "join the smaller team" rule would refuse a move onto an
    // equal-sized team (first half of a swap). Lift it for this call only, so
    // players keep it, and it is never saved to UT2004.ini as off.
    TG = TeamGame(Level.Game);
    if (TG != None)
    {
        bOldRule = TG.bPlayersBalanceTeams;
        TG.bPlayersBalanceTeams = false;
    }
    // The game says "X is now on Blue." in chat for every team change; our own
    // announcement says the same, so TeamBalanceBH holds the game's line back
    // (only when everyone gets ours, bAnnounce). It also never takes this
    // switch for one of the player's own (RefuseSwitch).
    MovingPRI = C.PlayerReplicationInfo;
    bChanged = Level.Game.ChangeTeam(C, NewTeam, false);
    MovingPRI = None;
    if (TG != None)
        TG.bPlayersBalanceTeams = bOldRule;
    if (!bChanged)
        return false;
    // Send the new team to every client now. The game sends a player's info
    // only once a second, and a pawn that reaches a client before it keeps
    // the old team's look (team skin, UTComp's teammate/enemy colours) for
    // its whole life: the game sets that from the team only once.
    C.PlayerReplicationInfo.NetUpdateTime = Level.TimeSeconds - 1;
    // Stock code logs this only for new joiners (bNewTeam=true); do it ourselves
    // so OLStats / the stats bot see the move. GameEvent is not on GameInfo,
    // so go to the stats actor directly.
    if (Level.Game.GameStats != None)
        Level.Game.GameStats.GameEvent("TeamChange", string(NewTeam), C.PlayerReplicationInfo);

    T = TrackIndex(C.PlayerReplicationInfo.PlayerID);
    TrkMoves[T]++;
    // Swapped for a player who has just joined: if they leave soon, this
    // move no longer counts (NoteJoinerLeft).
    TrkSwapFor[T] = -1;
    if (SwapPartner != None && SwapPartner != C && SwapPartner.PlayerReplicationInfo != None && IsNewPlayer(SwapPartner))
    {
        TrkSwapFor[T] = SwapPartner.PlayerReplicationInfo.PlayerID;
        TrkSwapAt[T] = Level.TimeSeconds;
    }
    PassMoved[PassMoved.Length] = C;
    if (Level.Game.bWaitingToStartMatch)
        TrkWarm[T] = 1;
    else if (DeathMatch(Level.Game) != None && !bTLDone)    // on the match timeline
    {
        TimelineEvent(TLMoves, DeathMatch(Level.Game).ElapsedTime, NewTeam);
        TLMoveCount++;
    }
    TimelineSetTeam(C.PlayerReplicationInfo.PlayerID, NewTeam);
    // A player who asked to switch is now on the team they asked for, also
    // when the balancer moved them (e.g. for an arrival): the request is done.
    TrkAsk[T] = 0;
    if (bByRequest)
    {
        // Their own choice: not a balancing move against them (spreading),
        // and no "you were moved" notice. Later passes leave them alone
        // first (TrkMoves, TrkWarm).
        TrkChose[T] = 1;
    }
    else if (HistoryReady())
        History.AddMove(RosterKey(C), NowMinute());    // spreading moves (PickCandidate)
    // "Moved: A to Red, B to Blue" (its own chat line after "Teams balanced")
    if (MovedText == "")
        MovedText = "Moved: ";
    else
        MovedText = MovedText $ ", ";
    MovedText = MovedText $ C.PlayerReplicationInfo.PlayerName $ " to " $ TeamName(NewTeam);
    if (bNotifyMoved && PlayerController(C) != None && !bByRequest)
    {
        // A new player, and a player swapped with one, are told why.
        YouSwitch = MSG_YOUMOVED;
        P2 = None;
        if (IsNewPlayer(C))
            YouSwitch = MSG_YOUNEWPLAYER;
        else if (SwapPartner != None && SwapPartner != C && IsNewPlayer(SwapPartner))
        {
            YouSwitch = MSG_YOUSWAPNEW;
            P2 = SwapPartner.PlayerReplicationInfo;
        }
        TellMsg(PlayerController(C), YouSwitch + NewTeam, C.PlayerReplicationInfo, P2, "", "");
        AddSpawnNotice(C, NewTeam, YouSwitch, P2);    // say it again when they spawn on the new team
    }
    return true;
}

// Joined after the match started, within the last JoinGraceSeconds. Their
// move is told as "put on" (they have only just arrived), not "moved".
function bool IsNewPlayer(Controller C)
{
    local int T;

    if (C == None || C.PlayerReplicationInfo == None || MatchStartTime <= 0.0
        || Level.Game.bWaitingToStartMatch)
        return false;
    T = TrackIndex(C.PlayerReplicationInfo.PlayerID);
    return TrkJoin[T] > MatchStartTime && Level.TimeSeconds - TrkJoin[T] <= JoinGraceSeconds;
}

function bool MovePlayer(int Idx, int NewTeam, out string MovedText)
{
    if (!ExecuteMove(GCtrl[Idx], NewTeam, MovedText))
        return false;
    GTeam[Idx] = NewTeam;
    return true;
}

// ---- deferred (mid-match) moves ------------------------------------------
function QueueMove(int Idx, int NewTeam)
{
    local int n;

    n = PendCtrl.Length;
    PendCtrl[n]         = GCtrl[Idx];
    PendTeam[n]         = NewTeam;
    PendPartner[n]      = None;
    PendPartnerTeam[n]  = -1;
    PendExpire[n]       = Level.TimeSeconds + DeferredMoveTimeout;
    PendPawn[n]         = GCtrl[Idx].Pawn;
    PendPartnerPawn[n]  = None;
    PendTold[n]         = Level.TimeSeconds;
    PendPartnerTold[n]  = Level.TimeSeconds;
    PendQuiet[n]        = 0;
    PendShowAt[n]       = 0.0;
    PendNote[n]         = PassNote();
    PendAdmin[n]        = byte(bAdminCheck);
    // At once (MoveMode 1), or possible right now (dead, not spawned yet, or
    // teams 2+ apart): it happens on the next tick and "moved" is announced
    // then. Announcing it as queued first only added a line. Not when it has
    // to wait behind an earlier switch (n > 0): by its turn the player may be
    // alive again, and a quiet switch would take them out whatever MoveMode
    // says.
    if (MoveMode >= 1 || (n == 0 && ReadyToSwitch(n)))
    {
        PendQuiet[n] = 1;
        return;
    }
    // The player is told now; everyone else only if it is still waiting in a
    // few seconds (ShowQueuedIfDue).
    PendShowAt[n] = Level.TimeSeconds + QueuedNoticeDelay;
    Log("[TeamBalance] queued: " $ class'TeamBalanceMsg_V3.TeamBalanceMessage'.static.GetString(
        MSG_QUEUED + NewTeam, GCtrl[Idx].PlayerReplicationInfo, None) $ NoteTail(PendNote[n]));
    if (bNotifyMoved && PlayerController(GCtrl[Idx]) != None)
        TellMsg(PlayerController(GCtrl[Idx]), MSG_YOUQUEUED + NewTeam, GCtrl[Idx].PlayerReplicationInfo, None, "",
            NoteLine(PendNote[n]));
}

// Two players, one per team. Executed when SwapMode allows (ReadyToSwitch).
function QueueSwap(int A, int B)
{
    local int n;
    local string Why;

    n = PendCtrl.Length;
    PendCtrl[n]         = GCtrl[A];
    PendTeam[n]         = 1 - GTeam[A];
    PendPartner[n]      = GCtrl[B];
    PendPartnerTeam[n]  = 1 - GTeam[B];
    PendExpire[n]       = Level.TimeSeconds + DeferredSwapTimeout;
    PendPawn[n]         = GCtrl[A].Pawn;
    PendPartnerPawn[n]  = GCtrl[B].Pawn;
    PendTold[n]         = Level.TimeSeconds;
    PendPartnerTold[n]  = Level.TimeSeconds;
    PendQuiet[n]        = 0;
    PendShowAt[n]       = 0.0;
    PendNote[n]         = PassNote();
    PendAdmin[n]        = byte(bAdminCheck);
    // At once (SwapMode 2), or possible right now under SwapMode (e.g. one of
    // them has just joined and not spawned yet): it happens on the next tick
    // and "swapped" is announced then. Not when it has to wait behind an
    // earlier switch (see QueueMove).
    if (SwapMode >= 2 || (n == 0 && ReadyToSwitch(n)))
    {
        PendQuiet[n] = 1;
        return;
    }
    PendShowAt[n] = Level.TimeSeconds + QueuedNoticeDelay;    // see QueueMove
    Log("[TeamBalance] queued: " $ class'TeamBalanceMsg_V3.TeamBalanceMessage'.static.GetString(
        MSG_SWAPQUEUED, GCtrl[A].PlayerReplicationInfo, GCtrl[B].PlayerReplicationInfo) $ NoteTail(PendNote[n]));
    if (bNotifyMoved)
    {
        // "You will swap to Blue with Alex", and under it why: "A player
        // left. The swap boosts Red."
        Why = "The swap boosts " $ TeamName(BoostedTeam(GCtrl[A], 1 - GTeam[A], GCtrl[B])) $ ".";
        if (PendNote[n] != "")
            Why = PendNote[n] $ " " $ Why;
        TellMsg(PlayerController(GCtrl[A]), MSG_YOUSWAP + 1 - GTeam[A],
            GCtrl[A].PlayerReplicationInfo, GCtrl[B].PlayerReplicationInfo, "", Chr(10) $ Why);
        TellMsg(PlayerController(GCtrl[B]), MSG_YOUSWAP + 1 - GTeam[B],
            GCtrl[B].PlayerReplicationInfo, GCtrl[A].PlayerReplicationInfo, "", Chr(10) $ Why);
    }
}

// The reason this pass gives its switches (PendNote): "Sam requested a
// balance check." for a !balance, "A player left." (or "2 players left.") in
// a leave pass, else none.
function string PassNote()
{
    if (CheckAsker != None)
        return CheckAsker.PlayerName $ " requested a balance check.";
    if (!bLeavePass)
        return "";
    if (LeaveCount <= 1)
        return "A player left.";
    return LeaveCount $ " players left.";
}

// A reason as a chat line of its own under the notice ("" = none).
static function string NoteLine(string Note)
{
    if (Note == "")
        return "";
    return Chr(10) $ Note;
}

// ...and at the end of a log line.
static function string NoteTail(string Note)
{
    if (Note == "")
        return "";
    return " | " $ Note;
}

// The team a swap boosts: the one the stronger of the two goes to. A goes
// to TeamA, B to the other team. Needs the roster (BuildRoster).
function int BoostedTeam(Controller A, int TeamA, Controller B)
{
    if (RosterScore(B) > RosterScore(A))
        return 1 - TeamA;
    return TeamA;
}

function float RosterScore(Controller C)
{
    local int i;

    i = RosterIndexOf(C);
    if (i < 0)
        return 0.0;
    return GScore[i];
}

// A swap's chat line, with the team it boosts and the stronger player first:
// "Sam will swap with Alex to boost Red." (bDone: "swapped"), after the reason if
// it has one ("A player left. ..."). The notice at the top keeps MsgSwapQueued
// / MsgSwapped: TeamBalanceMsg_V3 is frozen and has no team in them. A goes
// to TeamA, B to the other team. Needs the roster.
function string SwapText(Controller A, int TeamA, Controller B, bool bDone, string Note)
{
    local int T;
    local string S, Verb;

    T = BoostedTeam(A, TeamA, B);
    Verb = " will swap with ";
    if (bDone)
        Verb = " swapped with ";
    if (T == TeamA)
        S = A.PlayerReplicationInfo.PlayerName $ Verb $ B.PlayerReplicationInfo.PlayerName;
    else
        S = B.PlayerReplicationInfo.PlayerName $ Verb $ A.PlayerReplicationInfo.PlayerName;
    S = S $ " to boost " $ TeamName(T) $ ".";
    if (Note != "")
        S = Note $ " " $ S;
    return S;
}

// A move's chat line with its reason first ("A player left. Sam moved to
// Red."); "" without one, so AnnounceMsg uses the switch's own text.
function string MoveText(string Note, int Switch, PlayerReplicationInfo P1)
{
    if (Note == "")
        return "";
    return Note $ " " $ Sentence(class'TeamBalanceMsg_V3.TeamBalanceMessage'.static.GetString(Switch, P1, None));
}

function RemovePending(int i)
{
    if (PendQuiet[i] == 0)    // quiet ones were never announced
    {
        UnpinWaiting(PendCtrl[i]);
        UnpinWaiting(PendPartner[i]);
    }
    PendCtrl.Remove(i, 1);
    PendTeam.Remove(i, 1);
    PendExpire.Remove(i, 1);
    PendPartner.Remove(i, 1);
    PendPartnerTeam.Remove(i, 1);
    PendPawn.Remove(i, 1);
    PendPartnerPawn.Remove(i, 1);
    PendTold.Remove(i, 1);
    PendPartnerTold.Remove(i, 1);
    PendQuiet.Remove(i, 1);
    PendShowAt.Remove(i, 1);
    PendNote.Remove(i, 1);
    PendAdmin.Remove(i, 1);
}

// Drops a queued move/swap and tells the player(s) they stay put, and why;
// everyone else too if they were told it would happen.
function CancelPending(int i, string Reason)
{
    local bool bPublic;

    MatchCancelled++;
    if (PendQuiet[i] != 0)
    {
        // Never announced (done at once), so nothing to take back on screen.
        Log("[TeamBalance] queued switch dropped - " $ Reason);
        RemovePending(i);
        return;
    }
    bPublic = (PendShowAt[i] <= 0.0);
    NotifyStays(PendCtrl[i], Reason, bPublic);
    if (PendPartnerTeam[i] >= 0)
        NotifyStays(PendPartner[i], Reason, bPublic);
    RemovePending(i);
}

function NotifyStays(Controller C, string Reason, bool bPublic)
{
    local int T;

    if (C == None || C.PlayerReplicationInfo == None || C.PlayerReplicationInfo.Team == None)
        return;    // left the server or went to spectate
    T = C.PlayerReplicationInfo.Team.TeamIndex;
    if (bPublic)
        AnnounceMsg(MSG_STAYS + T, C.PlayerReplicationInfo, None, "", Sentence(Reason));
    else
        Log("[TeamBalance] " $ class'TeamBalanceMsg_V3.TeamBalanceMessage'.static.GetString(
            MSG_STAYS + T, C.PlayerReplicationInfo, None) $ " | " $ Sentence(Reason)
            $ " (only the player was told)");
    if (bNotifyMoved && PlayerController(C) != None)
        TellMsg(PlayerController(C), MSG_YOUSTAY + T, C.PlayerReplicationInfo, None, "", Sentence(Reason));
}

// The public "will switch" line of queued switch i, once it has waited
// QueuedNoticeDelay. In InstaGib most switches happen within seconds, and
// "will swap" then came together with "swapped"; those now show only the
// second. The players concerned were told when it was queued.
function ShowQueuedIfDue(int i)
{
    if (PendShowAt[i] <= 0.0 || Level.TimeSeconds < PendShowAt[i])
        return;
    PendShowAt[i] = 0.0;
    if (PendPartnerTeam[i] >= 0)
        AnnounceMsg(MSG_SWAPQUEUED, PendCtrl[i].PlayerReplicationInfo, PendPartner[i].PlayerReplicationInfo, "", "", "",
            SwapText(PendCtrl[i], PendTeam[i], PendPartner[i], false, PendNote[i]));
    else
        AnnounceMsg(MSG_QUEUED + PendTeam[i], PendCtrl[i].PlayerReplicationInfo, None, "", "", "",
            MoveText(PendNote[i], MSG_QUEUED + PendTeam[i], PendCtrl[i].PlayerReplicationInfo));
}

// A queued player who has respawned (e.g. waiting for a swap partner to die)
// is reminded once per new life, unless the last notice is still on screen
// (fast respawns would stack two identical lines).
function RemindIfRespawned(int i)
{
    local Controller C, P;

    C = PendCtrl[i];
    P = PendPartner[i];
    if (C.Pawn != None && C.Pawn != PendPawn[i])
    {
        PendPawn[i] = C.Pawn;
        if (Level.TimeSeconds - PendTold[i] >= WaitRepeatGap())
        {
            PendTold[i] = Level.TimeSeconds;
            RemindPending(C, PendTeam[i], P, PendPartnerTeam[i] >= 0);
        }
    }
    if (PendPartnerTeam[i] >= 0 && P.Pawn != None && P.Pawn != PendPartnerPawn[i])
    {
        PendPartnerPawn[i] = P.Pawn;
        if (Level.TimeSeconds - PendPartnerTold[i] >= WaitRepeatGap())
        {
            PendPartnerTold[i] = Level.TimeSeconds;
            RemindPending(P, PendPartnerTeam[i], C, true);
        }
    }
}

function RemindPending(Controller C, int NewTeam, Controller Partner, bool bSwap)
{
    if (!bNotifyMoved || PlayerController(C) == None)
        return;
    if (bSwap)
        TellMsg(PlayerController(C), MSG_YOUSWAP + NewTeam, C.PlayerReplicationInfo,
            Partner.PlayerReplicationInfo, "", "", true);
    else
        TellMsg(PlayerController(C), MSG_YOUQUEUED + NewTeam, C.PlayerReplicationInfo, None, "", "", true);
}

// ---- "you are now on X" again when a moved player spawns -------------------
function AddSpawnNotice(Controller C, int Team, int Switch, PlayerReplicationInfo P2)
{
    local int n;

    n = NoticeCtrl.Length;
    NoticeCtrl[n]   = C;
    NoticeTeam[n]   = Team;
    NoticeExpire[n] = Level.TimeSeconds + NoticeTimeout;
    NoticeStart[n]  = Level.TimeSeconds;
    NoticeSwitch[n] = Switch;
    NoticePRI2[n]   = P2;
}

function RemoveNotice(int i)
{
    NoticeCtrl.Remove(i, 1);
    NoticeTeam.Remove(i, 1);
    NoticeExpire.Remove(i, 1);
    NoticeStart.Remove(i, 1);
    NoticeSwitch.Remove(i, 1);
    NoticePRI2.Remove(i, 1);
}

function ProcessNotices()
{
    local int i;
    local Controller C;

    i = 0;
    while (i < NoticeCtrl.Length)
    {
        C = NoticeCtrl[i];
        if (C != None && C.PlayerReplicationInfo != None && Level.TimeSeconds <= NoticeExpire[i])
        {
            if (C.Pawn == None)
            {
                i++;
                continue;
            }
            // Spawned. Repeat only if the first notice has faded by now;
            // after a quick respawn it is still on screen.
            if (Level.TimeSeconds - NoticeStart[i] >= RepeatGap())
                TellMsg(PlayerController(C), NoticeSwitch[i] + NoticeTeam[i], C.PlayerReplicationInfo,
                    NoticePRI2[i], "", "", true);
        }
        RemoveNotice(i);
    }
}

// Whether queued move/swap i can happen now. Everyone dead: always.
// Single move: MoveMode 0 waits for the player's death, MoveMode 1 goes at
// once. Swap: SwapMode 0 waits until both are dead at the same moment,
// SwapMode 1 until either dies (the other is taken out), SwapMode 2 goes at
// once. A switch queued as "at once" stays that way even if the setting
// changes meanwhile (it was never announced as waiting). With team sizes 2
// or more apart it always goes at once (UnevenTeams). A living player is only
// taken out when that is safe.
function bool ReadyToSwitch(int i)
{
    local Controller C, P;
    local bool bPair;

    C = PendCtrl[i];
    P = PendPartner[i];
    bPair = (PendPartnerTeam[i] >= 0);
    if (C.Pawn == None && (!bPair || P.Pawn == None))
        return true;
    if (bUneven)
        return CanTakeOut(C) && (!bPair || CanTakeOut(P));
    if (!bPair)
    {
        if (MoveMode <= 0 && PendQuiet[i] == 0)
            return false;
        return CanTakeOut(C);
    }
    if (SwapMode <= 0 && PendQuiet[i] == 0)
        return false;
    if (SwapMode == 1 && PendQuiet[i] == 0 && C.Pawn != None && P.Pawn != None)
        return false;
    return CanTakeOut(C) && CanTakeOut(P);
}

// Never take out a flag carrier, or a player in a vehicle (removing the pawn
// would destroy the vehicle).
function bool CanTakeOut(Controller C)
{
    if (C.Pawn == None)
        return true;
    return C.PlayerReplicationInfo.HasFlag == None && Vehicle(C.Pawn) == None;
}

// Switches a player now. A dead player is just moved. A living one (MoveMode 1,
// SwapMode 1 or 2) has their pawn removed without being killed: the
// game then treats them as dead and waiting to respawn, so no kill or suicide
// is logged and score and deaths don't change. They are respawned on the new
// team TakeOutRespawnDelay later: the new team has to reach the clients
// before the new pawn does (see ExecuteMove). They can't respawn themselves
// meanwhile; the game ignores Fire for the first second after a death.
function bool SwitchNow(Controller C, int NewTeam, out string MovedText)
{
    local bool bOk;

    if (C.Pawn == None)
        return ExecuteMove(C, NewTeam, MovedText);
    C.Pawn.Destroy();
    if (C.Pawn != None)
        return false;
    bOk = ExecuteMove(C, NewTeam, MovedText);
    RemoveSpawnNotice(C);               // already told
    if (bOk)
        RespawnLater(C);
    else
        Level.Game.RestartPlayer(C);    // the switch failed: back on the old team now
    return bOk;
}

function RespawnLater(Controller C)
{
    local int n;

    n = RespawnCtrl.Length;
    RespawnCtrl[n] = C;
    RespawnTime[n] = Level.TimeSeconds + TakeOutRespawnDelay;
}

// Respawns the players SwitchNow took out, once their time has come. Not if
// they have a pawn again (a bot respawns itself), left, went to spectate, or
// the match is over.
function ProcessRespawns()
{
    local int i;
    local Controller C;

    i = 0;
    while (i < RespawnCtrl.Length)
    {
        C = RespawnCtrl[i];
        if (C != None && C.Pawn == None && C.PlayerReplicationInfo != None
            && C.PlayerReplicationInfo.Team != None && !Level.Game.bGameEnded)
        {
            if (Level.TimeSeconds < RespawnTime[i])
            {
                i++;
                continue;
            }
            Level.Game.RestartPlayer(C);
            Log("[TeamBalance] taken out, respawned on " $ TeamName(C.PlayerReplicationInfo.Team.TeamIndex)
                $ ": " $ C.PlayerReplicationInfo.PlayerName);
        }
        RespawnCtrl.Remove(i, 1);
        RespawnTime.Remove(i, 1);
    }
}

function RemoveSpawnNotice(Controller C)
{
    local int i;

    for (i = NoticeCtrl.Length - 1; i >= 0; i--)
    {
        if (NoticeCtrl[i] == C)
            RemoveNotice(i);
    }
}

function ProcessDeferred()
{
    local int i, idx, jdx, D0, D, HalfIdx, HalfTeam;
    local float GapBefore, GapAfter;
    local bool bGo, bPair, bOk;
    local Controller C, P, Half;
    local string MovedText, Why;

    if (PendCtrl.Length > 0)
    {
        BuildRoster();
        bUneven = UnevenTeams();
    }
    i = 0;
    while (i < PendCtrl.Length)
    {
        C = PendCtrl[i];
        P = PendPartner[i];
        bPair = (PendPartnerTeam[i] >= 0);

        // A kicked or banned player has left already (BeingRemoved): a swap
        // with them must not go ahead after the kick or ban.
        if (C == None || C.PlayerReplicationInfo == None || C.PlayerReplicationInfo.Team == None || BeingRemoved(C)
            || (bPair && (P == None || P.PlayerReplicationInfo == None || P.PlayerReplicationInfo.Team == None
                          || BeingRemoved(P))))
        {
            CancelPending(i, "player left");    // tells whoever is still here
            continue;
        }
        if (Level.Game.bGameEnded)
        {
            RemovePending(i);    // nobody cares any more
            continue;
        }
        // An admin's !balance asked for this one (PendAdmin): it goes ahead
        // anyway, as the check did.
        if (!BalancingActive() && PendAdmin[i] == 0)
        {
            CancelPending(i, "balancing switched off");
            continue;
        }
        if (ChangesFrozen() && PendAdmin[i] == 0)    // e.g. waiting since UTComp's warmup, or the setting just turned on
        {
            CancelPending(i, "no team changes during the match");
            continue;
        }
        if (NearEnd() && !bUneven && PendAdmin[i] == 0)
        {
            CancelPending(i, "too late in the match");
            continue;
        }
        // Queued switches happen in the order they were queued. The match-start
        // pass plans each step as if the earlier ones had already happened, so
        // a later step done first is checked against the wrong teams: it was
        // cancelled as "no longer needed", or could make the gap worse. A
        // later step waits, and its time limit starts when it is next in line.
        if (i > 0)
        {
            if (bPair) PendExpire[i] = Level.TimeSeconds + DeferredSwapTimeout;
            else       PendExpire[i] = Level.TimeSeconds + DeferredMoveTimeout;
            if (PendQuiet[i] == 0)    // quiet ones were never announced as queued
            {
                RemindIfRespawned(i);
                ShowQueuedIfDue(i);
            }
            i++;
            continue;
        }
        if (!ReadyToSwitch(i))    // keep waiting (see MoveMode / SwapMode)
        {
            // Time out only while waiting. If everyone is dead right now, go
            // ahead even when the time is up; cancelling here made the next
            // balance pass queue the same swap again and do it at once.
            if (Level.TimeSeconds > PendExpire[i])
            {
                // Don't queue the same thing again at once (the cooldown
                // started when it was queued, so it has always run out by
                // now): wait a full cooldown and prefer other players.
                TrkTimedOut[TrackIndex(C.PlayerReplicationInfo.PlayerID)] = 1;
                if (bPair)
                    TrkTimedOut[TrackIndex(P.PlayerReplicationInfo.PlayerID)] = 1;
                LastActionTime = Level.TimeSeconds;
                CancelPending(i, "timed out");
                continue;
            }
            RemindIfRespawned(i);
            ShowQueuedIfDue(i);
            i++;
            continue;
        }

        // Time to switch: everyone involved is dead, or MoveMode / SwapMode
        // lets a living player be taken out. Re-check that it is still useful
        // with the current roster.
        BuildRoster();
        idx = RosterIndexOf(C);
        jdx = -1;
        if (bPair)
            jdx = RosterIndexOf(P);
        // One of a swap's two has switched themselves meanwhile (a fair
        // switch: RefuseSwitch let it through). Only the other one is left to
        // move, alone, if that still helps.
        Half = None;
        if (bPair && idx >= 0 && jdx >= 0)
        {
            if (GTeam[idx] == PendTeam[i] && GTeam[jdx] != PendPartnerTeam[i])
            {
                Half = P;
                HalfIdx = jdx;
                HalfTeam = PendPartnerTeam[i];
            }
            else if (GTeam[jdx] == PendPartnerTeam[i] && GTeam[idx] != PendTeam[i])
            {
                Half = C;
                HalfIdx = idx;
                HalfTeam = PendTeam[i];
            }
        }
        bGo = false;
        if (Half != None)
        {
            GapBefore = Gap();
            D0 = IAbs(N0 - N1);
            GTeam[HalfIdx] = HalfTeam;
            GapAfter = Gap();
            D = IAbs(N0 - N1);
            GTeam[HalfIdx] = 1 - HalfTeam;
            if ((D <= 1 || D < D0) && (D0 > 1 || GapAfter < GapBefore - 0.05))
                bGo = true;
        }
        else if (idx >= 0 && GTeam[idx] != PendTeam[i] && (!bPair || (jdx >= 0 && GTeam[jdx] != PendPartnerTeam[i])))
        {
            GapBefore = Gap();
            D0 = IAbs(N0 - N1);
            GTeam[idx] = 1 - GTeam[idx];
            if (bPair) GTeam[jdx] = 1 - GTeam[jdx];
            GapAfter = Gap();
            D = IAbs(N0 - N1);
            GTeam[idx] = 1 - GTeam[idx];
            if (bPair) GTeam[jdx] = 1 - GTeam[jdx];
            if (D <= 1 || D < D0)
            {
                if (D0 > 1 || GapAfter < GapBefore - 0.05)
                    bGo = true;
            }
        }

        MovedText = "";
        bOk = false;
        if (bGo && Half != None)
            bOk = SwitchNow(Half, HalfTeam, MovedText);
        else if (bGo)
        {
            if (bPair)
                SwapPartner = P;
            bOk = SwitchNow(C, PendTeam[i], MovedText);
            SwapPartner = C;
            if (bOk && bPair)
                SwitchNow(P, PendPartnerTeam[i], MovedText);
            SwapPartner = None;
        }
        if (bOk)
        {
            BuildRoster();
            bUneven = UnevenTeams();
            LastActionTime = Level.TimeSeconds;
            if (bPair && Half == None) MatchSwaps++;
            else                       MatchMoves++;
            // During the match: the short team line, on a chat line of its own.
            // The reason ("A player left.") only if the "will switch" line
            // hasn't said it already.
            Why = PendNote[i];
            if (PendQuiet[i] == 0 && PendShowAt[i] <= 0.0)
                Why = "";
            if (Half != None)
            {
                if (IsNewPlayer(Half))
                    AnnounceMsg(MSG_NEWPLAYER + HalfTeam, Half.PlayerReplicationInfo, None, "", ShortDetails(), TeamSummary(true),
                        MoveText(Why, MSG_NEWPLAYER + HalfTeam, Half.PlayerReplicationInfo));
                else
                    AnnounceMsg(MSG_MOVED + HalfTeam, Half.PlayerReplicationInfo, None, "", ShortDetails(), TeamSummary(true),
                        MoveText(Why, MSG_MOVED + HalfTeam, Half.PlayerReplicationInfo));
            }
            else if (bPair)
                AnnounceMsg(MSG_SWAPPED, C.PlayerReplicationInfo, P.PlayerReplicationInfo, "", ShortDetails(), TeamSummary(true),
                    SwapText(C, PendTeam[i], P, true, Why));
            else if (IsNewPlayer(C))
                AnnounceMsg(MSG_NEWPLAYER + PendTeam[i], C.PlayerReplicationInfo, None, "", ShortDetails(), TeamSummary(true),
                    MoveText(Why, MSG_NEWPLAYER + PendTeam[i], C.PlayerReplicationInfo));
            else
                AnnounceMsg(MSG_MOVED + PendTeam[i], C.PlayerReplicationInfo, None, "", ShortDetails(), TeamSummary(true),
                    MoveText(Why, MSG_MOVED + PendTeam[i], C.PlayerReplicationInfo));
            RemovePending(i);
        }
        else
            CancelPending(i, "no longer needed");
    }
}

// True when nobody in the action has a live pawn, so it can happen right away.
function bool CanApplyNow(int A, int B)
{
    if (GCtrl[A].Pawn != None)
        return false;
    if (B >= 0 && GCtrl[B].Pawn != None)
        return false;
    return true;
}

function bool ApplyAction(int A, int B, out string MovedText)
{
    if (!MovePlayer(A, 1 - GTeam[A], MovedText))
        return false;
    if (B >= 0)
        MovePlayer(B, 1 - GTeam[B], MovedText);
    return true;
}

//=============================================================================
// Mixing up line-ups between maps (pre-start pass only)
//=============================================================================
// At each map change the game puts returning players back on their old team
// (it is in their connect URL), and the best split by ratings tends to be the
// same one, so the same teams could play map after map. Just before the
// start, while nobody has spawned, swap players to split up last map's
// teammates: only swaps that keep the gap within TargetGap, until at most
// half of last map's teammate pairs are together again. While the teams
// would still be exactly last map's, swaps within the tolerance count too
// (preferring the target, PickMix): with few players often no swap stays
// within the target, and the same teams played map after map. Pairs who were
// teammates on the maps before count too (less), so the teams don't flip back
// to an earlier line-up. Among equally good swaps, the players switched least
// lately (SpreadsBetter). With few players a single swap often moves the gap
// too far, so two swaps at once compete too (MixStep). Returns the number of
// swaps; MixA/MixB = the first.
function int MixTeams(int MaxSwaps, out string MovedText)
{
    local int Swaps, n, Before, Together, Pairs, i;
    local float Limit;
    local bool bAllBack;

    MixA = None;
    MixB = None;
    if (!bMixTeams || HistoryMaps <= 0 || MaxSwaps <= 0 || !HistoryReady())
        return 0;
    BuildRoster();
    Recompute();
    if (IAbs(N0 - N1) > 1)
        return 0;
    NoteLineups();
    CountTogether(Before, Pairs);
    Together = Before;
    // The teams would be exactly last map's: everyone here played on it, and
    // all its teammate pairs are together again (some may have left).
    bAllBack = true;
    for (i = 0; i < GCtrl.Length; i++)
        if (GKey[i] == "" || History.TeamOn(GKey[i], 0) < 0)
            bAllBack = false;
    while (Swaps < MaxSwaps && Together * 2 > Pairs)
    {
        if (bAllBack && Together == Pairs) Limit = TolPts;
        else                               Limit = TargetPts;
        n = MixStep(Limit, MaxSwaps - Swaps, MovedText);
        if (n == 0)
            break;
        Swaps += n;
        CountTogether(Together, Pairs);
    }
    if (Before * 2 > Pairs)
        Log("[TeamBalance] mixing: " $ Before $ " of " $ Pairs $ " teammate pairs of the last map together again, "
            $ Swaps $ " swaps, now " $ Together $ " of " $ Pairs $ " | " $ TeamSummary(true));
    Recompute();
    return Swaps;
}

// One mixing step: a swap that splits up recent teammates (lowers
// LineupCost) and keeps the gap within Limit (PickMix). When no single swap
// stays within the target, two swaps at once compete too: with few players
// they can cancel out (Room 2+, up to MixPairPlayers players: the pairs grow
// with the fourth power). Returns the number of swaps made (0 = none found).
function int MixStep(float Limit, int Room, out string MovedText)
{
    local int i, j, k, l, c, Best, Cost, CostNow;
    local float G;
    local bool bNear;                   // a single swap stays within the target
    local array<int> M0, M1, A2, B2;    // movable players on each team; the second swap (-1 = none)

    CostNow = LineupCost();
    NoteRecent();
    bPreferOthers = true;    // leave players switched already this map alone
    bStartPass = true;
    for (i = 0; i < GCtrl.Length; i++)
    {
        if (GCtrl[i].Pawn != None || !Movable(i, true)) continue;
        if (GTeam[i] == 0) M0[M0.Length] = i;
        else               M1[M1.Length] = i;
    }
    bPreferOthers = false;
    bStartPass = false;

    ClearCandidates();
    for (i = 0; i < M0.Length; i++)
        for (j = 0; j < M1.Length; j++)
        {
            GTeam[M0[i]] = 1;  GTeam[M1[j]] = 0;
            G = Gap();
            Cost = LineupCost();
            GTeam[M0[i]] = 0;  GTeam[M1[j]] = 1;
            if (G <= Limit && Cost < CostNow)
            {
                AddCandidate(M0[i], M1[j], G);
                c = CandA.Length - 1;
                CandCost[c] = Cost;
                A2[c] = -1;
                if (G <= TargetPts)
                    bNear = true;
            }
        }
    if (!bNear && Room >= 2 && GCtrl.Length <= MixPairPlayers)
        for (i = 0; i < M0.Length; i++)
            for (k = i + 1; k < M0.Length; k++)
                for (j = 0; j < M1.Length; j++)
                    for (l = j + 1; l < M1.Length; l++)
                    {
                        GTeam[M0[i]] = 1;  GTeam[M0[k]] = 1;  GTeam[M1[j]] = 0;  GTeam[M1[l]] = 0;
                        G = Gap();
                        Cost = LineupCost();
                        GTeam[M0[i]] = 0;  GTeam[M0[k]] = 0;  GTeam[M1[j]] = 1;  GTeam[M1[l]] = 1;
                        if (G <= Limit && Cost < CostNow)
                        {
                            AddCandidate(M0[i], M1[j], G);
                            c = CandA.Length - 1;
                            CandCost[c] = Cost;
                            CandMax[c] = Max(CandMax[c], Max(GRecent[M0[k]], GRecent[M1[l]]));
                            CandSum[c] += GRecent[M0[k]] + GRecent[M1[l]];
                            A2[c] = M0[k];
                            B2[c] = M1[l];
                        }
                    }
    Best = PickMix();
    if (Best < 0 || !ApplyAction(CandA[Best], CandB[Best], MovedText))
        return 0;
    NoteMix(CandA[Best], CandB[Best]);
    if (A2[Best] < 0 || !ApplyAction(A2[Best], B2[Best], MovedText))
        return 1;
    return 2;
}

// Of the mixing candidates whose gap is within the target (or, if none is,
// within SpreadMargin of the smallest), the lowest line-up cost; then the
// players switched least lately (SpreadsBetter). So a swap goes past the
// target only when none stays within it, and then no further than it must.
function int PickMix()
{
    local int k, Best;
    local float Band;

    if (CandG.Length == 0)
        return -1;
    Band = CandG[0];
    for (k = 1; k < CandG.Length; k++)
        Band = FMin(Band, CandG[k]);
    if (Band <= TargetPts)
        Band = TargetPts;    // one stays within the target: none past it
    else
        Band += FMax(SpreadPts, 0.0);
    Best = -1;
    for (k = 0; k < CandG.Length; k++)
    {
        if (CandG[k] > Band)
            continue;
        if (Best < 0 || CandCost[k] < CandCost[Best]
            || (CandCost[k] == CandCost[Best] && SpreadsBetter(k, Best)))
            Best = k;
    }
    return Best;
}

// MixTeams' first swap, for the announcement.
function NoteMix(int A, int B)
{
    if (MixA != None)
        return;
    MixA = GCtrl[A];
    MixB = GCtrl[B];
}

// PairW[i*n+j]: how much players i and j were teammates on the last
// HistoryMaps maps (HistoryMaps for the last map, one less for each map
// before), PairLast[i*n+j] = 1 if they were on the last map. n = roster size;
// from the history.
function NoteLineups()
{
    local int i, j, m, n, Maps, Ti, Tj;
    local array<int> T;    // T[i*Maps + m] = player i's team m maps ago (0 = last), or -1

    n = GCtrl.Length;
    Maps = HistoryMaps;
    for (i = 0; i < n; i++)
        for (m = 0; m < Maps; m++)
        {
            T[i * Maps + m] = -1;
            if (GKey[i] != "")
                T[i * Maps + m] = History.TeamOn(GKey[i], m);
        }
    PairW.Length    = n * n;
    PairLast.Length = n * n;
    for (i = 0; i < n; i++)
        for (j = 0; j < n; j++)
        {
            PairW[i * n + j]    = 0;
            PairLast[i * n + j] = 0;
            if (i == j)
                continue;
            for (m = 0; m < Maps; m++)
            {
                Ti = T[i * Maps + m];
                Tj = T[j * Maps + m];
                if (Ti < 0 || Ti != Tj)
                    continue;
                PairW[i * n + j] += Maps - m;
                if (m == 0)
                    PairLast[i * n + j] = 1;
            }
        }
}

// The current teams (GTeam) measured against recent line-ups (NoteLineups).
function int LineupCost()
{
    local int i, j, n, Cost;

    n = GCtrl.Length;
    for (i = 0; i < n; i++)
        for (j = i + 1; j < n; j++)
            if (GTeam[i] == GTeam[j])
                Cost += PairW[i * n + j];
    return Cost;
}

// Pairs = pairs of players here now who were teammates on the last map,
// Together = how many of them are teammates again.
function CountTogether(out int Together, out int Pairs)
{
    local int i, j, n;

    Together = 0;
    Pairs    = 0;
    n = GCtrl.Length;
    for (i = 0; i < n; i++)
        for (j = i + 1; j < n; j++)
            if (PairLast[i * n + j] != 0)
            {
                Pairs++;
                if (GTeam[i] == GTeam[j])
                    Together++;
            }
}

//=============================================================================
// One balancing pass
//=============================================================================
// bPreStart: the pass just before the match starts (PreStartDue): like the
// match-start pass it balances to TargetGap, it says nothing when the teams
// are even, and then it mixes up recent line-ups (MixTeams).
// Asker: the player whose !balance this pass answers. Its outcome is
// announced with their name (AnnounceCheck); moves as always (AnnounceMsg).
function RunBalance(bool bMatchStart, PlayerController Asker, optional bool bPreStart)
{
    local int Moves, MaxMoves, A, B, nNow, nQueued, FirstTeam, nMixed;
    local float GapNow, Limit;
    local string MovedText, Note, MixNote;
    local bool bFull, bPlanned, bGuarded, bHeldBack;
    local Controller FirstA, FirstB;

    // An admin's !balance (bAdminCheck) goes past the settings that would stop
    // a check: no team changes, MinPlayersForBalance, the end-of-match guard
    // (and in ProcessPending, balancing being off or by skill only).
    if (ChangesFrozen() && !bAdminCheck)    // players' !balance is answered before this (ProcessPending)
    {
        LogCheck("[TeamBalance] no team changes during the match (bNoMidMatchChanges)");
        return;
    }
    // Team sizes 2 or more apart (e.g. 5 v 2, 2 v 0) are always fixed, even
    // below MinPlayersForBalance and late in the match (UnevenTeams).
    PassMoved.Length = 0;
    BuildRoster();
    bUneven = UnevenTeams();
    if (GCtrl.Length < MinPlayersForBalance && !bUneven && !bAdminCheck)
        return;

    // Full pass (immediate moves, swaps allowed) only at match start / warmup.
    bFull = (bMatchStart || Level.Game.bWaitingToStartMatch);

    if (!bFull && NearEnd() && !bUneven && !bAdminCheck)
    {
        if (Asker != None)
            AnnounceCheck(Asker, "Too late in the match to change teams.", "");
        else
            LogCheck("[TeamBalance] end-of-match guard - no moves");
        return;
    }
    if (!bFull && PendCtrl.Length > 0)
    {
        // a move is already waiting for its player to die
        if (Asker != None)
            Tell(Asker, WaitingText(), ShortDetails());    // only them: announced when it was queued
        return;
    }
    // Match start / warmup inside the end-of-match guard (only when the time
    // limit is no longer than EndGuardSeconds, or a team is near the goal):
    // players without a pawn are still moved, but living ones are not queued,
    // since ProcessDeferred would cancel the switch at once ("stays ...").
    bGuarded = (bFull && !bUneven && !bAdminCheck && NearEnd());

    GapNow = Gap();
    // After the team display, the match-start pass acts only above the
    // tolerance, like during the match: the teams players saw stay unless
    // something changed a lot (a late arrival). An admin's check aims for the
    // target.
    if ((bMatchStart && !bDisplayShown) || bPreStart || bAdminCheck)
        Limit = TargetPts;
    else
        Limit = TolPts;

    // Big gap mid-match: relax the joiner-only rule and allow deferred swaps
    // (a joiner pass once per player who joined).
    bEscalated = (!bFull && EscalatesAt(GapNow));

    // Nobody arrived, left or switched since the last pass before the match:
    // the teams stay as players saw them. The pass only says when they are
    // within the tolerance; sizes 2 or more apart are fixed by the usual pass
    // a moment later (SlowTimer), one move at a time and nothing else. The
    // match-start pass, with other rules than the pass before it, could swap
    // two players just after the start with the same players in.
    // Bots the game adds at the start don't count (not balanced).
    if (bMatchStart && bPreMatchPass && DisplaySignature(true) == PreMatchSig)
    {
        if (bUneven)
            return;
        if (GapNow <= TolPts)
            AnnounceMsg(MSG_EVEN, None, None, "", TeamSummary() $ SizeNote());
        else
            LogCheck("[TeamBalance] match start: nobody arrived, left or switched since the pass before the match, teams left as they were - " $ TeamSummary());
        return;
    }

    if (IAbs(N0 - N1) <= 1 && GapNow <= Limit && !bPreStart)
    {
        if (Asker != None)
            AnnounceCheck(Asker, Sentence(class'TeamBalanceMsg_V3.TeamBalanceMessage'.static.GetString(MSG_EVEN, None, None)),
                Chr(10) $ TeamSummary() $ SizeNote());    // MsgEven: "Teams are within tolerance."
        else if (bMatchStart)
            AnnounceMsg(MSG_EVEN, None, None, "", TeamSummary() $ SizeNote());
        else if (bLeavePass)
            Log("[TeamBalance] checked after " $ LeaveCount $ PlayerWord(LeaveCount) $ " left, within tolerance - " $ TeamSummary());
        else
            LogCheck("[TeamBalance] checked, within tolerance - " $ TeamSummary());
        return;
    }

    if (bFull) MaxMoves = MaxMovesPerPass;
    else       MaxMoves = 1;

    // Before the match the pass is planned first, two ways (PlanPreStart),
    // and the better plan is followed.
    bPlanned = (bFull && !bMatchStart && Level.Game.bWaitingToStartMatch && PlanPreStart(MaxMoves));

    for (Moves = 0; Moves < MaxMoves; Moves++)
    {
        GapNow = Gap();
        if (IAbs(N0 - N1) <= 1 && GapNow <= TargetPts)
            break;
        if (bPlanned)
        {
            if (Moves >= PlanA.Length)
                break;
            A = PlanA[Moves];
            B = PlanB[Moves];
        }
        else if (!NextAction(GapNow, bFull, bMatchStart, false, A, B))
            break;
        // Done now only while nothing is queued: each step is planned as if
        // the earlier ones had happened, so once one has to wait for a death,
        // the rest wait behind it (ProcessDeferred keeps the order).
        if (bFull && PendCtrl.Length == 0 && CanApplyNow(A, B))
        {
            if (nNow == 0)
            {
                FirstA = GCtrl[A];
                FirstTeam = 1 - GTeam[A];
                if (B >= 0)
                    FirstB = GCtrl[B];
            }
            if (!ApplyAction(A, B, MovedText))
                break;
            nNow++;
            if (B >= 0) MatchSwaps++;
            else        MatchMoves++;
        }
        else if (bFull)
        {
            if (bGuarded)
            {
                bHeldBack = true;
                break;
            }
            // Alive (players have just spawned at match start): switch them at
            // their next death. Plan the following steps as if it had happened.
            if (B >= 0)
                QueueSwap(A, B);
            else
                QueueMove(A, 1 - GTeam[A]);
            GTeam[A] = 1 - GTeam[A];
            if (B >= 0)
                GTeam[B] = 1 - GTeam[B];
            nQueued++;
        }
        else
        {
            if (B >= 0)
                QueueSwap(A, B);
            else
                QueueMove(A, 1 - GTeam[A]);
            LastActionTime = Level.TimeSeconds;    // QueueMove/QueueSwap told the player(s)
            LastCheckLog = "";
            return;
        }
    }

    if (bPreStart && !bNoMix && nQueued == 0 && PendCtrl.Length == 0)
    {
        nMixed = MixTeams(MaxMovesPerPass - nNow, MovedText);
        if (nMixed > 0 && nNow == 0)
        {
            FirstA = MixA;
            FirstB = MixB;
        }
        nNow += nMixed;
        MatchSwaps += nMixed;
        if (nMixed > 0)
            MixNote = Chr(10) $ "Teams shuffled after the last map. Gap stays within tolerance.";
    }

    if (nNow > 0 || nQueued > 0)
    {
        LastActionTime = Level.TimeSeconds;
        LastCheckLog = "";
        BuildRoster();    // undo the planned (queued) changes in GTeam
        // The moves made, but the gap still over the tolerance (nothing
        // queued that could still close it): say so with the details. (Over
        // the target before the match, but within the tolerance, is fine.)
        GapNow = Gap();
        if (nNow > 0 && nQueued == 0 && IAbs(N0 - N1) <= 1 && GapNow > TolPts)
            MixNote = MixNote $ Chr(10) $ "Still not within tolerance (gap " $ Fmt1(GapNow) $ ").";
        // Queued ones are announced by name if they are still waiting a few
        // seconds later (ShowQueuedIfDue), and again when they happen.
        if (nNow == 1 && FirstB != None)
            AnnounceMsg(MSG_SWAPPED, FirstA.PlayerReplicationInfo, FirstB.PlayerReplicationInfo, "", TeamSummary() $ SizeNote() $ MixNote);
        else if (nNow == 1)
            AnnounceMsg(MSG_MOVED + FirstTeam, FirstA.PlayerReplicationInfo, None, "", TeamSummary() $ SizeNote() $ MixNote);
        else if (nNow > 1)
            AnnounceMsg(MSG_BALANCED, None, None, "", TeamSummary() $ SizeNote() $ Chr(10) $ MovedText $ "." $ MixNote);    // the moves on the next line
    }
    else if (bPreStart)
        return;    // even and nothing to mix: the match-start pass says so
    else if (bHeldBack && Asker != None)
        AnnounceCheck(Asker, "Too late in the match to change teams.", "");
    else if (bHeldBack)
        LogCheck("[TeamBalance] end-of-match guard - nobody queued at match start - " $ TeamSummary());
    else if (Asker != None)
        AnnounceCheck(Asker, "No move would close the gap.", ShortDetails());
    else
    {
        // At the match start everyone is told (a chat line: the notices at
        // the top are the frozen client package's), mid-match only the log.
        // Over the target (no team display) but within the tolerance: even.
        if (bMatchStart && IAbs(N0 - N1) <= 1 && GapNow <= TolPts)
            AnnounceMsg(MSG_EVEN, None, None, "", TeamSummary() $ SizeNote());
        else if (bMatchStart)
            Announce("Teams are not within tolerance: no move would close the gap.", Chr(10) $ TeamSummary() $ SizeNote());
        Note = "[TeamBalance] gap " $ Fmt1(GapNow) $ " over limit " $ Fmt1(Limit)
            $ " but no move found: " $ N0 $ "v" $ N1
            $ ", movable=" $ CountMovable(bFull || bEscalated || IAbs(N0 - N1) > 1);
        // Escalation only exists mid-match; in warmup anyone can be moved already.
        if (bFull)
            Note = Note $ " (warmup/match start)";
        else if (bEscalated)
            Note = Note $ " (escalated)";
        else if (bLeavePass)
            Note = Note $ " (after " $ LeaveCount $ PlayerWord(LeaveCount) $ " left)";
        else if (bJoinerPass)
            Note = Note $ " (a player joined; swaps with them only)";
        else if (EscalationFactor > 0.0)
            Note = Note $ ", escalates at gap " $ Fmt1(TolPts * EscalationFactor);
        LogCheck(Note);
    }
}

// The next switch of a pass: first one that leaves alone players already
// moved this match, players whose queued move timed out, players who switched
// themselves, and at match start players moved during warmup - else the same
// player could be moved and moved straight back. Only if nobody else will do
// are they considered too. bAgain (PlanPreStart's second plan): players the
// balancer itself switched before the match are not left alone first
// (players who chose their team still are).
function bool NextAction(float GapNow, bool bFull, bool bMatchStart, bool bAgain, out int A, out int B)
{
    local bool bFound;

    bPreferOthers = true;
    bStartPass = bMatchStart;
    bMoveAgain = bAgain;
    bFound = FindBestAction(GapNow, bFull, A, B);
    bMoveAgain = false;
    if (!bFound)
    {
        bPreferOthers = false;
        bFound = FindBestAction(GapNow, bFull, A, B);
    }
    bPreferOthers = false;
    return bFound;
}

// Before the match every switch is instant, so the pass is planned first, on
// GTeam only (PlanPass), two ways: the first leaves players switched already
// alone if anyone else will do, as during the match; the second may switch
// again players the balancer itself switched in this warm-up (the least
// switched still come first, PickCandidate). One switch at a time, the first
// can end far off: a player who arrives at 3 v 2 can leave a big gap where
// one swap with a player switched just before would leave a smaller one, and
// the match-start pass then takes two players out to swap them. The second
// plan is followed when it ends more than SpreadPts lower. In a simulation of
// 8000 arrivals it never ended higher, and the passes left over the tolerance
// went from 1593 to 1507. The plan to follow is left in PlanA/PlanB; false if
// neither plan switches anyone.
function bool PlanPreStart(int MaxMoves)
{
    local float G1, G2;
    local int i;

    G1 = PlanPass(MaxMoves, false);
    KeepA.Length = PlanA.Length;
    KeepB.Length = PlanB.Length;
    for (i = 0; i < PlanA.Length; i++)
    {
        KeepA[i] = PlanA[i];
        KeepB[i] = PlanB[i];
    }
    G2 = PlanPass(MaxMoves, true);
    if (PlanA.Length > 0 && G2 < G1 - SpreadPts)
    {
        Log("[TeamBalance] pre-match plan: switching again players switched before the match ends at gap "
            $ Fmt1(G2) $ ", not " $ Fmt1(G1));
        return true;
    }
    PlanA.Length = KeepA.Length;
    PlanB.Length = KeepB.Length;
    for (i = 0; i < KeepA.Length; i++)
    {
        PlanA[i] = KeepA[i];
        PlanB[i] = KeepB[i];
    }
    return PlanA.Length > 0;
}

// One plan for PlanPreStart: the pass's switches in PlanA/PlanB, made the way
// RunBalance makes them but on GTeam only, then undone. Returns the gap the
// plan ends with.
function float PlanPass(int MaxMoves, bool bAgain)
{
    local int Moves, A, B, i, nMoved;
    local float G;

    PlanA.Length = 0;
    PlanB.Length = 0;
    nMoved = PassMoved.Length;
    for (Moves = 0; Moves < MaxMoves; Moves++)
    {
        G = Gap();
        if (IAbs(N0 - N1) <= 1 && G <= TargetPts)
            break;
        if (!NextAction(G, true, false, bAgain, A, B))
            break;
        PlanA[Moves] = A;
        PlanB[Moves] = B;
        GTeam[A] = 1 - GTeam[A];
        PassMoved[PassMoved.Length] = GCtrl[A];
        if (B >= 0)
        {
            GTeam[B] = 1 - GTeam[B];
            PassMoved[PassMoved.Length] = GCtrl[B];
        }
    }
    G = Gap();
    for (i = 0; i < PlanA.Length; i++)
    {
        GTeam[PlanA[i]] = 1 - GTeam[PlanA[i]];
        if (PlanB[i] >= 0)
            GTeam[PlanB[i]] = 1 - GTeam[PlanB[i]];
    }
    PassMoved.Length = nMoved;
    Recompute();
    return G;
}

// Logs a routine balance-check line, but not the same line twice in a row:
// the check runs every 30 seconds and on every roster change.
function LogCheck(string S)
{
    if (S == LastCheckLog)
        return;
    LastCheckLog = S;
    Log(S);
}

// During the match, under a move or swap: short enough to read at a glance.
// "Red 31.3 (4) | Blue 37.1 (3) | Gap 5.9 | Tolerance 4.0", with the team
// sizes (below MinPlayersToShowRatings: "Players: Red 2 v Blue 1 | Gap 5.9 |
// Tolerance 4.0"), and with uneven sizes SizeNote's line under it.
// Starts with a line break, so SendNotice puts it on a chat line of its own.
function string ShortDetails()
{
    return Chr(10) $ ShortSummary() $ SizeNote();
}

// The same line on its own (!teams, !rankall). bAverages: show the averages
// even below MinPlayersToShowRatings (admins). The gap: SignedGap.
function string ShortSummary(optional bool bAverages)
{
    local float A0, A1;

    Recompute();
    if (N0 == 0 || N1 == 0)    // nothing to compare: no gap
        return PlayerCount();
    if (N0 > 0) A0 = Sum0 / N0;
    if (N1 > 0) A1 = Sum1 / N1;
    if (bAverages || N0 + N1 >= MinPlayersToShowRatings)
        return "Red " $ Fmt1(A0) $ " (" $ N0 $ ") | Blue " $ Fmt1(A1) $ " (" $ N1 $ ") | Gap "
             $ Fmt1(Abs(SignedGap(Sum0, N0, Sum1, N1))) $ " | Tolerance " $ Fmt1(TolPts);
    return PlayerCount() $ " | Gap " $ Fmt1(Abs(SignedGap(Sum0, N0, Sum1, N1))) $ " | Tolerance " $ Fmt1(TolPts);
}

// "Players: Red 1 v Blue 0 (bots not counted)" - the sizes balancing works
// with (needs Recompute). The test build counts bots and drops the note.
function string PlayerCount()
{
    return "Players: Red " $ N0 $ " v Blue " $ N1 $ PlayersNote();
}

function string PlayersNote()
{
    return " (bots not counted)";
}

// bAverages: show the team averages even below MinPlayersToShowRatings (admins).
// One line (also for the log); in chat, SizeNote's line goes under it.
function string TeamSummary(optional bool bAverages)
{
    local float A0, A1;

    Recompute();
    if (N0 > 0) A0 = Sum0 / N0;
    if (N1 > 0) A1 = Sum1 / N1;

    // An empty team has no average and leaves no gap (the match summary
    // said "Gap 15.4" at 1 v 0).
    if ((bAverages || N0 + N1 >= MinPlayersToShowRatings) && (N0 == 0 || N1 == 0))
        return "Red (" $ N0 $ ")" $ Eval(N0 > 0, " avg " $ Fmt1(A0), "") $ " | Blue (" $ N1 $ ")"
             $ Eval(N1 > 0, " avg " $ Fmt1(A1), "") $ " | Gap n/a";
    if (bAverages || N0 + N1 >= MinPlayersToShowRatings)
        return "Red (" $ N0 $ ") avg " $ Fmt1(A0) $ " | Blue (" $ N1 $ ") avg " $ Fmt1(A1)
             $ " | Gap " $ Fmt1(Abs(SignedGap(Sum0, N0, Sum1, N1))) $ " | Tolerance " $ Fmt1(TolPts);
    if (N0 == 0 || N1 == 0)    // nothing to compare: no gap
        return PlayerCount();
    return PlayerCount() $ " | Gap " $ Fmt1(Abs(SignedGap(Sum0, N0, Sum1, N1))) $ " | Tolerance " $ Fmt1(TolPts);
}

//=============================================================================
// Chat commands (also console commands: mutate balance, mutate teams, ...)
//   Everyone:  !balance  run a check now (cooldown for players, not admins)
//              !teams    team sizes, averages and gap (and the team display)
//              !teams pin  the team display stays up while dead or spectating
//              !teams menu  the player's team display settings (a window)
//              !rank     your own rating, shown only to you
//              !help     the commands this player can use, only to them
//              !voteoff  vote balancing off for this map (bAllowVoteOff)
//              !voteon   take that vote back
//   Admins:    !rankall  everyone in the game by rating
//              !balance status / !balance off / !balance on
// Admins can use every command even with bChatCommands off.
//=============================================================================
// The commands HandleChat answers (lower case, with the "!"). TeamBalanceBH
// shows these lines only to the player who typed them.
function bool IsChatCommand(string M)
{
    return M == "!balance" || M == "!balance status" || M == "!balance off" || M == "!balance on"
        || M == "!teams" || M == "!teams pin" || M == "!teams menu" || M == "!rank" || M == "!rankall" || M == "!help"
        || M == "!voteoff" || M == "!voteon";
}

function HandleChat(PlayerController PC, string Msg)
{
    local string M;
    local bool bAdmin;

    if (PC == None)
        return;
    NoteChat(PC);
    M = Locs(Msg);
    bAdmin = IsAdmin(PC);

    if (M == "!balance status")
    {
        ShowStatus(PC);
        return;
    }

    // Admin switch: works even if the player chat commands are disabled.
    if (M == "!balance off" || M == "!balance on")
    {
        SetAdminSwitch(PC, M == "!balance on");
        return;
    }

    if (M == "!rankall")
    {
        ShowRankAll(PC);
        return;
    }

    if (M == "!help")
    {
        if (bChatCommands || bAdmin)
            ShowHelp(PC, bAdmin);
        return;
    }

    if (M != "!balance" && M != "!teams" && M != "!teams pin" && M != "!teams menu" && M != "!rank"
        && M != "!voteoff" && M != "!voteon")
        return;
    if (!bChatCommands && !bAdmin)
        return;

    if (M == "!voteoff" || M == "!voteon")
    {
        HandleVote(PC, M == "!voteoff");
        return;
    }
    if (M == "!teams")
    {
        ShowTeams(PC);
        PeekDisplay(PC);    // and the team display, for a few seconds
        return;
    }
    if (M == "!teams pin")
    {
        if (bTeamsPackage)
            PeekDisplay(PC, true);    // the client reports the pin: "Team display pinning is on." (PollPins)
        else
            ShowTeams(PC);
        return;
    }
    if (M == "!teams menu")
    {
        if (bTeamsPackage)
            OpenDisplayMenu(PC);
        else
            ShowTeams(PC);
        return;
    }
    if (M == "!rank")
    {
        ShowRank(PC);
        return;
    }

    // !balance: once per ChatCommandCooldown (server-wide) for players. It
    // starts when a check runs (ProcessPending), not with an answer that
    // none can (only the player sees those); an admin's check doesn't start it.
    if (!bAdmin && Level.TimeSeconds - LastCmdTime < ChatCommandCooldown)
    {
        Tell(PC, "Try again in " $ (ChatCommandCooldown - int(Level.TimeSeconds - LastCmdTime))
            $ " seconds. " $ Cmd("!balance") $ " can be used once every " $ ChatCommandCooldown $ " seconds.");
        return;
    }
    // One check at a time; an admin's takes the place of a player's waiting
    // one (an admin's always runs one, ProcessPending).
    if (PendingPC != None && (!bAdmin || IsAdmin(PendingPC) || PendingPC == PC))
    {
        Tell(PC, "A balance check is already on its way.");
        return;
    }
    if (PendingPC != None)
        Tell(PendingPC, "An admin's balance check runs instead of yours.");
    PendingPC = PC;
}

// !help: the commands this player can use, only to them. Short lines that
// don't wrap: the chat area shows only a few lines (4 by default).
//   !teams: balancer window. !teams pin: auto-display when dead. !teams menu: customize defaults.
//   !rank: your rating. !rankall: everyone. !balance: balance now (every 60 s).
//   !voteoff: vote balancing off for this map. !voteon: change vote.
//   Admin: !balance status, !balance off, !balance on (saved).
function ShowHelp(PlayerController PC, bool bAdmin)
{
    local string S, More;

    S = Cmd("!teams") $ ": balancer window.";
    if (bTeamsPackage)
        S = S $ " " $ Cmd("!teams pin") $ ": auto-display when dead. " $ Cmd("!teams menu") $ ": customize defaults.";
    More = Chr(10) $ Cmd("!rank") $ ": your rating.";
    if (bRankAllForEveryone || bAdmin)
        More = More $ " " $ Cmd("!rankall") $ ": everyone.";
    More = More $ " " $ Cmd("!balance") $ ": balance now";
    if (!bAdmin && ChatCommandCooldown > 0)    // no cooldown for admins (or with the setting at 0)
        More = More $ " (every " $ ChatCommandCooldown $ " s)";
    More = More $ ".";
    if (bAllowVoteOff)
        More = More $ Chr(10) $ Cmd("!voteoff") $ ": vote balancing off for this map. "
            $ Cmd("!voteon") $ ": change vote.";
    if (bAdmin)
        More = More $ Chr(10) $ "Admin: " $ Cmd("!balance status") $ ", " $ Cmd("!balance off") $ ", "
            $ Cmd("!balance on") $ " (saved).";
    Tell(PC, S, More);
}

//=============================================================================
// Voting balancing off (!voteoff / !voteon)
//   Balancing is off for the rest of the map while more than VoteOffPercent
//   of the players on EACH team have voted off, so one team can't keep a
//   stacked side by voting alone. !voteon takes a vote back. Votes are counted
//   again every slow tick (players join, leave and change team) and end with
//   the map. Bots and spectators don't vote.
//=============================================================================
function HandleVote(PlayerController PC, bool bOff)
{
    local int T;

    if (!bAllowVoteOff)
    {
        Tell(PC, "Voting team balancing off is not allowed on this server.");
        return;
    }
    if (PC.PlayerReplicationInfo == None || PC.PlayerReplicationInfo.bOnlySpectator
        || PC.PlayerReplicationInfo.Team == None)
    {
        Tell(PC, "Only players on a team can vote.");
        return;
    }
    if (OffByAdmin())
    {
        Tell(PC, "Team balancing is already off (" $ InactiveReason() $ "). Only an admin can turn it back on.");
        return;
    }
    T = TrackIndex(PC.PlayerReplicationInfo.PlayerID);
    if ((TrkVoteOff[T] != 0) == bOff)
    {
        BuildRoster();
        if (bOff)
            Tell(PC, "You have already voted balancing off.", Chr(10) $ VoteText());
        else
            Tell(PC, "You have not voted balancing off, so there is nothing to take back.", Chr(10) $ VoteText());
        return;
    }
    if (Level.TimeSeconds - TrkVoteTime[T] < VoteChangeDelay)
    {
        Tell(PC, "You can change your vote again in "
            $ int(VoteChangeDelay - (Level.TimeSeconds - TrkVoteTime[T]) + 1.0) $ " seconds.");
        return;
    }
    SetVote(PC, bOff);
}

// Records C's vote, announces it and counts again. Also used by the test
// build, which lets bots vote.
function SetVote(Controller C, bool bOff)
{
    local int T;

    T = TrackIndex(C.PlayerReplicationInfo.PlayerID);
    if (bOff) TrkVoteOff[T] = 1;
    else      TrkVoteOff[T] = 0;
    TrkVoteTime[T] = Level.TimeSeconds;
    BuildRoster();
    CountVotes();
    if (bOff)
        Announce(C.PlayerReplicationInfo.PlayerName $ " voted balancing OFF. Type " $ Cmd("!voteoff") $ " to agree.",
            Chr(10) $ VoteText());
    else
        Announce(C.PlayerReplicationInfo.PlayerName $ " took back their vote.", Chr(10) $ VoteText());
    if (!bAnnounce)    // nobody else is told: at least the voter is
        Tell(PlayerController(C), "Your vote is counted.", Chr(10) $ VoteText());
    // the ON/OFF notice follows within 2 s, from SlowTimer
}

// Counts the votes of the players on the teams (roster from BuildRoster) and
// sets bVotedOff. Votes of players who left are forgotten.
function CountVotes()
{
    local int V0, V1, S0, S1;
    local bool bOff;

    if (!bAllowVoteOff)
    {
        ClearVotes();
        return;
    }
    bOff = VotePasses(V0, V1, S0, S1);
    if (bOff != bVotedOff)
    {
        bVotedOff = bOff;
        if (bOff)
            Log("[TeamBalance] voted OFF by the players: " $ VoteText());
        else
            Log("[TeamBalance] the players' vote no longer holds, balancing back on: " $ VoteText());
    }
}

// Votes off (V0, V1) and players (S0, S1) per team. True when both teams have
// players and more than VoteOffPercent of each voted off.
function bool VotePasses(out int V0, out int V1, out int S0, out int S1)
{
    local int i;
    local bool bVote;

    for (i = 0; i < GCtrl.Length; i++)
    {
        if (GCtrl[i] == None || GCtrl[i].PlayerReplicationInfo == None)
            continue;    // left since the roster was built (DisplayNote's can be a second old)
        bVote = TrkVoteOff[TrackIndex(GCtrl[i].PlayerReplicationInfo.PlayerID)] != 0;
        if (GTeam[i] == 0)
        {
            S0++;
            if (bVote) V0++;
        }
        else
        {
            S1++;
            if (bVote) V1++;
        }
    }
    return S0 > 0 && S1 > 0 && V0 * 100 > S0 * VoteOffPercent && V1 * 100 > S1 * VoteOffPercent;
}

// "Votes off: Red 2/3 | Blue 1/3 | Need more than 50% of each team to pass."
// (VoteOffPercent, set in WebAdmin)
function string VoteText()
{
    local int V0, V1, S0, S1;

    VotePasses(V0, V1, S0, S1);
    return "Votes off: Red " $ V0 $ "/" $ S0 $ " | Blue " $ V1 $ "/" $ S1
         $ " | Need more than " $ VoteOffPercent $ "% of each team to pass.";
}

function ClearVotes()
{
    local int i;

    for (i = 0; i < TrkVoteOff.Length; i++)
        TrkVoteOff[i] = 0;
    bVotedOff = false;
}

function bool IsAdmin(PlayerController PC)
{
    return PC.PlayerReplicationInfo != None && PC.PlayerReplicationInfo.bAdmin;
}

// True for a ratings entry with the stats bot's starting values (not rated in
// CTF yet). Without an Elo, LookupRating scores it as an unknown player.
function bool AtDefault(float Mu, float Sigma)
{
    return Mu == BotStartMu && Sigma >= 8.3;
}

// !teams: sizes, gap and (with enough players, or for admins) the averages.
function ShowTeams(PlayerController PC)
{
    local string S;

    BuildRoster();
    S = ShortSummary(IsAdmin(PC));
    if (BalancingActive())
        Tell(PC, S, SizeNote());
    else
        Tell(PC, S, SizeNote() $ Chr(10) $ "Balancing is off (" $ InactiveReason() $ ").");
}

// !rank: the player's own score, as balancing uses it, and their place among
// the rated players in the ratings file and among the players in this game.
// Only the player asking sees it.
function ShowRank(PlayerController PC)
{
    BuildRoster();
    TellRank(PC);
}

// bShowRankOnJoin: the same, once per map, a few seconds after a player is
// first seen on a team (players reconnect at each map change), so their
// screen has settled. Then, with bChatCommands, a player new here (not on
// the last map's teams: NewHere) is told about !help. Uses the roster just
// built by SlowTimer.
function ShowRanksOnJoin()
{
    local array<PlayerController> Due;
    local int i, T;

    for (i = 0; i < GCtrl.Length; i++)
    {
        if (PlayerController(GCtrl[i]) == None)
            continue;
        T = TrackIndex(GCtrl[i].PlayerReplicationInfo.PlayerID);
        if (TrkRankShown[T] == 0 && Level.TimeSeconds - TrkJoin[T] >= RankOnJoinDelay)
        {
            TrkRankShown[T] = 1;
            Due[Due.Length] = PlayerController(GCtrl[i]);
        }
    }
    for (i = 0; i < Due.Length; i++)
    {
        if (bShowRankOnJoin)
            TellRank(Due[i]);
        if (bChatCommands && NewHere(Due[i]))
            Tell(Due[i], "Use " $ Cmd("!help") $ " for balancer commands.");
    }
}

// Not on the last map's teams (the history's line-ups): a first join, not a
// player back after the map change. Without a history, everyone is.
function bool NewHere(PlayerController PC)
{
    return !HistoryReady() || History.TeamOn(RosterKey(PC), 0) < 0;
}

// Needs the roster built (BuildRoster).
function TellRank(PlayerController PC)
{
    local float Elo, Mu, Sg, Rt, Score;
    local int i, k, nRated, nAbove, nAboveHere;
    local bool bRated;
    local string S;

    bRated = LookupRating(Locs(PC.GetPlayerIDHash()), Elo, Mu, Sg, Rt) && !AtDefault(Mu, Sg);
    Score = MetricScore(Elo, Mu);
    k = RosterIndexOf(PC);
    if (k >= 0)
        Score = GScore[k];    // what balancing uses (the test build can override it)

    if (bRated)
    {
        for (i = 0; i < CacheGuid.Length; i++)
        {
            if (AtDefault(CacheMu[i], CacheSigma[i]) || CacheSame[i] != 0)
                continue;    // not rated yet, or a member's other GUID (counted once)
            nRated++;
            if (MetricScore(CacheElo[i], CacheMu[i]) > Score)
                nAbove++;
        }
        S = "Your rating is " $ Fmt1(Score) $ ": #" $ (nAbove + 1) $ " of " $ nRated $ " rated players";
    }
    else
        S = "Your rating is " $ Fmt1(Score) $ ", the default: you are not rated yet";

    if (k >= 0)
    {
        for (i = 0; i < GCtrl.Length; i++)
            if (GScore[i] > Score)
                nAboveHere++;
        if (bRated)
            S = S $ ", #" $ (nAboveHere + 1) $ " of " $ GCtrl.Length $ " in this game";
        else
            S = S $ ". #" $ (nAboveHere + 1) $ " of " $ GCtrl.Length $ " in this game";
    }
    S = S $ ".";
    if (bRated)
        Tell(PC, S, Chr(10) $ "Mu " $ Fmt1(Mu) $ " | Sigma " $ Fmt1(Sg) $ " | Elo " $ Fmt1(Elo));
    else
        Tell(PC, S);
}

// !rankall (admins): everyone on a team, best score first, then the teams.
function ShowRankAll(PlayerController PC)
{
    local array<int> Order;
    local int i, j, n;
    local float Elo, Mu, Sg, Rt;
    local string Note;

    // Admins always; players only with bRankAllForEveryone (and bChatCommands)
    if (!IsAdmin(PC) && !(bRankAllForEveryone && bChatCommands))
    {
        Tell(PC, Cmd("!rankall") $ " is for admins only.");
        return;
    }
    n = BuildRoster();
    if (n == 0)
    {
        Tell(PC, "Nobody is on a team.");
        return;
    }
    for (i = 0; i < n; i++)
    {
        j = Order.Length;
        while (j > 0 && GScore[Order[j - 1]] < GScore[i])
            j--;
        Order.Insert(j, 1);
        Order[j] = i;
    }
    Tell(PC, n $ " players by rating (" $ ScoreFormula() $ "), best first:");
    for (j = 0; j < n; j++)
    {
        i = Order[j];
        Note = "";
        if (PlayerController(GCtrl[i]) == None)
            Note = ", bot";
        else if (!LookupRating(Locs(PlayerController(GCtrl[i]).GetPlayerIDHash()), Elo, Mu, Sg, Rt)
                 || AtDefault(Mu, Sg))
            Note = ", not rated yet";
        Tell(PC, "#" $ (j + 1) $ "  " $ Fmt1(GScore[i]) $ "  " $ GCtrl[i].PlayerReplicationInfo.PlayerName
            $ " (" $ TeamName(GTeam[i]) $ ")" $ Note);
    }
    Tell(PC, ShortSummary(IsAdmin(PC)), SizeNote());    // averages for players only with enough of them
}

// Turns automatic balancing on/off for admins. Saved, so it survives map changes.
// On means on: tournament mode (WebAdmin) is cleared too. Only a server
// password (bAutoTournamentOnPassword) can still keep it off, and the admin is
// told so rather than "now ON". A change is announced to everyone at once
// (AnnounceOnOff, as SlowTimer would 2 s later), the admin included, so they
// get no line of their own then; only when nothing changed for the players.
function SetAdminSwitch(PlayerController PC, bool bOn)
{
    local string Cleared, WasReason;
    local bool bNow;

    if (PC.PlayerReplicationInfo == None || !PC.PlayerReplicationInfo.bAdmin)
    {
        Tell(PC, "Only admins can turn team balancing on or off.");
        return;
    }
    WasReason = InactiveReason();    // "" while it is on
    bEnabled = bOn;
    default.bEnabled = bOn;    // ReadLiveSettings copies the defaults every 2 s
    if (bOn && bTournamentMode)
    {
        bTournamentMode = false;
        default.bTournamentMode = false;
        Cleared = " (tournament mode cleared)";
    }
    SaveConfig();
    if (bOn && bVotedOff)
    {
        ClearVotes();
        Log("[TeamBalance] the players' votes to turn balancing off were cleared by admin " $ PC.PlayerReplicationInfo.PlayerName);
    }
    if (bOn)
        Log("[TeamBalance] switched ON by admin " $ PC.PlayerReplicationInfo.PlayerName $ Cleared);
    else
        Log("[TeamBalance] switched OFF by admin " $ PC.PlayerReplicationInfo.PlayerName);

    bNow = BalancingActive();
    if (bNow != bWasActive)
    {
        bWasActive = bNow;
        AnnounceOnOff(bNow);    // "Team balancing ON" / "Team balancing OFF | Switched off."
    }
    else if (bOn && bNow)
        Tell(PC, "Team balancing is already ON.");
    else if (bOn)
        Tell(PC, "Team balancing is switched on, but stays off (" $ InactiveReason() $ ").");
    else if (WasReason != "")
        Tell(PC, "Team balancing is switched off. It was already off (" $ WasReason $ ").");
    else
        Tell(PC, "Team balancing is switched off.");
}

function Mutate(string MutateString, PlayerController Sender)
{
    local string M;

    M = Locs(MutateString);
    if (M == "teamsdisplay")    // for a key: bind F6 "mutate teamsdisplay" (or TeamsDisplay, on the client)
        PeekDisplay(Sender);
    if (M == "teamsdisplay pin")
        PeekDisplay(Sender, true);
    if (M == "tbmenu" || M == "teamsdisplay menu")
        OpenDisplayMenu(Sender);
    if (IsChatCommand("!" $ M))
        HandleChat(Sender, "!" $ MutateString);
    Super.Mutate(MutateString, Sender);
}

// !balance, at the next slow tick. An admin's always runs a check, whatever
// the settings (balancing off, voted off, tournament mode, no team changes
// during the match, by skill only before it, too few players, near the end):
// it aims for the target, may move or swap anyone (preferring players not
// moved yet, also past MaxMovesPerPlayer), and what it queues goes ahead
// (PendAdmin). Never a flag carrier, and a living player still switches as
// MOVE/SWAP timing says. One switch at a time: one already waiting comes
// first.
function ProcessPending()
{
    local bool bAdmin;

    if (PendingPC == None)
        return;

    BuildRoster();
    bAdmin = IsAdmin(PendingPC);
    if (!BalancingActive() && !bAdmin)
        Tell(PendingPC, "Team balancing is off (" $ InactiveReason() $ ").");
    else if (ChangesFrozen() && !bAdmin)
        Tell(PendingPC, "Teams are only balanced before the match on this server.");
    else if (!UnevenTeams() && !SkillChecksNow() && !bAdmin)
        Tell(PendingPC, "Balancing by skill is off during the match."
            $ " Teams are only changed when they are 2 or more players apart.");
    else if (!UnevenTeams() && GCtrl.Length < MinPlayersForBalance && !bAdmin)
        Tell(PendingPC, "Team balancing needs at least " $ MinPlayersForBalance
            $ " human players (bots and spectators don't count).");
    else
    {
        // a check runs (sizes 2 or more apart are fixed whatever the settings):
        // its outcome is announced, so the players' cooldown starts
        if (!bAdmin)
            LastCmdTime = Level.TimeSeconds;
        bAdminCheck = bAdmin;
        CheckAsker = PendingPC.PlayerReplicationInfo;
        RunBalance(false, PendingPC);
        bAdminCheck = false;
        CheckAsker = None;
    }

    PendingPC = None;
}

// The outcome of a player's !balance check when nothing changes (RunBalance):
// a chat line for everyone with who asked, so nobody asks again within the
// cooldown without knowing why ("Sam requested a balance check. Teams are
// even."). No notice at the top: those are for moves. With bAnnounce off,
// only the asker is told.
function AnnounceCheck(PlayerController Asker, string Result, string Details)
{
    local string Msg;

    Msg = Result;
    if (Asker.PlayerReplicationInfo != None)
        Msg = Asker.PlayerReplicationInfo.PlayerName $ " requested a balance check. " $ Result;
    if (bAnnounce)
        Announce(Msg, Details);
    else
        Tell(Asker, Msg, Details);
}

//=============================================================================
// Sightings (raw IP is written; the admin script hashes it and discards it)
//=============================================================================
function RecordSightings()
{
    local int i, k;
    local bool bSeen;
    local string Hash, Addr, IP;
    local PlayerController PC;
    local TeamBalanceSightings S;

    for (i = 0; i < GCtrl.Length; i++)
    {
        PC = PlayerController(GCtrl[i]);
        if (PC == None) continue;
        Hash = Locs(PC.GetPlayerIDHash());
        if (Hash == "") continue;

        bSeen = false;
        for (k = 0; k < SeenGuid.Length; k++)
            if (SeenGuid[k] == Hash) { bSeen = true; break; }
        if (bSeen) continue;
        SeenGuid[SeenGuid.Length] = Hash;

        Addr = PC.GetPlayerNetworkAddress();     // "ip:port" - drop the port
        k = InStr(Addr, ":");
        if (k >= 0) IP = Left(Addr, k);
        else        IP = Addr;

        S = new(None, Hash) class'TeamBalanceSightings';
        S.Record(PC.PlayerReplicationInfo.PlayerName, IP, Timestamp());
    }
}

//=============================================================================
// Helpers
//=============================================================================
// Every message goes two ways: a short line on screen, and a chat line that
// adds Details (team averages, reasons) and stays in the chat history.
// On screen: with bTopMessages, a TeamBalanceMessage notice (plain-text
// replies such as !teams go to chat only); otherwise center-screen text when
// bCenterMessages. The notice goes through the player's display link once
// their client has it (NoticeLink): the same text, coloured here as
// TeamBalanceMsg_V3 would, at the top or the bottom as the player picked
// (NoticePlace). Until then, TeamBalanceMsg_V3 shows it at the top.
// Messages are sent to each player directly: Level.Game.Broadcast shares a
// 200-characters-per-second budget with player chat and silently drops the rest.
function SendNotice(PlayerController PC, int Switch, PlayerReplicationInfo P1, PlayerReplicationInfo P2,
                    string Msg, string Details, bool bQuiet)
{
    local int i;
    local string Rest, Part;
    local TeamBalanceTeams L;

    if (PC == None)
        return;
    if (bTopMessages)
    {
        if (Switch >= 0)
            L = NoticeLink(PC);
        if (L != None)
        {
            if (L.NoticeChoice != 3)    // chat only: the chat line below is all
                L.ClientNotice(class'TeamBalanceMsg_V3.TeamBalanceMessage'.static.BuildString(Switch, P1, P2, true),
                    NoticeKind(Switch), YouWaitSeconds);
        }
        else if (Switch >= 0 && NoticePlace != 2)    // not with the server's choice chat only
            PC.ReceiveLocalizedMessage(class'TeamBalanceMsg_V3.TeamBalanceMessage', Switch, P1, P2);
    }
    // TeamMessage with no sender, not ClientMessage: ClientMessage passes the
    // player's own PRI, so the chat log showed "<their name>: [TeamBalance] ..."
    // as if they had typed it.
    else if (bCenterMessages)
        PC.TeamMessage(None, Msg, 'CriticalEvent');
    if (bQuiet)
        return;
    // Details go after " | " on the same line; each part after a line break
    // (Chr(10)) is a chat line of its own.
    i = InStr(Details, Chr(10));
    if (i >= 0)
    {
        Rest = Mid(Details, i + 1);
        Details = Left(Details, i);
    }
    if (Details != "")
        Msg = Msg $ " | " $ Details;
    SendChatLine(PC, Prefixed(Msg),
        YouWaitSeconds > 0 && class'TeamBalanceMsg_V3.TeamBalanceMessage'.static.IsWaitSwitch(Switch));
    while (Rest != "")
    {
        i = InStr(Rest, Chr(10));
        if (i >= 0)
        {
            Part = Left(Rest, i);
            Rest = Mid(Rest, i + 1);
        }
        else
        {
            Part = Rest;
            Rest = "";
        }
        if (Part != "")
            SendChatLine(PC, Prefixed(Part));
    }
}

// A notice's kind for the display link (TeamBalanceTeams.ClientNotice): 0 for
// everyone, 1 for the player concerned ("You ..."), 2 for the player waiting
// to be switched, kept up until the switch (YouWaitSeconds; UnpinWaiting).
function byte NoticeKind(int Switch)
{
    if (Switch < 20)
        return 0;
    if (YouWaitSeconds > 0 && class'TeamBalanceMsg_V3.TeamBalanceMessage'.static.IsWaitSwitch(Switch))
        return 2;
    return 1;
}

// A chat line with ChatPrefix ("[TB]") in front.
function string Prefixed(string S)
{
    if (ChatPrefix == "")
        return S;
    return ChatPrefix $ " " $ S;
}

// Details as one log line: line breaks become " | ", colour codes go.
static function string OneLine(string S)
{
    S = Repl(NoColors(S), Chr(10), " | ");
    if (Left(S, 3) == " | ")
        S = Mid(S, 3);
    return S;
}

// A command in a chat line ("!teams"), in the HUD's gold (yellow) so it
// stands out from the white text, then back to white. The game marks keys and
// commands in its own hints in yellow too (GameInfo.BindColor, a darker
// shade); green would look like team chat. A colour code is Chr(27) and the
// red, green and blue values, each 1-255 (a 0 would end the string); it takes
// no room on screen.
static function string Cmd(string S)
{
    return Chr(27) $ Chr(255) $ Chr(255) $ Chr(1) $ S $ Chr(27) $ Chr(255) $ Chr(255) $ Chr(255);
}

// S without colour codes, for the server log.
static function string NoColors(string S)
{
    local int i;

    i = InStr(S, Chr(27));
    while (i >= 0)
    {
        S = Left(S, i) $ Mid(S, i + 4);
        i = InStr(S, Chr(27));
    }
    return S;
}

// A chat line that stays on screen for ChatSeconds, through the player's
// TeamBalanceChat. Until that has reached the player (or with ChatSeconds 0)
// the game's own way: TeamMessage with no sender, shown for 3 seconds.
// bPin: a "you will switch" line; it and its top notice stay up for
// YouWaitSeconds or until the switch is done (UnpinWaiting).
function SendChatLine(PlayerController PC, string S, optional bool bPin)
{
    local TeamBalanceChat L;

    if (bMsgPackage && (ChatSeconds > 0 || bPin))
    {
        L = ChatLinkFor(PC);
        if (L != None && L.bReady)
        {
            if (bPin)
                L.ClientPin(S, YouWaitSeconds);
            else
                L.ClientChat(S, ChatSeconds);
            return;
        }
    }
    PC.TeamMessage(None, S, 'Event');
}

// C's switch is done or cancelled: remove their "you will switch" notice and
// chat line now (ClientUnpin; the notice from their display link:
// ClientUnpinNotice), so they never contradict what happened.
function UnpinWaiting(Controller C)
{
    local int i;
    local TeamBalanceTeams L;

    if (YouWaitSeconds <= 0 || PlayerController(C) == None)
        return;
    for (i = 0; i < ChatPC.Length; i++)
        if (ChatPC[i] == C && ChatLink[i] != None && ChatLink[i].bReady)
            ChatLink[i].ClientUnpin();
    L = NoticeLink(PlayerController(C));
    if (L != None)
        L.ClientUnpinNotice();
}

// PC's TeamBalanceChat, made the first time it is needed.
function TeamBalanceChat ChatLinkFor(PlayerController PC)
{
    local int i;

    for (i = 0; i < ChatPC.Length; i++)
        if (ChatPC[i] == PC)
            return ChatLink[i];
    // Only real players: WebAdmin's spectator has no connection (Player).
    if (PC.Player == None)
        return None;
    i = ChatPC.Length;
    ChatPC[i]   = PC;
    ChatLink[i] = Spawn(class'TeamBalanceMsg_V3.TeamBalanceChat', PC);
    return ChatLink[i];
}

// Every slow tick: a TeamBalanceChat for each player (made early, so it has
// reached them before the first line), and none for players who left.
function UpdateChatLinks()
{
    local Controller C;
    local int i;

    i = 0;
    while (i < ChatPC.Length)
    {
        if (ChatPC[i] == None || ChatPC[i].bDeleteMe || ChatLink[i] == None)
        {
            if (ChatLink[i] != None)
                ChatLink[i].Destroy();
            ChatPC.Remove(i, 1);
            ChatLink.Remove(i, 1);
        }
        else
            i++;
    }
    if ((ChatSeconds <= 0 && YouWaitSeconds <= 0) || !bMsgPackage)
        return;
    for (C = Level.ControllerList; C != None; C = C.NextController)
        if (PlayerController(C) != None)
            ChatLinkFor(PlayerController(C));
}

// Public message with a TeamBalanceMessage switch (-1 = text only).
// Msg may be left empty; it is then the switch's text. LogDetails, if given,
// replaces Details in the server log (e.g. the full team line instead of the
// short one players see). ChatMsg, if given, is the chat line instead of Msg
// ("Sam will swap with Alex to boost Red."); the log keeps Msg first (the
// analysis scripts read it) and adds ChatMsg at the end.
function AnnounceMsg(int Switch, PlayerReplicationInfo P1, PlayerReplicationInfo P2, string Msg, string Details,
                     optional string LogDetails, optional string ChatMsg)
{
    local Controller C;

    if (Switch >= 0 && Msg == "")
        Msg = class'TeamBalanceMsg_V3.TeamBalanceMessage'.static.GetString(Switch, P1, P2);
    if (ChatMsg == "")
        ChatMsg = Msg;
    if (bAnnounce)
        for (C = Level.ControllerList; C != None; C = C.NextController)
            if (PlayerController(C) != None && !GetsOwnNotice(PlayerController(C), Switch, P1, P2))
                SendNotice(PlayerController(C), Switch, P1, P2, ChatMsg, Details, false);
    if (LogDetails == "")
        LogDetails = OneLine(Details);
    if (ChatMsg != Msg && LogDetails != "")
        LogDetails = LogDetails $ " | " $ NoColors(ChatMsg);
    else if (ChatMsg != Msg)
        LogDetails = NoColors(ChatMsg);
    if (LogDetails != "")
        Log("[TeamBalance] " $ NoColors(Msg) $ " | " $ LogDetails);
    else
        Log("[TeamBalance] " $ NoColors(Msg));
}

// True for a player a move/swap notice is about: with bNotifyMoved they get
// their own "You ..." line instead, so they don't see two lines for one event.
function bool GetsOwnNotice(PlayerController PC, int Switch, PlayerReplicationInfo P1, PlayerReplicationInfo P2)
{
    if (!bNotifyMoved || PC.PlayerReplicationInfo == None)
        return false;
    if ((Switch < MSG_QUEUED || Switch > MSG_SWAPPED) && Switch != MSG_NEWPLAYER && Switch != MSG_NEWPLAYER + 1)
        return false;
    return PC.PlayerReplicationInfo == P1 || PC.PlayerReplicationInfo == P2;
}

function Announce(string Msg, optional string Details)
{
    AnnounceMsg(-1, None, None, Msg, Details);
}

function AnnounceOnOff(bool bOn)
{
    if (bOn)
        AnnounceMsg(MSG_ON, None, None, "", "");
    else if (bVotedOff && !OffByAdmin())
        AnnounceMsg(MSG_OFF, None, None, "", Chr(10) $ "Voted off by the players for this map. Type "
            $ Cmd("!voteon") $ " to take your vote back.");
    else
        AnnounceMsg(MSG_OFF, None, None, "", Sentence(InactiveReason()));
}

// Chat details read as sentences: "no longer needed" -> "No longer needed."
static function string Sentence(string S)
{
    local string Last;

    if (S == "")
        return S;
    S = Caps(Left(S, 1)) $ Mid(S, 1);
    Last = Right(S, 1);
    if (Last != "." && Last != "!" && Last != "?")
        S = S $ ".";
    return S;
}

// Private message to one player. Held until the end of the tick (FlushTells)
// so it lands after any public message sent in the same tick.
function TellMsg(PlayerController PC, int Switch, PlayerReplicationInfo P1, PlayerReplicationInfo P2,
                 string Msg, string Details, optional bool bQuiet)
{
    local int n;

    if (PC == None)
        return;
    if (Switch >= 0 && Msg == "")
        Msg = class'TeamBalanceMsg_V3.TeamBalanceMessage'.static.GetString(Switch, P1, P2);
    n = OutPC.Length;
    OutPC[n]     = PC;
    OutSwitch[n] = Switch;
    OutPRI1[n]   = P1;
    OutPRI2[n]   = P2;
    OutMsg[n]    = Msg;
    OutDetail[n] = Details;
    if (bQuiet) OutQuiet[n] = 1;
    else        OutQuiet[n] = 0;
}

function Tell(PlayerController PC, string Msg, optional string Details)
{
    TellMsg(PC, -1, None, None, Msg, Details);
}

function FlushTells()
{
    local int i;

    for (i = 0; i < OutPC.Length; i++)
        SendNotice(OutPC[i], OutSwitch[i], OutPRI1[i], OutPRI2[i], OutMsg[i], OutDetail[i], OutQuiet[i] != 0);
    OutPC.Length     = 0;
    OutSwitch.Length = 0;
    OutPRI1.Length   = 0;
    OutPRI2.Length   = 0;
    OutMsg.Length    = 0;
    OutDetail.Length = 0;
    OutQuiet.Length  = 0;
}

// The score as shown in the log and to admins, e.g. "0.70 x Mu + 0.077 x Elo".
function string ScoreFormula()
{
    return FmtW(MuWeight) $ " x Mu + " $ FmtW(EloWeight) $ " x Elo";
}

static function string TeamName(int T)
{
    if (T == 0) return "Red";
    return "Blue";
}

static function string Fmt1(float V)
{
    local int I;
    local string Sign;

    I = Round(V * 10.0);
    if (I < 0) { Sign = "-"; I = -I; }
    // Not I % 10: UnrealScript's % is float-only and would print "0.00".
    return Sign $ (I / 10) $ "." $ (I - (I / 10) * 10);
}

// Two decimals (weights such as 0.15 would print as 0.2 with Fmt1).
static function string Fmt2(float V)
{
    local int I;
    local string Sign;

    I = Round(V * 100.0);
    if (I < 0) { Sign = "-"; I = -I; }
    return Sign $ (I / 100) $ "." $ PadTwo(I - (I / 100) * 100);
}

// A weight: two decimals, three when it has a third ("0.70", "0.077").
static function string FmtW(float V)
{
    local int I;
    local string Sign;

    I = Round(V * 1000.0);
    if (I - (I / 10) * 10 == 0)
        return Fmt2(V);
    if (I < 0) { Sign = "-"; I = -I; }
    return Sign $ (I / 1000) $ "." $ PadTwo((I - (I / 1000) * 1000) / 10) $ (I - (I / 10) * 10);
}

static function string PadTwo(int V)
{
    if (V < 10) return "0" $ V;
    return string(V);
}

function string Timestamp()
{
    return Level.Year $ "-" $ PadTwo(Level.Month) $ "-" $ PadTwo(Level.Day) $ " "
         $ PadTwo(Level.Hour) $ ":" $ PadTwo(Level.Minute);
}

//=============================================================================
// WebAdmin
//=============================================================================
static function FillPlayInfo(PlayInfo PlayInfo)
{
    local string GS, GM;

    Super.FillPlayInfo(PlayInfo);

    // Two WebAdmin pages: all settings, and everything about the notices
    // (who sees them, where, how big, how long, and their wording). Settings
    // are listed in weight order; the version in the first page's name shows
    // which build is running. Weight (5th argument) is a byte: keep it under 256.
    GS = "Team Balance (v" $ Version $ ")";
    GM = "Team Balance Messages";

    // general
    PlayInfo.AddSetting(GS, "bEnabled",                  "Enabled",                                    0, 5, "Check");
    PlayInfo.AddSetting(GS, "bTournamentMode",           "Tournament mode (balancing off)",            0, 10, "Check");
    PlayInfo.AddSetting(GS, "bAutoTournamentOnPassword", "Tournament mode when a password is set",     0, 15, "Check");
    PlayInfo.AddSetting(GS, "bBalanceOnMatchStart",      "Before the match: balance the teams",        0, 20, "Check");
    PlayInfo.AddSetting(GS, "MinPlayersForBalance",      "Min human players to balance",               0, 25, "Text", "3;1:32");
    // when to act
    PlayInfo.AddSetting(GS, "ToleranceMode",             "Tolerance and target set as",                0, 27, "Select",
        "0;Win chance (points worked out from the ratings);1;Score points (fixed)");
    PlayInfo.AddSetting(GS, "ToleranceWinChance",        "Win chance: act when the stronger team's chance is above (%)", 0, 28, "Text", "9;50.0:99.0");
    PlayInfo.AddSetting(GS, "TargetWinChance",           "Win chance: aim for this after balancing (%)", 0, 29, "Text", "9;50.0:99.0");
    PlayInfo.AddSetting(GS, "Tolerance",                 "Score points: tolerance (team gap before acting)", 0, 30, "Text", "8;0.0:1000.0");
    PlayInfo.AddSetting(GS, "TargetGap",                 "Score points: target gap after balancing",   0, 35, "Text", "8;0.0:1000.0");
    PlayInfo.AddSetting(GS, "bUnevenTotals",             "Uneven teams: compare team totals (off = averages)", 0, 37, "Check");
    PlayInfo.AddSetting(GS, "ExtraPlayerPoints",         "Uneven teams: points added per extra player", 0, 38, "Text", "6;0.0:100.0");
    PlayInfo.AddSetting(GS, "EscalationFactor",          "Big-gap escalation (x tolerance, 0 = off)",  0, 40, "Text", "5;0.0:20.0");
    PlayInfo.AddSetting(GS, "MoveCooldown",              "Cooldown: seconds after a switch before the next", 0, 45, "Text", "4;0:600");
    PlayInfo.AddSetting(GS, "bNoMidMatchChanges",        "Mid-match: no team changes at all",          0, 46, "Check");
    PlayInfo.AddSetting(GS, "bMidMatchBalance",          "Mid-match: balance by skill (off = only fix teams 2+ players apart)", 0, 47, "Check");
    PlayInfo.AddSetting(GS, "bJoinSwaps",                "Mid-match: swap a player who joins with one on the other team if needed", 0, 48, "Check");
    PlayInfo.AddSetting(GS, "bLeaveRebalance",           "Mid-match: after a player leaves, move or swap a player if needed", 0, 49, "Check");
    PlayInfo.AddSetting(GS, "LeaveWaitSeconds",          "Mid-match: seconds to wait after a player leaves", 0, 49, "Text", "3;0:300");
    PlayInfo.AddSetting(GS, "bRefuseUnfairSwitches",     "Mid-match: refuse a player's own switch that makes the teams unfair", 0, 49, "Check");
    PlayInfo.AddSetting(GS, "IdleSeconds",               "Mid-match: move idle players to spectators after N seconds (0 = off)", 0, 49, "Text", "3;0:600");
    PlayInfo.AddSetting(GS, "JoinGraceSeconds",          "Mid-match: only players newer than this (s) can be moved", 0, 50, "Text", "4;0:3600");
    PlayInfo.AddSetting(GS, "MaxMovesPerPlayer",         "Max moves per player per map",               0, 55, "Text", "3;0:10");
    PlayInfo.AddSetting(GS, "EndGuardSeconds",           "No moves in the last N seconds",             0, 60, "Text", "4;0:3600");
    PlayInfo.AddSetting(GS, "GoalGuardCaps",             "No moves when a team is within N caps of goal", 0, 65, "Text", "3;0:10");
    // move and swap timing
    PlayInfo.AddSetting(GS, "MoveMode",                  "MOVE timing (one player changes team)",      0, 70, "Select",
        "0;At that player's next death;1;At once (player taken out, respawned on new team)");
    PlayInfo.AddSetting(GS, "DeferredMoveTimeout",       "MOVE: cancel a waiting move after N seconds", 0, 75, "Text", "4;0:3600");
    PlayInfo.AddSetting(GS, "SwapMode",                  "SWAP timing (two players trade teams)",      0, 80, "Select",
        "0;When both are dead at the same moment;1;When either dies (the other is taken out);2;At once (both taken out)");
    PlayInfo.AddSetting(GS, "DeferredSwapTimeout",       "SWAP: cancel a waiting swap after N seconds", 0, 85, "Text", "4;0:3600");
    // between maps
    PlayInfo.AddSetting(GS, "bMixTeams",                 "Mix up last map's teams before the start",   0, 87, "Check");
    PlayInfo.AddSetting(GS, "HistoryMaps",               "Remember moves and teams for N maps (0 = off)", 0, 88, "Text", "2;0:20");
    PlayInfo.AddSetting(GS, "HistoryIdleMinutes",        "Forget moves and teams after N minutes without play (0 = never)", 0, 89, "Text", "4;0:9999");
    PlayInfo.AddSetting(GS, "SpreadMargin",              "Spread moves: extra gap allowed to pick a less-moved player", 0, 90, "Text", "8;0.0:100.0");
    // before the match
    PlayInfo.AddSetting(GS, "TeamDisplaySeconds",        "Before the match: show the teams at most N seconds (0 = off)", 0, 91, "Text", "3;0:180");
    PlayInfo.AddSetting(GS, "TeamDisplayPerPlayer",      "Before the match: 15 s plus N seconds per player", 0, 92, "Text", "2;0:30");
    PlayInfo.AddSetting(GS, "TeamDisplayJoinSeconds",    "Before the match: N seconds more for each player who arrives", 0, 93, "Text", "3;0:120");
    PlayInfo.AddSetting(GS, "bSwitchRequests",           "Before the match: right-click asks to switch teams", 0, 94, "Check");
    PlayInfo.AddSetting(GS, "bCountryFlags",             "Team display: country flags before the names", 0, 95, "Check");
    PlayInfo.AddSetting(GS, "bDisplayRatings",           "Team display: each player's rating at the end of their row", 0, 96, "Check");
    PlayInfo.AddSetting(GS, "MultiKillsFrom",            "Team display: multi-kills shown from", 0, 97, "Select",
        "2;Double Kill (all);3;Multi Kill (no Double Kill);4;Mega Kill;5;Ultra Kill;6;Monster Kill;7;Ludicrous Kill;8;Holy Shit only;9;None");
    PlayInfo.AddSetting(GS, "TeamDisplayPeekSeconds",    "During the match: !teams shows the teams for N seconds", 0, 98, "Text", "2;3:60");
    // player scores
    PlayInfo.AddSetting(GS, "MuWeight",                 "Mu weight",                                  0, 99, "Text", "8;0.0:100.0");
    PlayInfo.AddSetting(GS, "EloWeight",                 "Elo weight",                                 0, 100, "Text", "8;0.0:100.0");
    PlayInfo.AddSetting(GS, "DefaultUnknownRating",      "Unknown players: mu",                        0, 105, "Text", "8;0.0:100.0");
    PlayInfo.AddSetting(GS, "DefaultUnknownElo",         "Unknown players: Elo",                       0, 115, "Text", "8;0.0:10000.0");
    PlayInfo.AddSetting(GS, "LiveRatingsURL",            "Live ratings URL (http://..., empty = off)",  0, 120, "Text", "80");
    PlayInfo.AddSetting(GS, "LiveRatingsURL_BR",         "Live ratings URL, Bombing Run (empty = the CTF address with _BR)", 0, 121, "Text", "80");
    PlayInfo.AddSetting(GS, "LiveRatingsURL_TAM",        "Live ratings URL, TAM (empty = the CTF address with _TAM)", 0, 122, "Text", "80");
    PlayInfo.AddSetting(GS, "bNameProtection",           "Name protection: rename players who use a registered player's name", 0, 123, "Check");
    PlayInfo.AddSetting(GS, "LiveNamesURL",              "Live names URL (empty = TeamBalanceNames.ini next to the ratings)", 0, 124, "Text", "80");
    // chat commands and logging
    PlayInfo.AddSetting(GS, "bChatCommands",             "Enable !balance / !teams / !rank",           0, 125, "Check");
    PlayInfo.AddSetting(GS, "ChatCommandCooldown",       "!balance cooldown for players (s)",          0, 130, "Text", "4;0:600");
    PlayInfo.AddSetting(GS, "bAllowVoteOff",             "Players can vote balancing off for the map (!voteoff)", 0, 132, "Check");
    PlayInfo.AddSetting(GS, "VoteOffPercent",            "Vote off: more than N% of each team",        0, 133, "Text", "3;0:99");
    PlayInfo.AddSetting(GS, "bShowRankOnJoin",           "Tell players their rating when they join",   0, 135, "Check");
    PlayInfo.AddSetting(GS, "bRankAllForEveryone",       "Everyone can use !rankall (not only admins)", 0, 137, "Check");
    PlayInfo.AddSetting(GS, "bLogSightings",             "Record GUID sightings",                      0, 140, "Check");
    PlayInfo.AddSetting(GS, "bLogSpectatorJoins",        "Stats: team line for spectators who join",   0, 145, "Check");

    // who sees notices, where, how big, how long
    PlayInfo.AddSetting(GM, "bAnnounce",                 "Show balancing news to everyone",            0, 10, "Check");
    PlayInfo.AddSetting(GM, "bNotifyMoved",              "Tell moved players privately",               0, 20, "Check");
    PlayInfo.AddSetting(GM, "bTopMessages",              "Notices on screen (at the top or the bottom)", 0, 30, "Check");
    PlayInfo.AddSetting(GM, "NoticePlace",               "Notices: where (players can pick their own)", 0, 32, "Select",
        "0;At the top;1;At the bottom;2;Chat only");
    PlayInfo.AddSetting(GM, "BottomNoticeY",             "Bottom notices: how far down (% of the screen height)", 0, 34, "Text", "3;30:95");
    PlayInfo.AddSetting(GM, "bCenterMessages",           "Notices center-screen (if not on screen)",  0, 40, "Check");
    PlayInfo.AddSetting(GM, "NoticeFontSize",            "Top notice size (everyone)",                 0, 50, "Select",
        "-2;17 pt;-1;21 pt;0;24 pt;1;29 pt (as CTF alerts);2;37 pt");
    PlayInfo.AddSetting(GM, "YouNoticeFontSize",         "Top notice size (player concerned)",         0, 60, "Select",
        "-2;17 pt;-1;21 pt;0;24 pt;1;29 pt (as CTF alerts);2;37 pt");
    PlayInfo.AddSetting(GM, "BottomNoticeFontSize",      "Bottom notice size (everyone)",              0, 62, "Select",
        "-2;17 pt;-1;21 pt;0;24 pt;1;29 pt (as CTF alerts);2;37 pt");
    PlayInfo.AddSetting(GM, "BottomYouNoticeFontSize",   "Bottom notice size (player concerned)",      0, 64, "Select",
        "-2;17 pt;-1;21 pt;0;24 pt;1;29 pt (as CTF alerts);2;37 pt");
    PlayInfo.AddSetting(GM, "NoticeSeconds",             "Notice time in seconds (everyone)",          0, 70, "Text", "3;1:60");
    PlayInfo.AddSetting(GM, "YouNoticeSeconds",          "Notice time in seconds (player concerned)",  0, 80, "Text", "3;1:60");
    PlayInfo.AddSetting(GM, "YouWaitSeconds",            "Keep 'you will switch' notice until the switch (max s, 0 = off)", 0, 82, "Text", "3;0:300");
    PlayInfo.AddSetting(GM, "ChatSeconds",               "Chat line time in seconds (0 = game's 3 s)", 0, 85, "Text", "3;0:60");
    PlayInfo.AddSetting(GM, "ChatPrefix",                "Chat line prefix (e.g. [TB], empty = none)", 0, 87, "Text", "20");
    PlayInfo.AddSetting(GM, "MinPlayersToShowRatings",   "Min players to show team averages in chat",  0, 90, "Text", "3;1:32");
    // wording: what everyone sees
    PlayInfo.AddSetting(GM, "MsgQueued",                 "Move queued",                                0, 100, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgMoved",                  "Moved",                                      0, 110, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgNewPlayer",              "New player put on a team",                   0, 120, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgStays",                  "Move cancelled",                             0, 130, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgSwapQueued",             "Swap queued",                                0, 140, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgSwapped",                "Swapped",                                    0, 150, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgBalanced",               "Several moved",                              0, 160, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgEven",                   "Teams within tolerance",                     0, 170, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgOn",                     "Balancing on",                               0, 180, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgOff",                    "Balancing off",                              0, 190, "Text", "60");
    // wording: what the player concerned sees
    PlayInfo.AddSetting(GM, "MsgYouQueued",              "You: move queued",                           0, 200, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgYouMoved",               "You: moved",                                 0, 210, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgYouNewPlayer",           "You (new player): put on a team",            0, 220, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgYouStay",                "You: move cancelled",                        0, 230, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgYouSwap",                "You: swap queued",                           0, 240, "Text", "60");
    PlayInfo.AddSetting(GM, "MsgYouSwapNew",             "You: swapped with a new player",             0, 250, "Text", "60");
}

static event string GetDescriptionText(string PropName)
{
    switch (PropName)
    {
        case "bEnabled":                  return "Master switch for automatic balancing.";
        case "bTournamentMode":           return "Manual override: never move players. Also turns on automatically when a server password is set (see next option).";
        case "bAutoTournamentOnPassword": return "Treat a password-locked server as a tournament and leave teams alone.";
        case "MuWeight":                  return "A player's score is Mu weight x Mu + Elo weight x Elo (Mu = OpenSkill's skill estimate, Elo = the stats bot's Elo). Defaults 0.70 and 0.077: Mu and Elo count equally (Elo's numbers are spread about 9 times wider; for ratings from a stats bot older than FFN 0.2.18, whose Elo is 1.30 times smaller, use 0.10). With the tolerance set as a win chance, the gap limits follow the weights; that is accurate within a few percent while the Elo weight is 0.1 to 0.5 times the Mu weight, or with Elo only (Mu only: limits about 30% too tight, so more switches). With the tolerance in score points, the limits stay fixed: if you scale both weights, scale Tolerance and Target gap by the same factor. Elo weight 0 = Mu only, Mu weight 0 = Elo only.";
        case "EloWeight":                 return "Weight of Elo in the player score (see Mu weight). Default 0.077: Mu and Elo count equally with the Elo of FFN 0.2.18 on (0.10 with an older stats bot, whose Elo is 1.30 times smaller).";
        case "ToleranceMode":             return "How the tolerance and target are set. Win chance (default): as the stronger team's chance of winning, e.g. 60%. At each map the mutator turns them into score points from the ratings (how far apart the players' scores are), so they keep their meaning when the Mu and Elo weights or the ratings change. Score points: a fixed team gap in score points (the two score points settings). Win chance needs at least 20 rated players in the ratings file; with fewer, the score points are used. The points in use show in !balance status and the server log (gap limits).";
        case "ToleranceWinChance":        return "With the tolerance set as win chance: teams are only rebalanced when the stronger team's chance of winning is above this, in percent (60 = 60/40). A chance from all stats logs, an average over many matches. At the default weights, 60% is a gap of about 2.5 points.";
        case "TargetWinChance":           return "With the tolerance set as win chance: when rebalancing, keep going until the stronger team's chance is at or below this, in percent (55 = 55/45, about 1.3 points at the default weights). Never above the tolerance.";
        case "Tolerance":                 return "With the tolerance set as score points: teams are only rebalanced if their average score per player differs by more than this. With the default weights, a gap of 2.5 means the stronger team wins about 60% of matches.";
        case "TargetGap":                 return "With the tolerance set as score points: when rebalancing, keep going until the gap is at or below this. With the default weights, 1.25 means about 55/45.";
        case "MinPlayersForBalance":      return "Balancing runs only with at least this many human players (bots and spectators not counted).";
        case "MinPlayersToShowRatings":   return "Below this many players, chat announcements show only the gap, not team averages.";
        case "bBalanceOnMatchStart":      return "Run a full balance pass before the match starts (nobody has spawned yet, so switches are instant): when the teams show (TeamDisplaySeconds), else 2 seconds before the start, and again for each player who arrives while the teams show. Then mixing (bMixTeams). Once the match has started, the teams are checked again only if someone arrived, left or switched since (or no pass ran: UTComp's warmup), so the teams players saw before the match are the teams that play.";
        case "bMidMatchBalance":          return "During the match, rebalance when the skill gap is over the tolerance (new players, and anyone when it escalates). Off (default): during the match, teams are only changed when their sizes are 2 or more players apart (e.g. 5 v 3), and then the move that leaves the smallest gap is picked, and (bJoinSwaps) when a player who joins pushes the gap over the tolerance, and (bLeaveRebalance) when the gap is over it a while after a player leaves. Balancing before the match is the same either way. Players' !balance then says it is off; an admin's always runs a check.";
        case "bJoinSwaps":                return "During the match, when a player who joined (within JoinGraceSeconds) pushes the gap over the tolerance, swap them with the one player on the other team that leaves the smallest gap, usually a weaker one. That player switches as SWAP timing says, never while carrying the flag, and at most MaxMovesPerPlayer times a map. Works with mid-match balancing off too; nobody else is moved, unless the gap is over the escalation gap (EscalationFactor): then, once per player who joined, the check may move or swap anyone. With team totals (bUnevenTotals) a joiner tips the gap whichever team they join, so moving only the joiner could not fix it. Default on.";
        case "bLeaveRebalance":           return "During the match, a while after a player leaves or goes to spectate (LeaveWaitSeconds), check the teams: if the gap is over the tolerance, move or swap whoever leaves the smallest gap (players not moved yet first). One switch per player who left, each after the cooldown, until the gap is within the tolerance. They switch as MOVE and SWAP timing say, never while carrying the flag, at most MaxMovesPerPlayer times a map, and not near the end. Works with mid-match balancing off too. Chat says why: \"A player left. Sam will swap with Alex to boost Red.\" Default on.";
        case "LeaveWaitSeconds":          return "How long after a player leaves the teams are checked (bLeaveRebalance), counted from the last leave; also after an idle player is moved to spectators. Meanwhile the player may reconnect or someone may take the free place; a player who joins is then handled as a joiner (bJoinSwaps), and takes the place of one who left (one switch fewer). A kicked or banned player leaves at once, not when their connection closes. Default 30.";
        case "bRefuseUnfairSwitches":     return "During the match, a player who switches teams themselves stays on their team when the switch would make the teams unfair: team sizes 2 or more apart, or the gap over the tolerance and bigger than before. They stay alive, and only they are told why in chat. A switch that brings the team sizes closer always goes through, and so does one the balancer is waiting to make anyway. Not during UTComp's warmup, and not while balancing is off. Below MinPlayersForBalance only the sizes count. A player who leaves and joins again is a joiner (bJoinSwaps). Default on.";
        case "bNoMidMatchChanges":        return "Once the match has started, the balancer changes no teams at all: no balancing by skill, no checks after players join or leave, and no fix for teams 2 or more players apart (a 6 v 3 stays until players join), and own switches are not refused. Switches still waiting are cancelled. Balancing before the match, and during UTComp's warmup, works as usual. Players can still switch teams themselves, as the game allows. Players' !balance says so; an admin's still runs a check. Overrides bMidMatchBalance, bJoinSwaps, bLeaveRebalance and bRefuseUnfairSwitches. Default off.";
        case "IdleSeconds":               return "During the match, a player on a team who doesn't move, turn, fire or chat for this many seconds is moved to spectators; one who stays dead that long without respawning too. 15 seconds before, they are warned (only they see it), and any of those calls it off. Never while carrying the flag, and not before the match, in UTComp's warmup, while paused or in overtime. With the spectator slots full they are kicked (\"Kicked for idling.\"). Everyone is told why, and the leave check (bLeaveRebalance) follows LeaveWaitSeconds later, as after any leave. They come back with Esc and Join, as a joiner. Works with no team changes (bNoMidMatchChanges) and balancing voted off, not with balancing off or tournament mode. At least 30; 0 = off. Default 60.";
        case "bUnevenTotals":             return "When the teams have different sizes (5 v 4), compare team totals instead of averages: the extra player counts with their own rating plus ExtraPlayerPoints, so the bigger team needs the lower average and gets the weaker players. With even sizes the gap is the same either way. Chat then adds a line such as \"Red has +1 player, Blue's average boosted.\" In two servers' logs 2025-26, a team with one player more won 79% of the matches whose averages were within the tolerance. Default on; off = averages, as before 1.2.0.";
        case "ExtraPlayerPoints":         return "With team totals (bUnevenTotals) and sizes one apart, the bigger team's total counts this many score points more per extra player: an extra player is worth more than their rating, since one more player can defend or attack. In the stats logs 2025-26 (all servers, 255 matches), the team with one player more won 65% when the totals alone were even (3 v 2: 70%, 4 v 3: 65%, 5 v 4: 59%); 13 points fit best on all servers, 19 on one server alone; the default 16 is between the two. Spread over the team size, it counts less with more players: at 4 v 3 it is 4.6 points of gap, at 5 v 4 3.6. In points at Mu weight 0.70 and Elo weight 0.077 (the defaults); with the tolerance set as a win chance, it is scaled to the weights in use. 0 = the extra player counts with their own rating only, as before 1.3.2. Default 16.";
        case "TeamDisplayPerPlayer":      return "How long the teams show before the match: 15 seconds plus this many per player (default 5: 8 players 55 seconds), more for players who arrive meanwhile, never more than TeamDisplaySeconds. While balancing is off: 10 seconds.";
        case "TeamDisplayJoinSeconds":    return "Each player who arrives while the teams show adds this many seconds, so they can see the teams and ask to switch. Never past TeamDisplaySeconds from when the teams first showed. 0 = none.";
        case "TeamDisplaySeconds":        return "Before each match, hold the countdown and show every player the teams, Red on the left and Blue on the right, then count down 3, 2, 1. This is the longest they show (default and most: 180); how long depends on the number of players (TeamDisplayPerPlayer) and arrivals (TeamDisplayJoinSeconds). Balancing and mixing happen when the teams show, so these are the teams that play; players who arrive meanwhile are balanced in at once. Players click Ready (left-click); when everyone has, the countdown starts early (after at least 3 seconds). Shown with at least Min human players, not with UTComp's warmup on. With balancing off it still shows, says \"Team Balancing is OFF.\", and nobody is moved or can ask to switch. Clients download a small package (TeamBalanceTeams_V3). 0 = off. Turning it on from 0 applies from the next map.";
        case "bSwitchRequests":           return "While the teams show before the match, a right-click (each player's AltFire key, shown on the display) asks to switch teams (again: cancel). Everyone who asked is switched if their switches together keep the teams even: sizes at most 1 apart and the gap within the target. Moves, swaps and 2-for-1 all work this way. Each player sees on the display whether a switch is possible for them, and the players of the other team who would make it work are told when someone asks. A right-click does nothing when no switch could go through, and a request that no longer can is cancelled. One switch per player per map; clicks count at most every 2 seconds.";
        case "MoveCooldown":              return "After the balancer moves or swaps a player, it waits this many seconds before it switches anyone else (team sizes 2 or more apart are fixed at once all the same). The checks after a player joins or leaves wait for it too: a leave check comes after LeaveWaitSeconds or this, whichever ends later. Default 15 (60 before 1.1.2: a server that saved 60 keeps it until changed here).";
        case "JoinGraceSeconds":          return "During a match, only players who joined within this many seconds can be moved. Everyone is movable at match start and during warmup.";
        case "MaxMovesPerPlayer":         return "A player is moved at most this many times during a match. Moves before the match starts don't count (players moved then are still picked last).";
        case "EndGuardSeconds":           return "No automatic moves in the last N seconds of a timed match (and none in overtime).";
        case "GoalGuardCaps":             return "No automatic moves when either team is within N captures of the goal score.";
        case "DeferredMoveTimeout":       return "Mid-match moves wait until the player dies. If it hasn't happened after this many seconds, the move is cancelled.";
        case "EscalationFactor":          return "When the team gap exceeds the tolerance (in points, as set or worked out from the win chance) times this, established players can be moved and even teams can be fixed by a swap. With mid-match balancing off: in the check after a leave, and once per player who joined in the check after a join. 0 turns escalation off.";
        case "DeferredSwapTimeout":       return "A queued swap that hasn't happened after this many seconds is cancelled (see SwapMode).";
        case "MoveMode":                  return "MOVE = one player changes team (e.g. fixing 4 v 2, or a late joiner). This sets when that happens. 0: at that player's next death (nobody is taken out). 1: at once; the player is taken out and respawned on the new team. Swaps are set separately (SWAP timing). Taken out = removed without being killed: no kill, suicide or score change is recorded. Flag carriers are never taken out; their move waits until they no longer carry the flag.";
        case "SwapMode":                  return "SWAP = two players trade teams (even team sizes with a big gap, or at match start). This sets when that happens. 0: only when both are dead at the same moment (nobody is taken out, but it can take long and may time out). 1: when either player dies; the other is taken out at that moment. 2: at once; both are taken out. Single moves are set separately (MOVE timing). Taken out = removed without being killed and respawned on the new team: no kill, suicide or score change is recorded. Flag carriers are never taken out.";
        case "bNotifyMoved":              return "Send a private message to a player who is moved or about to be.";
        case "bTopMessages":              return "Show the balancing notices on screen: at the top with the CTF notices, or at the bottom (NoticePlace), with the logo before each line. Clients download small packages for this (TeamBalanceMsg_V3; the team display's TeamBalanceTeams_V3 places them). Applies from the next map. Details always go to chat as well.";
        case "NoticePlace":               return "Where the balancing notices show: at the top, in the stack of the game's own notices (the flag messages), or at the bottom, in a place of their own (BottomNoticeY) and a size smaller, so players don't take them for the game's events. The logo comes before each line either way. Chat only: none on screen, the chat lines alone (which every notice has anyway). Each player can pick their own in the team display settings (!teams menu); this is for everyone who hasn't. Needs the team display (TeamDisplaySeconds above 0): without it, and for a moment after a player joins, they show at the top (none with chat only). Default: at the bottom.";
        case "BottomNoticeY":             return "How far down the bottom notices start, in percent of the screen height from the top. A second notice at the same time goes under the first. Default 70: below the middle, clear of the game's own lines lower down (83%) and the weapon bar. Each player can pick 70, 75 or 80 in the team display settings (!teams menu); this is for everyone who hasn't. While the team window shows, the notices go just below it.";
        case "BottomNoticeFontSize":      return "Size of the bottom notices everyone sees (default 21 pt, a size smaller than at the top). Sizes as for the top notices.";
        case "BottomYouNoticeFontSize":   return "Size of the bottom notices for the player being moved (default 24 pt).";
        case "ChatSeconds":               return "How many seconds the mutator's chat lines (!help, !rank, !teams, details of each notice) stay on screen. Player chat stays 6 seconds; without this setting (0) the game shows these lines for only 3. Uses the same small client package as the top notices. Changes apply to the next line; turning it on from 0 when the top notices are off too needs a new map.";
        case "ChatPrefix":                return "Put in front of every chat line from the mutator, e.g. [TB] or [TeamBalance]. Empty = no prefix. The server log always uses [TeamBalance].";
        case "bAllowVoteOff":             return "Players can type !voteoff to vote balancing off for the rest of the map, and !voteon to take their vote back. Balancing is off while more than VoteOffPercent of the players on EACH team have voted off, so one team alone can't keep a stacked side. Votes end with the map; an admin's !balance on clears them. Needs bChatCommands (admins can always vote).";
        case "VoteOffPercent":            return "Share of each team that must vote off, in percent: more than this many. 50 = more than half (2 of 3, 3 of 4, 3 of 5).";
        case "NoticeFontSize":            return "Size of the top-of-screen notices everyone sees. Sizes are for screens 1600 pixels wide or more; one step smaller on narrower screens. Players' own HUD message size setting still applies on top.";
        case "YouNoticeFontSize":         return "Size of the top-of-screen notices for the player being moved.";
        case "NoticeSeconds":             return "How many seconds the notices everyone sees stay up, at the top or the bottom (they fade out over that time).";
        case "YouWaitSeconds":            return "Only for the player waiting to be switched: their \"You switch to Red at your next death\" or \"You will swap to Blue with X\" notice stays fully visible on screen, and its chat line in the chat area, until the switch happens or is cancelled, and then disappears at once. At most this many seconds (the move or swap times out after DeferredMoveTimeout / DeferredSwapTimeout anyway). The chat area holds only a few lines, so kill messages can still push the chat line out. 0 = these notices stay as long as the others.";
        case "YouNoticeSeconds":          return "How many seconds the notices for the player being moved stay up. Repeats to that player (e.g. swap reminders) come at most this often.";
        case "MsgQueued":                 return "Shown to everyone when a player is queued to switch at their next death. %player% = the player, %team% = the new team. Empty = default text. Used for the chat line and the log too.";
        case "MsgMoved":                  return "Shown to everyone when a player has been moved. %player%, %team% = the new team.";
        case "MsgStays":                  return "Shown to everyone when a queued switch is cancelled (the reason goes to chat). %player%, %team% = the team they stay on.";
        case "MsgSwapQueued":             return "Shown to everyone when two players are queued to swap. %player%, %player2%.";
        case "MsgSwapped":                return "Shown to everyone when two players have swapped. %player%, %player2%.";
        case "MsgBalanced":               return "Shown to everyone when several players were moved at once (details in chat).";
        case "MsgEven":                   return "Shown at match start when the teams need no change (the gap is within the tolerance).";
        case "MsgOn":                     return "Shown when balancing is switched on, and at each match start.";
        case "MsgOff":                    return "Shown when balancing is switched off, and at each match start while off (the reason goes to chat).";
        case "MsgYouQueued":              return "Shown only to the player queued to switch. %team% = the new team.";
        case "MsgNewPlayer":              return "Shown to everyone when a player who joined during the match (within JoinGraceSeconds) is moved. %player%, %team% = the new team.";
        case "MsgYouNewPlayer":           return "Shown only to a player who joined during the match (within JoinGraceSeconds) when they are moved or swapped, and again when they first spawn. %team% = the new team.";
        case "MsgYouSwapNew":             return "Shown only to a player swapped with a player who joined during the match, and again when they first spawn. %team% = the new team, %player2% = the new player.";
        case "MsgYouMoved":               return "Shown only to the player moved, and again when they first spawn. %team% = the new team.";
        case "MsgYouStay":                return "Shown only to the player whose switch was cancelled. %team% = the team they stay on.";
        case "MsgYouSwap":                return "Shown only to a player queued to swap, again each respawn while waiting. %team% = the new team, %player2% = the other player.";
        case "bCenterMessages":           return "Only used when \"Notices on screen\" (bTopMessages) is off: show balancing messages as center-screen text. Notices at the bottom or chat only (NoticePlace) don't turn it on. Turn both off to use the chat feed only.";
        case "bChatCommands":             return "Let players type !balance (check now), !teams (team sizes and gap), !rank (their own rating, shown only to them), !voteoff / !voteon (see bAllowVoteOff) and !help (the command list). Admins can use these and the admin commands (!rankall, !balance on/off/status) either way.";
        case "ChatCommandCooldown":       return "Seconds between uses of !balance by players (server-wide), counted from the last check that ran (not from answers such as balancing is off). !help shows the value. 0 = no cooldown. Admins, !teams and !rank have none.";
        case "bAnnounce":                 return "Show balancing news to everyone (on screen and in chat): queued and completed moves, cancellations, ON/OFF. When off, only the players being moved are told.";
        case "bRankAllForEveryone":       return "Let every player type !rankall: everyone on a team, best rating first, shown only to the player who asked (default on). Off: admins only. With bChatCommands off, only admins either way. Below MinPlayersToShowRatings players, non-admins see the team sizes instead of the averages on the last line.";
        case "bShowRankOnJoin":           return "When a player joins (and at each map start, since players reconnect then), tell them privately in chat what !rank shows: their rating, or that they are on the default rating because they are not rated yet, and their place. Works even with bChatCommands off.";
        case "bMixTeams":                 return "The game puts returning players back on their old team at each map change, so the same teams can play map after map. With this on, the pass before the match starts (when the teams show, else 2 seconds before the start; nobody has spawned, so switches are instant) swaps players until at most half of last map's teammates are together again. Only swaps that keep the gap within Target gap (one swap, or two at once when no single one will do). While the teams would still be exactly last map's, swaps within the tolerance count too, the ones closest to the best gap (SpreadMargin), so the same teams don't play twice in a row. Teammates of the maps before count too (HistoryMaps), so teams don't flip back. Needs \"Before the match: balance the teams\" (bBalanceOnMatchStart) and HistoryMaps above 0.";
        case "HistoryMaps":               return "How many maps the balancer remembers who was switched and each player's team (TeamBalanceHistory.ini in the System folder, kept across maps and restarts). Spreading moves counts switches on this map and the N maps before it; mixing teams looks at the teams of the last N maps, the last one counting most. 0 = remember nothing.";
        case "HistoryIdleMinutes":        return "Forget all switches and teams after this many minutes without a match being played, so players start fresh when they come back (usually the next day). 0 = never forget (only HistoryMaps applies).";
        case "SpreadMargin":              return "Spreading moves over players: among moves or swaps that leave a gap within this much of the best one, the one whose players were switched least on this map and the last HistoryMaps maps is chosen. 0 = always the best gap (players switched lately only decide ties). In score points at Mu weight 0.70 and Elo weight 0.21 (the defaults before 1.3.0), where 1 point of gap is about 2.5% of win chance; with the tolerance set as a win chance, it is scaled to the weights in use like the tolerance (1.0 = about 0.5 points at the defaults).";
        case "bLogSpectatorJoins":        return "A spectator who joins a team gets no team line in the stats log from the game, so the stats bot counts them on Red whatever team they play on (wrong wins and losses). With this on, the mutator writes the team and name lines a normal join gets.";
        case "bLogSightings":             return "Record each GUID's names and raw IP addresses in TeamBalanceSightings.ini (this server only, never trimmed; on by default).";
        case "DefaultUnknownRating":      return "Mu for players missing from the ratings file, and for those in it at the stats bot's starting values (Mu 25, no Elo: not rated yet). Default 15: in the stats logs since 2025, new players played far below Mu 25 (best fit about 10; 15 leaves room for experienced newcomers).";
        case "DefaultUnknownElo":         return "Elo for the same players. Default 0, where the stats bot starts everyone.";
        case "TeamDisplayPeekSeconds":    return "During the match, !teams (or a key bound to TeamsDisplay) shows the teams for this many seconds, then they close by themselves (default 12; 3 to 60). The same again closes them sooner. Pinned (!teams pin), they stay up while the player is dead; after the match, until the next map.";
        case "MultiKillsFrom":            return "On the team display, the multi-kills after the names (DK MUL MEG ULT MON LUD HOL) from this one up. Double Kill shows them all; Multi Kill (default) leaves out double kills, which nearly everyone gets; Holy Shit only shows only 8 or more quick kills; None shows no multi-kills. Sprees, First Blood, Head Hunter and the Hat Trick always show.";
        case "bDisplayRatings":           return "On the team display (before the match, when a player brings it up during the match with !teams, and at the end of the match), each player's rating (the number !rank shows) at the end of their row, on rows shaded in turn. Off (default): only the team averages in the column headers, shown from MinPlayersToShowRatings players as in the chat team line. !rankall shows the scores on request either way (see bRankAllForEveryone).";
        case "bCountryFlags":             return "On the team display (before, during and after the match), a small country flag before each name, from the player's IP address; players with no known country, and bots, get a UT2004 logo. The address is looked up on this server in TeamBalanceGeo.ini (System folder; UpdateGeoTable.ps1 on the bot PC uploads it every month) and never sent anywhere. Without that file there are no flags. IP geolocation by DB-IP (db-ip.com, CC BY 4.0). Flags from Flagpedia.net (public domain).";
        case "LiveRatingsURL":            return "Address of the CTF ratings file on a web server, e.g. http://example.com/some-secret-folder/ratings.ini (uploaded there by the stats bot or GetPlayerRankings.ps1). It is downloaded at each map start; if the download fails or the file looks incomplete, the ratings already loaded are kept. Plain http only - UT2004 cannot do https. Empty = off: ratings come only from the ratings files, read at server start. A change applies from the next map.";
        case "LiveRatingsURL_BR":         return "Address of the Bombing Run ratings file on a web server, downloaded at each Bombing Run map start (used once 20 of its players have more than a few games; until then the CTF ratings). Empty = the CTF address with _BR before .ini (.../ratings.ini -> .../ratings_BR.ini). A change applies from the next map.";
        case "LiveRatingsURL_TAM":        return "Address of the Team Arena Master ratings file on a web server, downloaded at each TAM map start (used once 20 of its players have more than a few games; until then the CTF ratings). Empty = the CTF address with _TAM before .ini (.../ratings.ini -> .../ratings_TAM.ini). A change applies from the next map.";
        case "bNameProtection":           return "A player who uses a registered player's name with a CD key that isn't theirs is renamed Player and a number at once, and told why, each time they take such a name. Names count as the same when their letters and digits match (case and accents aside). The names and their CD keys come from the stats bot: TeamBalanceNames.ini, downloaded with the live ratings (see Live names URL), or the server's own file. Names the file reserves (listed for no CD key) are kept from everyone. Off = names are left alone.";
        case "LiveNamesURL":              return "Address of the names file for name protection. Empty = TeamBalanceNames.ini in the live ratings URL's folder. Downloaded at each map start; if the download fails or looks incomplete, the names already loaded are kept. Plain http only. A change applies from the next map.";
    }
    return Super.GetDescriptionText(PropName);
}

defaultproperties
{
    FriendlyName="Team Balance (Rating) v1.3.2"   // keep the version in step with const Version
    RatingsClass=Class'TeamBalance.TeamBalanceRatings'
    Description="Balances CTF teams using OpenSkill/Elo ratings from the community stats bot. Server-side only."
    GroupName="TeamBalance"

    bEnabled=True
    MuWeight=0.70
    EloWeight=0.077
    ChatCommandCooldown=60
    bBalanceOnMatchStart=True
    MinPlayersForBalance=3
    DefaultUnknownRating=15.0
    DefaultUnknownElo=0.0
    ToleranceMode=0
    ToleranceWinChance=60.0
    TargetWinChance=55.0
    Tolerance=2.5
    TargetGap=1.25
    MoveCooldown=15
    bTournamentMode=False
    bAutoTournamentOnPassword=True
    bChatCommands=True
    bAnnounce=True
    bLogSightings=True
    bShowRankOnJoin=True
    bRankAllForEveryone=True
    MinPlayersToShowRatings=6
    JoinGraceSeconds=90
    MaxMovesPerPlayer=1
    EndGuardSeconds=180
    GoalGuardCaps=1
    DeferredMoveTimeout=60
    bNotifyMoved=True
    bCenterMessages=False
    bTopMessages=True
    EscalationFactor=1.5
    DeferredSwapTimeout=90
    SwapMode=1
    MoveMode=0
    LiveRatingsURL=""
    LiveRatingsURL_BR=""
    LiveRatingsURL_TAM=""
    bNameProtection=True
    LiveNamesURL=""
    NoticePlace=1
    BottomNoticeY=70
    BottomNoticeFontSize=-1
    BottomYouNoticeFontSize=0
    NoticeFontSize=0
    YouNoticeFontSize=1
    NoticeSeconds=6
    YouNoticeSeconds=6
    YouWaitSeconds=60
    ChatSeconds=12
    ChatPrefix="[TB]"
    bAllowVoteOff=True
    VoteOffPercent=50
    bMixTeams=True
    HistoryMaps=3
    HistoryIdleMinutes=60
    SpreadMargin=1.0
    bLogSpectatorJoins=True
    bMidMatchBalance=False
    bJoinSwaps=True
    bLeaveRebalance=True
    LeaveWaitSeconds=30
    bRefuseUnfairSwitches=True
    bNoMidMatchChanges=False
    IdleSeconds=60
    bUnevenTotals=True
    ExtraPlayerPoints=16.0
    TeamDisplaySeconds=180
    TeamDisplayPerPlayer=5
    TeamDisplayJoinSeconds=10
    bSwitchRequests=True
    bCountryFlags=True
    bDisplayRatings=False
    MultiKillsFrom=3
    TeamDisplayPeekSeconds=12
    MsgQueued="%player% switches to %team% at next death"
    MsgMoved="%player% moved to %team%"
    MsgStays="%player% stays on %team%"
    MsgSwapQueued="%player% and %player2% will swap teams"
    MsgSwapped="%player% and %player2% swapped teams"
    MsgBalanced="Teams balanced"
    MsgEven="Teams are within tolerance"
    MsgOn="Team balancing ON"
    MsgOff="Team balancing OFF"
    MsgYouQueued="You switch to %team% at your next death"
    MsgYouMoved="You are now on %team%"
    MsgYouStay="Switch cancelled - you stay on %team%"
    MsgYouSwap="You will swap to %team% with %player2%"
    MsgNewPlayer="New player %player% put on %team%"
    MsgYouNewPlayer="You were put on %team% to balance the teams"
    MsgYouSwapNew="You are now on %team% - swapped with new player %player2%"
}
