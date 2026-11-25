# ==========================================
# UpdateGeoTable.ps1
# Builds TeamBalanceGeo.ini - the IP-to-country table the mutator uses for the
# country flags on the team display - from DB-IP's free "IP to Country Lite"
# (published monthly, CC BY 4.0), and uploads it to every game server's System
# folder, next to the ratings file. The mutator reads it at server start and
# looks up each player's IP itself, so no IP address ever leaves the game
# server. A new month takes effect at the server's next restart.
#
# Usage:
#   .\UpdateGeoTable.ps1                   newest month: download, build, upload where needed
#   .\UpdateGeoTable.ps1 -DryRun           download and build only, no upload
#   .\UpdateGeoTable.ps1 -LocalCopy D:\UT2004\System   also copy the ini there (local test server)
#   .\UpdateGeoTable.ps1 -Force            upload even to servers that have this month
# GetPlayerRankings.ps1 runs it once a day; it only does real work when DB-IP
# has published a new month (or a server doesn't have the current one yet).
# Without GetPlayerRankings (e.g. the FFN stats bot makes the ratings), run it
# from its own daily scheduled task (README, "Country table for the flags").
#
# The table (format version 1), read by TeamBalanceGeo.uc:
#   Codes=ad,ae,...     two-letter codes; a range's country is an index into
#                       this list (1 = the first); 0 = no country
#   Ranges=...          the ranges in address order, as many lines as needed
#                       (about 1,000 characters each, a range never split).
#                       Each range: one character for the number of digits,
#                       the range's start minus the previous range's start in
#                       that many base-64 digits (most significant first), and
#                       the country index in two base-64 digits. Base 64 here
#                       is A-Z a-z 0-9 - _ (A = 0), all safe in an ini file.
#                       Each line stands on its own: its first range is
#                       counted from 0 (its start in full). So the mutator
#                       reads only the first range of each line at map start,
#                       finds the line for an address by binary search, and
#                       decodes just that line.
# The first range starts at 0.0.0.0 and the ranges cover every IPv4 address;
# neighbouring ranges with the same country are merged, DB-IP's unknown codes
# (ZZ, --) and gaps are "no country", and where rows overlap the earlier one
# wins.
#
# Depends on:
#   Same folder:  TeamBalanceTools.ps1, GetPlayerRankings.config.psd1 (Servers
#                 list with the FTP logins; the file goes next to each
#                 server's ratings file); run by GetPlayerRankings.ps1 or
#                 its own scheduled task
#   Reads:        https://download.db-ip.com/free/dbip-country-lite-YYYY-MM.csv.gz
#   Output:       in ReportFolder: the download (kept for the month),
#                 TeamBalanceGeo.ini, and TeamBalanceGeo.ini.uploaded-<server>
#                 (the month that server has); TeamBalanceGeo.ini on each
#                 game server, read by the mutator at server start
# ==========================================
param(
    [switch]$DryRun,
    [switch]$Force,
    [string]$LocalCopy = "",
    [string]$LogFile = ""
)

# Shown on every log line. Raise it with every change to this script:
# 1.0.1 = a line before each slow step; no download progress bar.
# 1.0.2 = a line for each server that already has this month, and a summary
#         of the uploads at the end.
# 1.0.3 = the size check after an upload falls back to the folder listing
#         when the server refuses SIZE (one answered 550).
$ScriptVersion = "1.0.3"

# Windows PowerShell 5.1 draws Invoke-WebRequest's progress bar so often that
# it slows the download a lot; the lines below say what is going on instead.
$ProgressPreference = "SilentlyContinue"

$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $Here "TeamBalanceTools.ps1")

$ConfigFile = Join-Path $Here "GetPlayerRankings.config.psd1"
if (-not (Test-Path $ConfigFile)) {
    Write-Host "Missing $ConfigFile - copy GetPlayerRankings.config.example.psd1 to it and fill it in." -ForegroundColor Red
    exit 1
}
$Config = Get-ToolsConfig -ConfigFile $ConfigFile
if (-not $LogFile) { $LogFile = $Config.LogFile }

