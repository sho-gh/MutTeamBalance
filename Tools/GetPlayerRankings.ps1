# ==========================================
# GetPlayerRankings.ps1
# Builds TeamBalanceRatings.ini for the MutTeamBalance mutator from the
# FlawsFightNight bot's UT2004 player profiles, checks it, and uploads it to
# every game server by FTP - and, if WebFtpServer is set, to a web server too,
# for the mutator's LiveRatingsURL. Runs in a loop every $IntervalSeconds.
#
# Alt GUIDs: matches FFN's SeamlessRatings. FFN credits every match played on
# any GUID of a member to the member's first registered GUID, so every GUID of
# that member gets the numbers from that first GUID's player profile.
#
# Depends on:
#   Same folder:  TeamBalanceTools.ps1, GetPlayerRankings.config.psd1
#   Reads:        the FFN bot's data (StatsFolder: UT2004 player profiles;
#                 ProfilesPath: member profiles with the registered GUIDs).
#                 The bot must have run, but no other script has to.
#                 Optional: SharedGuids.txt in ReportFolder (one GUID per line)
#                 and SharedGuids in the config - those GUIDs are left out.
#   Run first:    nothing. Runs on its own.
#   Output:       OutputFile (TeamBalanceRatings.ini), uploaded to the game
#                 servers and the web server, where the mutator reads it.
#                 No other script uses it.
#   Also:         runs UpdateGeoTable.ps1 (same folder) once a day: the
#                 country table for the team display's flags, uploaded to
#                 the game servers when DB-IP publishes a new month.
# ==========================================

# Shown on every log line. Raise it with every change to this script:
# 1.0.0 = the copy released with MutTeamBalance 1.1.1;
# 1.1.0 = SeamlessRatings; 1.2.0 = optional upload to a web server;
# 1.3.0 = several game servers (Servers list), TeamBalanceTools.ps1;
# 1.4.0 = runs UpdateGeoTable.ps1 once a day.
$ScriptVersion = "1.4.0"

# ==========================================
# CONFIGURATION
# ==========================================
# Paths and FTP logins live in GetPlayerRankings.config.psd1 next to this
# script. That file is NOT in git; copy GetPlayerRankings.config.example.psd1
# to it and fill in the real values. TeamBalanceTools.ps1 must be in the same
# folder.
. (Join-Path $PSScriptRoot "TeamBalanceTools.ps1")

$ConfigFile = Join-Path $PSScriptRoot "GetPlayerRankings.config.psd1"
if (-not (Test-Path $ConfigFile)) {
    Write-Host "Missing $ConfigFile - copy GetPlayerRankings.config.example.psd1 to it and fill it in." -ForegroundColor Red
    exit 1
}
$Config = Get-ToolsConfig -ConfigFile $ConfigFile

$StatsFolder  = $Config.StatsFolder
$ProfilesPath = $Config.ProfilesPath
$OutputFile   = $Config.OutputFile
$LogFile      = $Config.LogFile
$SectionName  = "TeamBalance.TeamBalanceRatings"
$PropertyName = "PlayerRatings"

# Where the file goes: every game server (read at server start) and,
# optionally, a web server (downloaded by the mutator at each map start,
# LiveRatingsURL). Each target remembers its own last upload.
$Targets = @($Config.Servers)
if ($Config.Web) { $Targets += $Config.Web }
if ($Targets.Count -eq 0) {
    Write-Host "No game server in $ConfigFile - fill in Servers (or FtpServer)." -ForegroundColor Red
    exit 1
}

# Validation & Execution Settings
$IntervalSeconds = 120  # 2 Minutes
$MinEntries      = 50   # Minimum entries required to proceed
$FormatVersion   = 1    # Mutator format version

# Regex for strict 32-character hex GUID check
$GuidRegex = "^[0-9a-f]{32}$"

