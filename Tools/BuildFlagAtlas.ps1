# ==========================================
# BuildFlagAtlas.ps1
# Builds the flag texture for the country flags on the team display:
# TeamBalanceTeams_V1\Textures\FlagAtlas.tga (all flags in one 512x512
# picture) and TeamBalanceTeams_V1\Classes\TeamBalanceFlags.uc (which flag is
# where). Run it once, when the flags change - then the client package needs
# a new name (TeamBalanceTeams_V2), like any change to it after its release.
#
# Flags: Flagpedia's (flagcdn.com, public domain), as a zip of PNG files
# (h40\<code>.png, 252 two-letter codes, as flagcdn.com serves them).
# The UT2004 logo for players with no known country: an icon file
# (UT2004Logo.ico), in the last cell.
#
# Layout: cells of 32x24, 16 per row, 21 rows (336 cells). Each flag sits in
# the 30x20 (3:2) slot at +1,+2 of its cell: a
# wide flag shrunk to the slot's width, a narrow one centred, with a faint
# dark outline so white flags keep their edge. The rest of a cell is
# transparent, so neighbouring flags never bleed into each other.
#
# Usage:
#   .\BuildFlagAtlas.ps1 -FlagsZip <flags.zip> -LogoIco <UT2004Logo.ico>
# ==========================================
param(
    [Parameter(Mandatory)][string]$FlagsZip,
    [Parameter(Mandatory)][string]$LogoIco
)

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.IO.Compression.FileSystem

$Repo     = Split-Path -Parent $PSScriptRoot
$OutTga   = Join-Path $Repo "TeamBalanceTeams_V1\Textures\FlagAtlas.tga"
$OutClass = Join-Path $Repo "TeamBalanceTeams_V1\Classes\TeamBalanceFlags.uc"
$Size = 512; $CellW = 32; $CellH = 24; $PerRow = 16; $SlotW = 30; $SlotH = 20
$Cells = $PerRow * [Math]::Floor($Size / $CellH)
$LogoCell = $Cells - 1

# The flags, by code
$Zip = [System.IO.Compression.ZipFile]::OpenRead($FlagsZip)
$Flags = @{}
foreach ($e in $Zip.Entries) {
    if ($e.FullName -match '^h40/([a-z]{2})\.png$') { $Flags[$matches[1]] = $e }
}
$Codes = @($Flags.Keys | Sort-Object)
if ($Codes.Count -eq 0 -or $Codes.Count -ge $LogoCell) { throw "Found $($Codes.Count) flags in $FlagsZip" }

$Atlas = New-Object System.Drawing.Bitmap($Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$G = [System.Drawing.Graphics]::FromImage($Atlas)
$G.Clear([System.Drawing.Color]::Transparent)
$G.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$G.PixelOffsetMode   = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$G.SmoothingMode     = [System.Drawing.Drawing2D.SmoothingMode]::None
$Outline = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(70, 0, 0, 0), 1)

# One picture into cell i's slot: shrunk to fit, centred, outlined.
function Add-ToCell {
    param ([System.Drawing.Image]$Img, [int]$Cell, [bool]$Outlined)
    $Scale = [Math]::Min($SlotW / $Img.Width, $SlotH / $Img.Height)
    $W = [Math]::Max(1, [int][Math]::Round($Img.Width * $Scale))
    $H = [Math]::Max(1, [int][Math]::Round($Img.Height * $Scale))
    $X = ($Cell % $PerRow) * $CellW + 1 + [int][Math]::Floor(($SlotW - $W) / 2)
    $Y = [Math]::Floor($Cell / $PerRow) * $CellH + 2 + [int][Math]::Floor(($SlotH - $H) / 2)
    $G.DrawImage($Img, (New-Object System.Drawing.Rectangle($X, $Y, $W, $H)))
    if ($Outlined) { $G.DrawRectangle($Outline, $X, $Y, $W - 1, $H - 1) }
}