function Write-GeoLog {
    param ([string]$Message, [string]$Level = "INFO")
    Write-ToolLog -LogFile $LogFile -Version $ScriptVersion -Message "Geo table: $Message" -Level $Level
}

$Folder   = $Config.ReportFolder
$IniName  = "TeamBalanceGeo.ini"
$IniFile  = Join-Path $Folder $IniName
$Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
$MinRanges = 10000    # fewer than this: a broken download, not used
$LineChars = 1000
if (-not (Test-Path $Folder)) { New-Item -ItemType Directory -Path $Folder | Out-Null }

# ==========================================
# 1. THE NEWEST DB-IP MONTH (this month, else last month)
# ==========================================
function Get-DbIpFile {
    $Now = (Get-Date).ToUniversalTime()
    foreach ($Month in @($Now.ToString("yyyy-MM"), $Now.AddMonths(-1).ToString("yyyy-MM"))) {
        $Name = "dbip-country-lite-$Month.csv.gz"
        $Path = Join-Path $Folder $Name
        if (Test-Path $Path) { return @{ Month = $Month; Path = $Path } }
        $Url = "https://download.db-ip.com/free/$Name"
        $Protocols = [System.Net.ServicePointManager]::SecurityProtocol
        if ($Protocols -ne 0 -and -not ($Protocols -band [System.Net.SecurityProtocolType]::Tls12)) {
            [System.Net.ServicePointManager]::SecurityProtocol = $Protocols -bor [System.Net.SecurityProtocolType]::Tls12
        }
        try {
            Write-GeoLog "downloading $Name..." "PROGRESS"
            Invoke-WebRequest -Uri $Url -OutFile "$Path.part" -UseBasicParsing -TimeoutSec 120 -ErrorAction Stop
            Move-Item -LiteralPath "$Path.part" -Destination $Path -Force
            Write-GeoLog "downloaded $Name ($([Math]::Round((Get-Item $Path).Length / 1MB, 1)) MB)"
            # Older downloads are no longer needed
            Get-ChildItem $Folder -Filter "dbip-country-lite-*.csv.gz" | Where-Object { $_.Name -ne $Name } | Remove-Item -ErrorAction SilentlyContinue
            return @{ Month = $Month; Path = $Path }
        }
        catch {
            Remove-Item "$Path.part" -ErrorAction SilentlyContinue
            $Code = 0; if ($_.Exception.Response) { $Code = [int]$_.Exception.Response.StatusCode }
            if ($Code -eq 404) { continue }    # not published yet: try last month
            Write-GeoLog "could not download $Url ($($_.Exception.Message))" "WARNING"
        }
    }
    return $null
}

# ==========================================
# 2. READ AND MERGE (IPv4 only)
# ==========================================
function ConvertTo-IpNumber {
    param ([string]$Text)
    $o = $Text.Trim('"').Split('.')
    if ($o.Count -ne 4) { return -1 }
    [uint32]$a = 0; [uint32]$b = 0; [uint32]$c = 0; [uint32]$d = 0
    if (-not ([uint32]::TryParse($o[0], [ref]$a) -and [uint32]::TryParse($o[1], [ref]$b) -and
              [uint32]::TryParse($o[2], [ref]$c) -and [uint32]::TryParse($o[3], [ref]$d))) { return -1 }
    if ($a -gt 255 -or $b -gt 255 -or $c -gt 255 -or $d -gt 255) { return -1 }
    return [int64](($a * 16777216) + ($b * 65536) + ($c * 256) + $d)
}