# The game only reads '.' as the decimal point, whatever the PC's region settings
$Invariant = [System.Globalization.CultureInfo]::InvariantCulture

# Remembers what was last uploaded to each target (<OutputFile>.uploaded-<Name>),
# so an unchanged file is not sent again and a target that was down is retried
# on its own
function Get-UploadedHashFile {
    param ([hashtable]$Target)
    return "$OutputFile.uploaded-$($Target.Name)"
}

# ==========================================
# LOGGING FUNCTION
# ==========================================
function Write-UploadLog {
    param (
        [string]$Message,
        [string]$Level = "INFO"
    )
    Write-ToolLog -LogFile $LogFile -Version $ScriptVersion -Message $Message -Level $Level
}

# Helper to format numbers cleanly (up to 3 decimals, always '.' as the decimal point)
function Format-RatingNum {
    param ([double]$Val)
    return $Val.ToString("0.###", $Invariant)
}

# Hash of the ratings lines only (not GeneratedAt), to spot an unchanged file
function Get-ContentHash {
    param ([string[]]$Lines)
    $Bytes = [System.Text.Encoding]::ASCII.GetBytes(($Lines -join "`n"))
    $Sha = [System.Security.Cryptography.SHA256]::Create()
    try { return [System.BitConverter]::ToString($Sha.ComputeHash($Bytes)) }
    finally { $Sha.Dispose() }
}

# ==========================================
# FTP UPLOAD (New-FtpRequest / Invoke-FtpRequest: TeamBalanceTools.ps1)
# ==========================================
# Upload under a temporary name, then rename over the live file, so the game
# server (or the mutator's download) never reads a half-written file.
function Send-RatingsFile {
    param ([string]$LocalFile, [hashtable]$Target)

    $FtpServer = $Target.Server
    $TempUri   = "$FtpServer.tmp"
    $LiveName  = [System.IO.Path]::GetFileName(([Uri]$FtpServer).AbsolutePath)

    # 1. Upload to <name>.tmp
    $Bytes = [System.IO.File]::ReadAllBytes($LocalFile)
    $Request = New-FtpRequest -Uri $TempUri -Method ([System.Net.WebRequestMethods+Ftp]::UploadFile) -Target $Target
    $Request.ContentLength = $Bytes.Length
    $Stream = $Request.GetRequestStream()
    try { $Stream.Write($Bytes, 0, $Bytes.Length) } finally { $Stream.Close() }
    Invoke-FtpRequest $Request

    # 2. Rename over the live file. Some FTP servers refuse to rename onto an
    #    existing file; then delete the old one first (a moment without a file
    #    is still safer than a half-written one).
    try {
        $Request = New-FtpRequest -Uri $TempUri -Method ([System.Net.WebRequestMethods+Ftp]::Rename) -Target $Target
        $Request.RenameTo = $LiveName
        Invoke-FtpRequest $Request
    }
    catch {
        Write-UploadLog -Message "$($Target.Label): rename over the live file refused ($($_.Exception.Message)); deleting it first and retrying" -Level "WARNING"
        try {
            Invoke-FtpRequest (New-FtpRequest -Uri $FtpServer -Method ([System.Net.WebRequestMethods+Ftp]::DeleteFile) -Target $Target)
        }
        catch {
            # Nothing to delete is fine; the rename below reports any real problem
        }
        $Request = New-FtpRequest -Uri $TempUri -Method ([System.Net.WebRequestMethods+Ftp]::Rename) -Target $Target
        $Request.RenameTo = $LiveName
        Invoke-FtpRequest $Request
    }
}