for ($i = 0; $i -lt $Codes.Count; $i++) {
    $Stream = $Flags[$Codes[$i]].Open()
    try {
        $Img = [System.Drawing.Image]::FromStream($Stream)
        Add-ToCell $Img $i $true
        $Img.Dispose()
    }
    finally { $Stream.Close() }
}
$Zip.Dispose()

# The UT2004 logo: the icon's largest picture
$Icon = New-Object System.Drawing.Icon($LogoIco, 256, 256)
$Logo = $Icon.ToBitmap()
Add-ToCell $Logo $LogoCell $false
$Logo.Dispose(); $Icon.Dispose(); $G.Dispose()

# TGA: 32-bit, uncompressed, rows bottom-up (the usual origin)
$Header = New-Object byte[] 18
$Header[2] = 2                                              # true colour
$Header[12] = $Size % 256; $Header[13] = [Math]::Floor($Size / 256)
$Header[14] = $Size % 256; $Header[15] = [Math]::Floor($Size / 256)
$Header[16] = 32; $Header[17] = 8                           # 32 bits, 8 of them alpha
$Rect = New-Object System.Drawing.Rectangle(0, 0, $Size, $Size)
$Data = $Atlas.LockBits($Rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$Row = New-Object byte[] ($Size * 4)
New-Item -ItemType Directory -Force -Path (Split-Path $OutTga) | Out-Null
$Out = [System.IO.File]::Create($OutTga)
try {
    $Out.Write($Header, 0, 18)
    for ($y = $Size - 1; $y -ge 0; $y--) {
        [System.Runtime.InteropServices.Marshal]::Copy([IntPtr]($Data.Scan0.ToInt64() + $y * $Data.Stride), $Row, 0, $Row.Length)
        $Out.Write($Row, 0, $Row.Length)                    # already B,G,R,A
    }
}
finally { $Out.Close(); $Atlas.UnlockBits($Data); $Atlas.Dispose() }

# Which flag is where
$List = "," + ($Codes -join ",") + ","
$Class = @"
//=============================================================================
// TeamBalanceFlags  (package TeamBalanceTeams_V1)
// GENERATED by Tools\BuildFlagAtlas.ps1 - do not edit by hand.
// Which flag is where in FlagAtlas (imported in TeamBalanceTeamsView): the
// flag with code Codes[3*i+1..3*i+2] is in cell i, at x = (i % $PerRow) * $CellW,
// y = (i / $PerRow) * $CellH; the flag fills (part of) the ${SlotW}x$SlotH slot at +1,+2.
// The UT2004 logo (no known country) is in cell LogoCell.
// Flags: Flagpedia.net (public domain).
//=============================================================================
class TeamBalanceFlags extends Object;

const CellW    = $CellW;
const CellH    = $CellH;
const PerRow   = $PerRow;
const SlotW    = $SlotW;
const SlotH    = $SlotH;
const LogoCell = $LogoCell;

var string Codes;    // ",ad,ae,...,": flag i is at 3*i (each entry is ",xx")

// The cell of a two-letter code, or LogoCell for none / an unknown code.
static function int CellOf(string Code)
{
    local int i;

    if (Len(Code) != 2)
        return LogoCell;
    i = InStr(default.Codes, "," `$ Code `$ ",");
    if (i < 0)
        return LogoCell;
    return i / 3;
}

// The top left corner of cell i's ${SlotW}x$SlotH slot in FlagAtlas.
static function CellSlot(int Cell, out float U, out float V)
{
    U = (Cell % PerRow) * CellW + 1;
    V = (Cell / PerRow) * CellH + 2;
}

defaultproperties
{
    Codes="$List"
}
"@
[System.IO.File]::WriteAllText($OutClass, $Class.Replace("`r`n", "`n").Replace("`n", "`r`n"), (New-Object System.Text.UTF8Encoding($false)))

"Flags: $($Codes.Count), logo in cell $LogoCell"
"Wrote $OutTga ($((Get-Item $OutTga).Length) bytes) and $OutClass"