function Read-DbIpTable {
    param ([string]$Path)
    # (PowerShell names ignore case: these must not be $s / $e)
    $RowStart = [System.Collections.Generic.List[int64]]::new()
    $RowEnd   = [System.Collections.Generic.List[int64]]::new()
    $RowCode  = [System.Collections.Generic.List[string]]::new()
    $Sorted = $true; [int64]$Last = -1
    $In = [System.IO.File]::OpenRead($Path)
    try {
        $Gz = New-Object System.IO.Compression.GZipStream($In, [System.IO.Compression.CompressionMode]::Decompress)
        $Reader = New-Object System.IO.StreamReader($Gz, [System.Text.Encoding]::ASCII)
        while ($null -ne ($Line = $Reader.ReadLine())) {
            if ($Line.IndexOf(':') -ge 0) { continue }    # IPv6
            $p = $Line.Split(',')
            if ($p.Count -lt 3) { continue }
            $s = ConvertTo-IpNumber $p[0]; $e = ConvertTo-IpNumber $p[1]
            if ($s -lt 0 -or $e -lt $s) { continue }
            if ($s -lt $Last) { $Sorted = $false }
            $Last = $s
            $RowStart.Add($s); $RowEnd.Add($e); $RowCode.Add($p[2].Trim().Trim('"').ToUpperInvariant())
        }
        $Reader.Close()
    }
    finally { $In.Close() }

    # Address order (DB-IP's file already is; sort only if not)
    $Order = 0..($RowStart.Count - 1)
    if (-not $Sorted) {
        $Keys = $RowStart.ToArray(); $Order = [int[]](0..($RowStart.Count - 1))
        [Array]::Sort($Keys, $Order)
    }

    # Codes (index 1..), then the merged ranges
    $Codes = [System.Collections.Generic.List[string]]::new()
    $Index = @{}
    foreach ($x in $RowCode) { if (-not $Index.ContainsKey($x) -and $x -match '^[A-Z]{2}$' -and $x -ne "ZZ") { $Index[$x] = 0 } }
    foreach ($x in ($Index.Keys | Sort-Object)) { $Codes.Add($x); $Index[$x] = $Codes.Count }
    if ($Codes.Count -gt 4095) { throw "More countries than the format allows" }

    $Starts = [System.Collections.Generic.List[int64]]::new()
    $Countries = [System.Collections.Generic.List[int]]::new()
    [int64]$Next = 0
    foreach ($i in $Order) {
        if ($RowEnd[$i] -lt $Next) { continue }        # inside a range already covered
        $From = [Math]::Max($RowStart[$i], $Next)
        if ($From -gt $Next -and ($Countries.Count -eq 0 -or $Countries[$Countries.Count - 1] -ne 0)) {
            $Starts.Add($Next); $Countries.Add(0)    # a gap: no country
        }
        $Ci = 0; if ($Index.ContainsKey($RowCode[$i])) { $Ci = $Index[$RowCode[$i]] }
        if ($Countries.Count -eq 0 -or $Countries[$Countries.Count - 1] -ne $Ci) { $Starts.Add($From); $Countries.Add($Ci) }
        $Next = $RowEnd[$i] + 1
    }
    if ($Next -le 4294967295 -and ($Countries.Count -eq 0 -or $Countries[$Countries.Count - 1] -ne 0)) { $Starts.Add($Next); $Countries.Add(0) }
    return @{ Codes = $Codes; Starts = $Starts; Countries = $Countries }
}

# ==========================================
# 3. ENCODE / DECODE (the format above)
# ==========================================
function ConvertTo-GeoLines {
    param ($Table)
    $Lines = [System.Collections.Generic.List[string]]::new()
    $Sb = New-Object System.Text.StringBuilder
    [int64]$Prev = 0
    for ($i = 0; $i -lt $Table.Starts.Count; $i++) {
        # A new line when this one is full: its first range counts from 0
        if ($Sb.Length -gt $LineChars - 10) { $Lines.Add($Sb.ToString()); [void]$Sb.Clear(); $Prev = 0 }
        [int64]$Delta = $Table.Starts[$i] - $Prev
        $Prev = $Table.Starts[$i]
        $Digits = New-Object System.Text.StringBuilder
        do { [void]$Digits.Insert(0, $Alphabet[[int]($Delta % 64)]); $Delta = [Math]::Floor($Delta / 64) } while ($Delta -gt 0)
        $c = $Table.Countries[$i]
        [void]$Sb.Append("$($Alphabet[$Digits.Length])$($Digits.ToString())$($Alphabet[[int][Math]::Floor($c / 64)])$($Alphabet[$c % 64])")
    }
    if ($Sb.Length -gt 0) { $Lines.Add($Sb.ToString()) }
    return $Lines
}