# ==========================================
# CORE GENERATION, VALIDATION & UPLOAD
# ==========================================
function Update-RatingFiles {
    Write-UploadLog -Message "Processing player rating files..." -Level "INFO"

    # 1. Read Member Profiles to build the Alias Map (GUID -> primary GUID),
    #    the same way FFN's SeamlessRatingsMapper does: only members with two
    #    or more GUIDs are mapped, and the first registered GUID (the oldest)
    #    is the primary. FFN keeps the real ratings on the primary's profile;
    #    the other GUIDs' own profiles hold stats only, at default ratings.
    $Members = Read-MemberProfiles -ProfilesPath $ProfilesPath
    foreach ($w in $Members.Warnings) { Write-UploadLog -Message $w -Level "WARNING" }
    $PrimaryOf = $Members.PrimaryOf

    # 2. Read every player profile: one stats object per GUID that has played
    $OwnStats = @{}
    $StatFiles = Get-ChildItem -Path $StatsFolder -Filter "*.json"
    $Unreadable = [System.Collections.Generic.List[string]]::new()

    foreach ($file in $StatFiles) {
        try {
            $content = Get-Content -Path $file.FullName -Raw -ErrorAction Stop | ConvertFrom-Json
            $plaprofile = $content.PlayerProfile

            if ($plaprofile -and $plaprofile.Guid) {
                $RawGuid = $plaprofile.Guid.ToString().Trim().ToLower()

                # Check for bad GUID format
                if ($RawGuid -notmatch $GuidRegex) {
                    Write-UploadLog -Message "Skipping malformed GUID '$RawGuid' in $($file.Name)" -Level "WARNING"
                    continue
                }

                # Extract and validate metrics
                $EloVal    = $plaprofile.CaptureTheFlagElo.Rating
                $MuVal     = $plaprofile.CaptureTheFlagRating.Mu
                $SigmaVal  = $plaprofile.CaptureTheFlagRating.Sigma
                $RatingVal = $plaprofile.CaptureTheFlagRating.Rating

                # Numeric type sanity checks
                if ($null -eq $EloVal -or $null -eq $MuVal -or $null -eq $SigmaVal) {
                    Write-UploadLog -Message "Skipping $RawGuid - Missing non-numeric Elo/Mu/Sigma" -Level "WARNING"
                    continue
                }

                $Elo    = [double]$EloVal
                $Mu     = [double]$MuVal
                $Sigma  = [double]$SigmaVal
                $Rating = if ($null -ne $RatingVal) { [double]$RatingVal } else { $Mu - (3.0 * $Sigma) }

                # Range warnings
                if ($Sigma -le 0 -or $Mu -lt 0 -or $Mu -gt 60) {
                    Write-UploadLog -Message "WARNING: Odd numbers for $RawGuid (mu=$Mu, sigma=$Sigma)" -Level "WARNING"
                }

                $OwnStats[$RawGuid] = [PSCustomObject]@{
                    Elo    = $Elo
                    Mu     = $Mu
                    Sigma  = $Sigma
                    Rating = $Rating
                }
            }
        }
        catch {
            # Usually a file locked while the bot writes it; it is picked up next run
            $Unreadable.Add($file.Name)
        }
    }

    if ($Unreadable.Count -gt 0) {
        Write-UploadLog -Message "Could not read $($Unreadable.Count) player file(s), left out this run: $($Unreadable -join ', ')" -Level "WARNING"
    }

    # 3. Roll-ups: every GUID of a member gets the numbers from the primary
    #    GUID's profile, including alts that have never played.
    $RatingsDict = @{}

    foreach ($Guid in $OwnStats.Keys) {
        if (-not $PrimaryOf.ContainsKey($Guid)) {
            $RatingsDict[$Guid] = $OwnStats[$Guid]
        }
    }

    $MissingPrimary = @{}
    foreach ($Guid in $PrimaryOf.Keys) {
        $Primary = $PrimaryOf[$Guid]
        if ($OwnStats.ContainsKey($Primary)) {
            $RatingsDict[$Guid] = $OwnStats[$Primary]
        }
        elseif ($OwnStats.ContainsKey($Guid)) {
            # FFN makes the primary's profile as soon as any of the member's
            # GUIDs plays, so it should exist. The alts' own profiles carry only
            # default ratings, so the member is left out (unknown) rather than
            # given those.
            $MissingPrimary[$Primary] = $true
        }
        # A member none of whose GUIDs has played yet is left out (unknown to the mutator)
    }

    foreach ($Primary in $MissingPrimary.Keys) {
        Write-UploadLog -Message "No usable player profile for primary GUID '$Primary' although an alt of it has played; that member is left out this run" -Level "WARNING"
    }

    # 4. Shared GUIDs (one CD key on several PCs, such as GOG's default key):
    #    their FFN rating is a mix of many players, so they are left out and
    #    the mutator treats those players as unknown. The same for a member's
    #    alts whose primary GUID is shared, as they carry the primary's numbers.
    $Shared = Get-SharedGuids -Config $Config
    $LeftOut = @($RatingsDict.Keys | Where-Object { $Shared.ContainsKey($_) -or ($PrimaryOf.ContainsKey($_) -and $Shared.ContainsKey($PrimaryOf[$_])) })
    foreach ($Guid in $LeftOut) { $RatingsDict.Remove($Guid) }
    if ($LeftOut.Count -gt 0) {
        Write-UploadLog -Message "Left out $($LeftOut.Count) shared GUID(s), rated as unknown: $(($LeftOut | Sort-Object | ForEach-Object { $_.Substring(0, 8) }) -join ', ')" -Level "INFO"
    }

    $EntryCount = $RatingsDict.Count

    # ==========================================
    # SANITY CHECKS (Validation Net)
    # ==========================================
    # Check 1: Minimum entry threshold
    if ($EntryCount -lt $MinEntries) {
        Write-UploadLog -Message "SANITY CHECK FAILED: Generated $EntryCount entries, which is below the minimum required ($MinEntries). Aborting upload!" -Level "ERROR"
        return
    }

    # Check 2: Drop protection relative to previous generated file
    if (Test-Path $OutputFile) {
        try {
            $PrevLines = Get-Content -Path $OutputFile
            $PrevCount = ($PrevLines | Where-Object { $_ -match "^PlayerRatings=" }).Count
            if ($PrevCount -gt 0 -and $EntryCount -lt ($PrevCount * 0.8)) {
                Write-UploadLog -Message "SANITY CHECK FAILED: Entry count dropped significantly ($EntryCount entries vs $PrevCount in previous file). Aborting upload!" -Level "ERROR"
                return
            }
        }
        catch {
            Write-UploadLog -Message "Could not inspect previous output file for count comparison: $_" -Level "WARNING"
        }
    }

    # ==========================================
    # BUILD INI FILE WITH METADATA HEADERS
    # ==========================================
    $RatingLines = [System.Collections.Generic.List[string]]::new()
    foreach ($Key in ($RatingsDict.Keys | Sort-Object)) {
        $st = $RatingsDict[$Key]
        $RatingLines.Add("$PropertyName=(Guid=""$Key"",Elo=$(Format-RatingNum $st.Elo),Mu=$(Format-RatingNum $st.Mu),Sigma=$(Format-RatingNum $st.Sigma),Rating=$(Format-RatingNum $st.Rating))")
    }

    # Only the targets that don't have these ratings yet get the file
    $NewHash = Get-ContentHash $RatingLines
    $Pending = @($Targets | Where-Object {
        $HashFile = Get-UploadedHashFile $_
        -not ((Test-Path $HashFile) -and ((Get-Content -Raw $HashFile).Trim() -eq $NewHash))
    })
    if ($Pending.Count -eq 0) {
        Write-UploadLog -Message "No rating changes ($EntryCount entries) - nothing to upload." -Level "INFO"
        return
    }

    $UtcStamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd HH:mm 'UTC'", $Invariant)

    $iniLines = [System.Collections.Generic.List[string]]::new()
    $iniLines.Add("[$SectionName]")
    $iniLines.Add("FormatVersion=$FormatVersion")
    $iniLines.Add("GeneratedAt=$UtcStamp")
    $iniLines.Add("ExpectedCount=$EntryCount")
    $iniLines.AddRange($RatingLines)

    # Convert array to Windows CRLF line endings string
    $ContentString = ($iniLines -join "`r`n") + "`r`n"
    $AsciiBytes = [System.Text.Encoding]::ASCII.GetBytes($ContentString)

    # Atomic Save via temporary file (.tmp)
    $TempFile = "$OutputFile.tmp"
    [System.IO.File]::WriteAllBytes($TempFile, $AsciiBytes)

    # Verify written temp file integrity
    try {
        $ReadBackBytes = [System.IO.File]::ReadAllBytes($TempFile)
        $StartsWithBracket = ($ReadBackBytes.Length -gt 0 -and $ReadBackBytes[0] -eq 91) # ASCII '[' is 91
        $IsPureAscii = -not ($ReadBackBytes | Where-Object { $_ -gt 127 })

        if (-not ($StartsWithBracket -and $IsPureAscii)) {
            Remove-Item $TempFile -Force -ErrorAction SilentlyContinue
            Write-UploadLog -Message "SELF-CHECK FAILED: Temporary INI failed ASCII or header verification - nothing uploaded!" -Level "ERROR"
            return
        }

        # Replace live destination file with validated temp file
        Move-Item -Path $TempFile -Destination $OutputFile -Force
    }
    catch {
        Write-UploadLog -Message "Self-check execution error: $_" -Level "ERROR"
        return
    }

    # ==========================================
    # FTP UPLOAD
    # ==========================================
    # Each target's hash is saved only when its upload worked, so a failed one
    # is retried on the next run without sending the file to the others again.
    foreach ($Target in $Pending) {
        try {
            Send-RatingsFile -LocalFile (Resolve-Path $OutputFile).Path -Target $Target
            [System.IO.File]::WriteAllText((Get-UploadedHashFile $Target), $NewHash)
            Write-UploadLog -Message "Upload Complete. Generated pure ASCII INI with $EntryCount validated entries (FormatVersion=$FormatVersion) and uploaded to the $($Target.Label) by FTP." -Level "SUCCESS"
        }
        catch {
            Write-UploadLog -Message "FTP upload to the $($Target.Label) failed: $_" -Level "ERROR"
        }
    }
}

