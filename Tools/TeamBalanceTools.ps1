# ==========================================
# TeamBalanceTools.ps1
# Shared helpers for the MutTeamBalance tools: reading the config (with the
# list of game servers), FTP, FFN member profiles and log lines. Not run on
# its own: the other scripts load it with
#   . (Join-Path $PSScriptRoot "TeamBalanceTools.ps1")
# Keep it in the same folder as GetPlayerRankings.ps1 and UpdateGeoTable.ps1.
#
# Depends on:
#   Same folder:  nothing. Get-ToolsConfig reads whichever config file the
#                 calling script passes in (GetPlayerRankings.config.psd1).
#   Run first:    nothing. Needs Windows PowerShell 5.1 or PowerShell 7.
#   Used by:      GetPlayerRankings.ps1, UpdateGeoTable.ps1
# ==========================================

$GuidRegex = "^[0-9a-f]{32}$"

# ==========================================
# CONFIG
# ==========================================
# Reads GetPlayerRankings.config.psd1 and fills in the defaults. Servers come
# from the Servers list; a config without one (older setup) gives a single
# server called "Server1" from FtpServer/FtpUsername/FtpPassword/FtpUseSsl.
function Get-ToolsConfig {
    param ([string]$ConfigFile)

    $c = Import-PowerShellDataFile -Path $ConfigFile

    $servers = @()
    if ($c.Servers) {
        foreach ($s in $c.Servers) {
            $servers += New-ServerTarget -Name $s.Name -RatingsUrl $s.FtpServer -User $s.FtpUsername `
                -Pass $s.FtpPassword -Ssl $s.FtpUseSsl -UserLogsUrl $s.UserLogsUrl
        }
    }
    elseif ($c.FtpServer) {
        $servers += New-ServerTarget -Name "Server1" -RatingsUrl $c.FtpServer -User $c.FtpUsername `
            -Pass $c.FtpPassword -Ssl $c.FtpUseSsl -UserLogsUrl $c.UserLogsUrl
    }

    $seen = @{}
    foreach ($s in $servers) {
        if ($s.Name -notmatch '^[A-Za-z0-9_-]+$') {
            throw "Server name '$($s.Name)' in $ConfigFile may only use letters, digits, - and _ (it is used as a folder name)"
        }
        if ($s.Name -eq "web") { throw "Server name 'web' is reserved for the web server copy - pick another name" }
        if ($seen.ContainsKey($s.Name)) { throw "Server name '$($s.Name)' is used twice in $ConfigFile" }
        $seen[$s.Name] = $true
    }

    $web = $null
    if ($c.WebFtpServer) {
        $web = @{ Name = "web"; Label = "web server"; Server = $c.WebFtpServer; User = $c.WebFtpUsername
                  Pass = $c.WebFtpPassword; Ssl = [bool]$c.WebFtpUseSsl }
    }

    return @{
        StatsFolder         = $c.StatsFolder
        ProfilesPath        = $c.ProfilesPath
        OutputFile          = $c.OutputFile
        LogFile             = $c.LogFile
        Servers             = $servers
        Web                 = $web
        ReportFolder        = (Get-Setting $c.ReportFolder "C:\FFN\Reports")
        SharedGuids         = @(Get-GuidList $c.SharedGuids "SharedGuids" $ConfigFile)
        NotSharedGuids      = @(Get-GuidList $c.NotSharedGuids "NotSharedGuids" $ConfigFile)
    }
}

function Get-Setting {
    param ($Value, $Default)
    if ($null -eq $Value -or "$Value" -eq "") { return $Default }
    return $Value
}

# A list of GUIDs from the config, lower-case; a malformed one stops the script
function Get-GuidList {
    param ($Value, [string]$Key, [string]$ConfigFile)
    foreach ($Item in @($Value)) {
        $Text = "$Item".Trim().ToLower()
        if (-not $Text) { continue }
        if ($Text -notmatch $GuidRegex) { throw "$Key in $ConfigFile has '$Item', which is not a 32-character GUID" }
        $Text
    }
}

# ==========================================
# SHARED GUIDS
# ==========================================
# GUIDs that several players use (one CD key on several PCs, such as the
# default key in GOG's installer): GUID -> reason. From SharedGuids.txt in
# ReportFolder (one GUID per line, # starts a comment), if there is one, plus
# the config's SharedGuids, minus NotSharedGuids.
function Get-SharedGuids {
    param ([hashtable]$Config)
    $Result = @{}
    if ($Config.ReportFolder) {
        $File = Join-Path $Config.ReportFolder "SharedGuids.txt"
        if (Test-Path $File) {
            foreach ($Line in (Get-Content -Path $File)) {
                $Text = ($Line -split '#', 2)[0].Trim().ToLower()
                if ($Text -match $GuidRegex) { $Result[$Text] = "listed in SharedGuids.txt" }
            }
        }
    }
    foreach ($Guid in $Config.SharedGuids) { $Result[$Guid] = "listed in the config (SharedGuids)" }
    foreach ($Guid in $Config.NotSharedGuids) { $Result.Remove($Guid) }
    return $Result
}

# One game server. UserLogsUrl defaults to the UserLogs folder next to the
# ratings file's System folder (".../System/x.ini" -> ".../UserLogs/").
function New-ServerTarget {
    param ([string]$Name, [string]$RatingsUrl, [string]$User, [string]$Pass, $Ssl, [string]$UserLogsUrl)

    if (-not $UserLogsUrl -and $RatingsUrl -match '^(.*)/System/[^/]+$') {
        $UserLogsUrl = $matches[1] + "/UserLogs/"
    }
    if ($UserLogsUrl -and -not $UserLogsUrl.EndsWith("/")) { $UserLogsUrl += "/" }

    return @{ Name = $Name; Label = "game server $Name"; Server = $RatingsUrl; User = $User
              Pass = $Pass; Ssl = [bool]$Ssl; UserLogsUrl = $UserLogsUrl }
}

# ==========================================
# FTP
# ==========================================
# Target: a hashtable with User, Pass and Ssl (a server from Get-ToolsConfig).
# Optional KeepAlive + Group: requests in the same group reuse
# the logged-in connection instead of logging in again for every file.
function New-FtpRequest {
    param ([string]$Uri, [string]$Method, [hashtable]$Target)
    $Request = [System.Net.FtpWebRequest]::Create($Uri)
    $Request.Method           = $Method
    $Request.Credentials      = New-Object System.Net.NetworkCredential($Target.User, $Target.Pass)
    $Request.EnableSsl        = $Target.Ssl
    $Request.UseBinary        = $true
    $Request.KeepAlive        = [bool]$Target.KeepAlive
    if ($Target.KeepAlive -and $Target.Group) { $Request.ConnectionGroupName = $Target.Group }
    $Request.Timeout          = 30000
    $Request.ReadWriteTimeout = 60000
    return $Request
}

function Invoke-FtpRequest {
    param ([System.Net.FtpWebRequest]$Request)
    $Response = $Request.GetResponse()
    $Response.Close()
}

# Upload under <name>.tmp, then rename over the live file, so nobody reads a
# half-written file. Some FTP servers refuse to rename onto an existing file:
# then delete the old one first.
function Send-FtpFile {
    param ([byte[]]$Bytes, [string]$Uri, [hashtable]$Target)
    $TempUri  = "$Uri.tmp"
    $LiveName = [System.IO.Path]::GetFileName(([Uri]$Uri).AbsolutePath)
    $Request = New-FtpRequest -Uri $TempUri -Method ([System.Net.WebRequestMethods+Ftp]::UploadFile) -Target $Target
    $Request.ContentLength = $Bytes.Length
    $Stream = $Request.GetRequestStream()
    try { $Stream.Write($Bytes, 0, $Bytes.Length) } finally { $Stream.Close() }
    Invoke-FtpRequest $Request
    try {
        $Request = New-FtpRequest -Uri $TempUri -Method ([System.Net.WebRequestMethods+Ftp]::Rename) -Target $Target
        $Request.RenameTo = $LiveName
        Invoke-FtpRequest $Request
    }
    catch {
        try { Invoke-FtpRequest (New-FtpRequest -Uri $Uri -Method ([System.Net.WebRequestMethods+Ftp]::DeleteFile) -Target $Target) } catch { }
        $Request = New-FtpRequest -Uri $TempUri -Method ([System.Net.WebRequestMethods+Ftp]::Rename) -Target $Target
        $Request.RenameTo = $LiveName
        Invoke-FtpRequest $Request
    }
}

# Name -> size for the files in an FTP folder, from one detailed listing.
# Understands Unix ("-rw-r--r-- 1 u g 1234 Oct 29 23:45 name") and Windows
# ("10-29-26  11:45PM  1234 name") listings; a line it can't read is left out.
function Get-FtpFileSizes {
    param ([string]$Uri, [hashtable]$Target)
    $Response = (New-FtpRequest -Uri $Uri -Method ([System.Net.WebRequestMethods+Ftp]::ListDirectoryDetails) -Target $Target).GetResponse()
    $Reader = New-Object System.IO.StreamReader($Response.GetResponseStream())
    $Sizes = @{}
    try {
        while ($null -ne ($Line = $Reader.ReadLine())) {
            if ($Line -match '^-\S+\s+\d+\s+\S+\s+\S+\s+(\d+)\s+\w{3}\s+\d+\s+[\d:]+\s+(.+)$') {
                $Sizes[$matches[2]] = [long]$matches[1]
            }
            elseif ($Line -match '^\d{2}-\d{2}-\d{2,4}\s+\d{1,2}:\d{2}[AP]M\s+(\d+)\s+(.+)$') {
                $Sizes[$matches[2]] = [long]$matches[1]
            }
        }
    }
    finally { $Reader.Close(); $Response.Close() }
    return $Sizes
}

function Get-FtpFileSize {
    param ([string]$Uri, [hashtable]$Target)
    $Response = (New-FtpRequest -Uri $Uri -Method ([System.Net.WebRequestMethods+Ftp]::GetFileSize) -Target $Target).GetResponse()
    try { return [long]$Response.ContentLength } finally { $Response.Close() }
}

# Downloads to <LocalPath>.part, then renames, so a broken download never
# looks like a complete file.
function Save-FtpFile {
    param ([string]$Uri, [hashtable]$Target, [string]$LocalPath)
    $Part = "$LocalPath.part"
    $Response = (New-FtpRequest -Uri $Uri -Method ([System.Net.WebRequestMethods+Ftp]::DownloadFile) -Target $Target).GetResponse()
    try {
        $In  = $Response.GetResponseStream()
        $Out = [System.IO.File]::Create($Part)
        try { $In.CopyTo($Out) } finally { $Out.Close(); $In.Close() }
    }
    finally { $Response.Close() }
    Move-Item -LiteralPath $Part -Destination $LocalPath -Force   # names can hold [ ] (map names)
}

# ==========================================
# FFN MEMBER PROFILES
# ==========================================
# Reads FFN's member profiles (Databases\MemberProfiles\*.json):
#   MemberOf   GUID -> member display name (the Discord name)
#   PrimaryOf  GUID -> the member's first registered GUID, for members with two
#              or more GUIDs - the same rule as FFN's SeamlessRatingsMapper
#   GuidsOf    member display name -> registered GUIDs, in order
#   AsStored   GUID -> the GUID exactly as registered (FFN's remove_guid needs
#              the same upper/lower case; the admin register_guid keeps it)
#   Warnings   problems to log (unreadable file, GUID registered twice)
function Read-MemberProfiles {
    param ([string]$ProfilesPath)

    $Result = @{ MemberOf = @{}; PrimaryOf = @{}; GuidsOf = @{}; AsStored = @{}; Warnings = [System.Collections.Generic.List[string]]::new(); Found = 0 }
    if (-not $ProfilesPath) { return $Result }

    foreach ($File in (Get-ChildItem -Path $ProfilesPath -ErrorAction SilentlyContinue)) {
        try {
            $Member = (Get-Content -Raw -Path $File.FullName | ConvertFrom-Json).MemberProfile
            $Result.Found++
            $Registered = @($Member.RegisteredUT2004GUIDs | ForEach-Object { $_.ToString().Trim().ToLower() } |
                Where-Object { $_ -match $GuidRegex })
            if ($Registered.Count -eq 0) { continue }
            foreach ($Raw in $Member.RegisteredUT2004GUIDs) { $Result.AsStored[$Raw.ToString().Trim().ToLower()] = $Raw.ToString().Trim() }

            $Who = if ($Member.DisplayName) { "$($Member.DisplayName)" } else { $File.BaseName }
            if ($Result.GuidsOf.ContainsKey($Who)) { $Who = "$Who ($($File.BaseName))" }
            $Result.GuidsOf[$Who] = $Registered

            foreach ($g in $Registered) {
                if ($Result.MemberOf.ContainsKey($g) -and $Result.MemberOf[$g] -ne $Who) {
                    $Result.Warnings.Add("GUID $g is registered to two members ($($Result.MemberOf[$g]) and $Who) - remove it from one of them in FFN")
                }
                $Result.MemberOf[$g] = $Who
                if ($Registered.Count -ge 2) { $Result.PrimaryOf[$g] = $Registered[0] }
            }
        }
        catch {
            $Result.Warnings.Add("Failed to parse member profile JSON: $($File.Name)")
        }
    }
    return $Result
}

# ==========================================
# LOG LINES
# ==========================================
# Console line in the level's colour, and (if LogFile is set) the same line in
# the log file. Version empty: no [v...] tag (scripts without a version).
function Write-ToolLog {
    param ([string]$LogFile, [string]$Version, [string]$Message, [string]$Level = "INFO")

    $Tag = if ($Version) { " [v$Version]" } else { "" }
    $LogEntry = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] [$Level]$Tag $Message"
    # A line that ends exactly at the console window's edge is marked as
    # wrapped, and copying it from the window joins it to the next line. One
    # space more avoids that (console only).
    $Shown = $LogEntry
    try { $Width = $Host.UI.RawUI.BufferSize.Width } catch { $Width = 0 }
    if ($Width -gt 0 -and $LogEntry.Length % $Width -eq 0) { $Shown += " " }
    switch ($Level) {
        "INFO"     { Write-Host $Shown -ForegroundColor Cyan }
        "SUCCESS"  { Write-Host $Shown -ForegroundColor Green }
        "WARNING"  { Write-Host $Shown -ForegroundColor Yellow }
        "ERROR"    { Write-Host $Shown -ForegroundColor Red }
        "PROGRESS" { Write-Host $Shown -ForegroundColor Gray }
        default    { Write-Host $Shown }
    }
    if (-not $LogFile) { return }
    $LogDir = Split-Path $LogFile
    if ($LogDir -and -not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
    [System.IO.File]::AppendAllText($LogFile, "$LogEntry`r`n", [System.Text.Encoding]::ASCII)
}
