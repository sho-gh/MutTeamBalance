# Settings for GetPlayerRankings.ps1 (and its Servers list for
# UpdateGeoTable.ps1).
# Copy this file to GetPlayerRankings.config.psd1 (same folder) and fill in
# the real values. GetPlayerRankings.config.psd1 is ignored by git: never
# commit the real FTP logins.
@{
    # FlawsFightNight bot data
    StatsFolder  = "C:\FFN\Databases\UT2004PlayerProfiles"
    ProfilesPath = "C:\FFN\Databases\MemberProfiles\*.json"

    # Where the generated ratings file and the upload log are written
    OutputFile   = "C:\FFN\Ranking\TeamBalanceRatings.ini"
    LogFile      = "C:\FFN\Ranking\UploadHistory.log"

    # Game servers. Each gets the ratings file. Name: short, letters/digits/-/_
    # only (used as a folder name). FtpServer: full path to
    # TeamBalanceRatings.ini in the server's System folder.
    # FtpUseSsl = $true: encrypted FTP (explicit FTPS), only if the host supports it.
    Servers = @(
        @{ Name = "SRV1"; FtpServer = "ftp://srv1.example.com:21/System/TeamBalanceRatings.ini"
           FtpUsername = "your-ftp-user"; FtpPassword = "your-ftp-password"; FtpUseSsl = $false }
        @{ Name = "SRV2"; FtpServer = "ftp://srv2.example.com:21/System/TeamBalanceRatings.ini"
           FtpUsername = "your-ftp-user"; FtpPassword = "your-ftp-password"; FtpUseSsl = $false }
    )

    # Optional: a second copy on a web server, for live ratings (the mutator's
    # LiveRatingsURL downloads it at each map start; every server can use the
    # same address). Leave WebFtpServer empty to skip it. Use a hard-to-guess
    # folder and file name: the file is readable by anyone who knows its web
    # address.
    WebFtpServer   = ""    # e.g. "ftp://web.example.com:21/htdocs/x7k2q9/r-4f8a1c.ini"
    WebFtpUsername = ""
    WebFtpPassword = ""
    WebFtpUseSsl   = $false

    # A working folder: SharedGuids.txt (below) and UpdateGeoTable.ps1's
    # download
    ReportFolder   = "C:\FFN\Reports"

    # Shared GUIDs: one CD key used on several PCs (for example the default key
    # in GOG's installer), so one GUID stands for many players.
    # GetPlayerRankings.ps1 leaves shared GUIDs out of the ratings file, so the
    # mutator treats those players as unknown instead of giving them a rating
    # mixed from many players. They come from SharedGuids.txt in ReportFolder
    # (one GUID per line, # starts a comment), if there is one, and from
    # SharedGuids here.
    SharedGuids    = @()   # always shared, e.g. @("0123456789abcdef0123456789abcdef")
    NotSharedGuids = @()   # never shared (overrides SharedGuids.txt)
}