# Reads the lines back (the self-check, and what the mutator does).
function ConvertFrom-GeoLines {
    param ($Lines)
    $Value = New-Object int[] 128
    for ($k = 0; $k -lt 64; $k++) { $Value[[int][char]$Alphabet[$k]] = $k }
    $Starts = [System.Collections.Generic.List[int64]]::new()
    $Countries = [System.Collections.Generic.List[int]]::new()
    foreach ($L in $Lines) {
        $ch = $L.ToCharArray()
        [int64]$Prev = 0    # each line counts from 0
        $i = 0
        while ($i -lt $ch.Length) {
            $n = $Value[[int]$ch[$i]]; $i++
            [int64]$Delta = 0
            for ($k = 0; $k -lt $n; $k++) { $Delta = $Delta * 64 + $Value[[int]$ch[$i]]; $i++ }
            $c = $Value[[int]$ch[$i]] * 64 + $Value[[int]$ch[$i + 1]]; $i += 2
            $Prev += $Delta
            $Starts.Add($Prev); $Countries.Add($c)
        }
    }
    return @{ Starts = $Starts; Countries = $Countries }
}

# ==========================================
# 4. BUILD THE INI (when the month changed)
# ==========================================
$Db = Get-DbIpFile
if (-not $Db) {
    if (Test-Path $IniFile) { Write-GeoLog "no DB-IP file for this or last month; keeping $IniName" "WARNING" }
    else { Write-GeoLog "no DB-IP file for this or last month, and no table yet" "ERROR"; exit 1 }
}

$Month = ""
if (Test-Path $IniFile) {
    $m = Select-String -Path $IniFile -Pattern '^Month=(.+)$' | Select-Object -First 1
    if ($m) { $Month = $m.Matches[0].Groups[1].Value.Trim() }
}
if ($Db -and ($Month -ne $Db.Month -or $Force)) {
    $Started = Get-Date
    Write-GeoLog "building $IniName for $($Db.Month) (can take a few minutes)..." "PROGRESS"
    $Table = Read-DbIpTable $Db.Path
    $Count = $Table.Starts.Count
    if ($Count -lt $MinRanges) {
        Write-GeoLog "$($Db.Path) gave only $Count ranges (a broken download?) - not used" "ERROR"
        Remove-Item $Db.Path -ErrorAction SilentlyContinue
        exit 1
    }
    $Lines = ConvertTo-GeoLines $Table

    # Self-check: the lines must read back to the same table
    $Back = ConvertFrom-GeoLines $Lines
    $Ok = $Back.Starts.Count -eq $Count
    for ($i = 0; $Ok -and $i -lt $Count; $i++) {
        if ($Back.Starts[$i] -ne $Table.Starts[$i] -or $Back.Countries[$i] -ne $Table.Countries[$i]) { $Ok = $false }
    }
    if (-not $Ok -or $Table.Starts[0] -ne 0) { Write-GeoLog "SELF-CHECK FAILED: the encoded table does not read back the same - nothing written" "ERROR"; exit 1 }

    $Text = New-Object System.Text.StringBuilder
    [void]$Text.Append("[TeamBalance.TeamBalanceGeo]`r`n")
    [void]$Text.Append("FormatVersion=1`r`n")
    [void]$Text.Append("Month=$($Db.Month)`r`n")
    [void]$Text.Append("Source=IP geolocation by DB-IP (db-ip.com), CC BY 4.0`r`n")
    [void]$Text.Append("RangeCount=$Count`r`n")
    [void]$Text.Append("Codes=$(($Table.Codes | ForEach-Object { $_.ToLowerInvariant() }) -join ',')`r`n")
    foreach ($L in $Lines) { [void]$Text.Append("Ranges=$L`r`n") }
    [System.IO.File]::WriteAllText("$IniFile.tmp", $Text.ToString(), [System.Text.Encoding]::ASCII)
    Move-Item -LiteralPath "$IniFile.tmp" -Destination $IniFile -Force
    $Month = $Db.Month
    Write-GeoLog "built $IniName for ${Month}: $Count ranges, $($Table.Codes.Count) countries, $($Lines.Count) lines, $([Math]::Round((Get-Item $IniFile).Length / 1MB, 2)) MB, in $([int]((Get-Date) - $Started).TotalSeconds) s"
}