# ==========================================
# SCHEDULED EXECUTION LOOP (EVERY 2 MINUTES)
# ==========================================
Write-UploadLog -Message "Starting GetPlayerRankings.ps1 version $ScriptVersion - Validated Ratings Sync Service (2-Minute Loop)..." -Level "INFO"
Write-UploadLog -Message "Upload targets: $(($Targets | ForEach-Object { $_.Label }) -join ', ')" -Level "INFO"

$GeoDay = ""    # the day UpdateGeoTable.ps1 last ran
while ($true) {
    Update-RatingFiles
    # The country table for the flags: once a day (it only uploads when DB-IP
    # has a new month, or a server doesn't have the current one yet)
    $Today = (Get-Date).ToString("yyyy-MM-dd")
    $GeoScript = Join-Path $PSScriptRoot "UpdateGeoTable.ps1"
    if ($GeoDay -ne $Today -and (Test-Path $GeoScript)) {
        $GeoDay = $Today
        try { & $GeoScript -LogFile $LogFile }
        catch { Write-UploadLog -Message "UpdateGeoTable.ps1 failed: $_" -Level "ERROR" }
    }
    Write-UploadLog -Message "Sleeping for $IntervalSeconds seconds ($($IntervalSeconds / 60) minutes), next run at $((Get-Date).AddSeconds($IntervalSeconds).ToString('HH:mm:ss'))..." -Level "INFO"
    Start-Sleep -Seconds $IntervalSeconds
}