if ($LocalCopy) {
    Copy-Item -LiteralPath $IniFile -Destination (Join-Path $LocalCopy $IniName) -Force
    Write-GeoLog "copied $IniName to $LocalCopy"
}
if ($DryRun) { Write-GeoLog "dry run - nothing uploaded ($Month)"; exit 0 }

# ==========================================
# 5. UPLOAD (each server once per month)
# ==========================================
$Bytes = [System.IO.File]::ReadAllBytes($IniFile)
$Uploaded = @(); $HadIt = @(); $Failed = @()
foreach ($S in $Config.Servers) {
    $Marker = "$IniFile.uploaded-$($S.Name)"
    if (-not $Force -and (Test-Path $Marker) -and ((Get-Content -Raw $Marker).Trim() -eq $Month)) {
        Write-GeoLog "$($S.Label) already has $IniName ($Month), uploaded $((Get-Item $Marker).LastWriteTime.ToString('yyyy-MM-dd HH:mm'))"
        $HadIt += $S.Name
        continue
    }
    $FolderUri = $S.Server.Substring(0, $S.Server.LastIndexOf('/') + 1)
    $Uri = $FolderUri + $IniName
    try {
        Write-GeoLog "uploading $IniName ($([Math]::Round($Bytes.Length / 1MB, 1)) MB) to $($S.Label)..." "PROGRESS"
        Send-FtpFile -Bytes $Bytes -Uri $Uri -Target $S
        # Some FTP servers refuse SIZE (550, as one did): then the size from
        # the folder listing; if that can't be read either, not checked
        [long]$Size = -1
        try { $Size = Get-FtpFileSize -Uri $Uri -Target $S }
        catch {
            try { $Listed = Get-FtpFileSizes -Uri $FolderUri -Target $S; if ($Listed.ContainsKey($IniName)) { $Size = $Listed[$IniName] } } catch { }
        }
        if ($Size -lt 0) { Write-GeoLog "$($S.Label) took the file but does not say its size - size not checked" "WARNING" }
        elseif ($Size -ne $Bytes.Length) { throw "the server has $Size bytes, $($Bytes.Length) were sent" }
        [System.IO.File]::WriteAllText($Marker, $Month)
        Write-GeoLog "uploaded $IniName ($Month) to $($S.Label); it is read at the server's next start" "SUCCESS"
        $Uploaded += $S.Name
    }
    catch {
        Write-GeoLog "upload to $($S.Label) failed: $($_.Exception.Message) - trying again next run" "ERROR"
        $Failed += $S.Name
    }
}

# One line for all servers: uploaded now, had it already, failed
function Format-Names ($Names) { if ($Names.Count) { $Names -join ", " } else { "none" } }
if ($Config.Servers.Count) {
    $Level = if ($Failed.Count) { "WARNING" } else { "SUCCESS" }
    Write-GeoLog "$Month on the game servers: uploaded now: $(Format-Names $Uploaded); had it already: $(Format-Names $HadIt); failed: $(Format-Names $Failed)" $Level
}
