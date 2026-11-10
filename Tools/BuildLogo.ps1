# ==========================================
# BuildLogo.ps1
# Draws the pictures of the team display (32-bit TGA with alpha):
#   TeamBalanceTeams_V1\Textures\Logo.tga   256x128, the mutator's logo (left)
#                                           and, for when balancing is off,
#                                           the vote-off sign (icon 11) at
#                                           the same size (right)
#   TeamBalanceTeams_V1\Textures\Icons.tga  256x512, 64x64 icons for the
#                                           match timeline and after the
#                                           names (32 cells, 4 to a row)
#   TeamBalanceTeams_V1\Textures\Dashes.tga 64x8, white dashes on clear,
#                                           repeated along the timeline's
#                                           dashed lines (rows 0-3: 38 of
#                                           every 64 on) and dotted lines
#                                           (rows 4-7: 21 of every 64), so
#                                           each line is one tile
# Run it once, when they change - then the client package needs a new name
# (TeamBalanceTeams_V2), like any change to it after its release.
#
# The logo: a round badge split Red | Blue (the teams as the display shows
# them, Red on the left), a white ring, and a white balance scale with a gold
# knob. Colours are the display's own: Red 255,80,80, Blue 90,150,255, gold
# 240,180,30 (your name).
#
# The icons (TeamBalanceTeamsView.DrawIcon), 4 to a row. The flags have their
# pole at x 12 and from y 4 to 60 of their cell, the banner from x 14 to 58:
#   0 (0,0)     a waving yellow flag: a capture (on the timeline, and after
#               the name of the player who capped)
#   1 (64,0)    a blood drop: First Blood, after the name
#   2 (128,0)   a waving checkered flag: the match ran out of time
#   3 (192,0)   a red player with a white arrow down: the balancer moved a
#               player from Red to Blue
#   4 (0,64)    a blue player with a white arrow up: ...from Blue to Red
#   5 (64,64)   a red player with a hollow arrow down (a white outline): a
#               player switched from Red to Blue themselves
#   6 (128,64)  a blue player with a hollow arrow up: ...from Blue to Red
#   7 (192,64)  a red player with a green plus: joined Red
#   8 (0,128)   a blue player with a green plus: joined Blue
#   9 (64,128)  a dimmed red player with a red minus: left Red
#   10 (128,128) a dimmed blue player with a red minus: left Blue
#   11 (192,128) a red "no" sign over a white balance scale: this player
#               voted balancing off (!voteoff), after their name
#   12 (0,192)  a gold push pin, tilted: your team display is pinned
#               (!teams pin), after your name
#   13 (64,192) a flame: killing sprees, after the name (their short names
#               beside it)
#   14 (128,192) a skull: multi-kills, the same way
#   15 (192,192) a green sniper's sight on a head, on a dark disc: Head
#               Hunter, after the name
#   16 (0,256)  a dark top hat with a gold band: a Hat Trick (3 captures),
#               after the name
#   17 to 31    empty
#
# Usage:
#   .\BuildLogo.ps1
#   .\BuildLogo.ps1 -Preview <file.png>    also a 1024x512 logo pair and a 1024x2048
#                                          icons copy (<file>-icons.png)
# ==========================================
param(
    [string]$Preview = ""
)

Add-Type -AssemblyName System.Drawing

$Repo   = Split-Path -Parent $PSScriptRoot
$OutTga = Join-Path $Repo "TeamBalanceTeams_V1\Textures\Logo.tga"
$Size   = 128

$Red   = [System.Drawing.Color]::FromArgb(255, 255, 80, 80)
$Blue  = [System.Drawing.Color]::FromArgb(255, 90, 150, 255)
$Gold  = [System.Drawing.Color]::FromArgb(255, 240, 180, 30)
$White = [System.Drawing.Color]::FromArgb(255, 240, 240, 240)

function New-Brush($Color) { New-Object System.Drawing.SolidBrush $Color }
function New-RoundPen($Color, [float]$Width) {
    $P = New-Object System.Drawing.Pen $Color, $Width
    $P.StartCap = 'Round'; $P.EndCap = 'Round'; $P.LineJoin = 'Round'
    $P
}
function New-RoundRect([float]$X, [float]$Y, [float]$W, [float]$H, [float]$R) {
    $P = New-Object System.Drawing.Drawing2D.GraphicsPath
    $P.AddArc($X, $Y, 2 * $R, 2 * $R, 180, 90)
    $P.AddArc($X + $W - 2 * $R, $Y, 2 * $R, 2 * $R, 270, 90)
    $P.AddArc($X + $W - 2 * $R, $Y + $H - 2 * $R, 2 * $R, 2 * $R, 0, 90)
    $P.AddArc($X, $Y + $H - 2 * $R, 2 * $R, 2 * $R, 90, 90)
    $P.CloseFigure()
    $P
}

# The logo at any size: drawn on a 256x256 grid, scaled to $Pixels.
function New-Logo([int]$Pixels) {
    $Bmp = New-Object System.Drawing.Bitmap $Pixels, $Pixels, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $G = [System.Drawing.Graphics]::FromImage($Bmp)
    $G.SmoothingMode = 'AntiAlias'
    $G.PixelOffsetMode = 'HighQuality'
    $G.Clear([System.Drawing.Color]::Transparent)
    $G.ScaleTransform($Pixels / 256.0, $Pixels / 256.0)

    # badge: Red | Blue, white ring
    $G.FillPie((New-Brush $Red), 12, 12, 232, 232, 90, 180)
    $G.FillPie((New-Brush $Blue), 12, 12, 232, 232, 270, 180)
    $G.DrawEllipse((New-RoundPen $White 12), 14, 14, 228, 228)
    # scale: post, beam, strings, bowls, base, knob
    $G.FillRectangle((New-Brush $White), 121, 62, 14, 120)
    $G.FillPath((New-Brush $White), (New-RoundRect 48 62 160 14 7))
    $Pen = New-RoundPen $White 5
    $G.DrawLine($Pen, 62, 72, 40, 136);   $G.DrawLine($Pen, 62, 72, 84, 136)
    $G.DrawLine($Pen, 194, 72, 172, 136); $G.DrawLine($Pen, 194, 72, 216, 136)
    $G.FillPie((New-Brush $White), 32, 110, 60, 50, 0, 180)
    $G.FillPie((New-Brush $White), 164, 110, 60, 50, 0, 180)
    $G.FillPath((New-Brush $White), (New-RoundRect 88 178 80 16 8))
    $G.FillEllipse((New-Brush $Gold), 116, 44, 24, 24)
    $G.Dispose()
    $Bmp
}

# A waving banner from the pole (x 14) to x 58, about y 10 to 38 of a 64 cell.
function New-Banner {
    $P = New-Object System.Drawing.Drawing2D.GraphicsPath
    $P.AddBezier(14, 10, 26, 3, 42, 19, 58, 11)
    $P.AddLine(58, 11, 58, 37)
    $P.AddBezier(58, 37, 42, 45, 26, 29, 14, 36)
    $P.CloseFigure()
    $P
}

# A flag in a 64x64 cell at its origin: pole, knob, banner (yellow, or
# checkered), shaded along the wave, with a dark outline.
function Add-Flag($G, [bool]$Checkered) {
    $Dark = [System.Drawing.Color]::FromArgb(230, 40, 30, 10)
    $G.FillRectangle((New-Brush $Dark), 9.5, 5, 5, 56.5)                       # the pole's outline
    $G.FillRectangle((New-Brush ([System.Drawing.Color]::FromArgb(255, 225, 225, 225))), 10.5, 6, 3, 54)
    $Banner = New-Banner
    if ($Checkered) {
        $G.FillPath((New-Brush $White), $Banner)
        $State = $G.Save()
        $G.SetClip($Banner)
        for ($cx = 0; $cx -lt 7; $cx++) {
            for ($cy = 0; $cy -lt 7; $cy++) {
                if (($cx + $cy) % 2 -eq 0) {
                    $G.FillRectangle((New-Brush ([System.Drawing.Color]::FromArgb(255, 20, 20, 20))), 14 + $cx * 7, 2 + $cy * 7 + $cx * 0.6, 7, 7)
                }
            }
        }
        $G.Restore($State)
    }
    else {
        $Grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.PointF 14, 0), (New-Object System.Drawing.PointF 58, 0), $White, $White
        $Blend = New-Object System.Drawing.Drawing2D.ColorBlend 4
        $Blend.Colors = [System.Drawing.Color[]]@(
            [System.Drawing.Color]::FromArgb(255, 255, 228, 100),
            [System.Drawing.Color]::FromArgb(255, 222, 160, 25),
            [System.Drawing.Color]::FromArgb(255, 255, 220, 80),
            [System.Drawing.Color]::FromArgb(255, 235, 175, 35))
        $Blend.Positions = [float[]]@(0, 0.38, 0.72, 1)
        $Grad.InterpolationColors = $Blend
        $G.FillPath($Grad, $Banner)
    }
    if ($Checkered) {    # the wave's shading over the checks
        $Shade = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.PointF 14, 0), (New-Object System.Drawing.PointF 58, 0), $White, $White
        $Blend = New-Object System.Drawing.Drawing2D.ColorBlend 4
        $Blend.Colors = [System.Drawing.Color[]]@(
            [System.Drawing.Color]::FromArgb(0, 0, 0, 0),
            [System.Drawing.Color]::FromArgb(90, 0, 0, 0),
            [System.Drawing.Color]::FromArgb(0, 0, 0, 0),
            [System.Drawing.Color]::FromArgb(50, 0, 0, 0))
        $Blend.Positions = [float[]]@(0, 0.38, 0.72, 1)
        $Shade.InterpolationColors = $Blend
        $G.FillPath($Shade, $Banner)
    }
    $G.DrawPath((New-Object System.Drawing.Pen $Dark, 2), $Banner)
    $G.FillEllipse((New-Brush $Dark), 6.5, 0.5, 11, 11)                        # the knob
    if ($Checkered) { $G.FillEllipse((New-Brush $White), 8, 2, 8, 8) }
    else            { $G.FillEllipse((New-Brush $Gold), 8, 2, 8, 8) }
}

# A player, in a 64x64 cell at its origin (left half): head and shoulders in
# $Col, with a dark outline; with $Alpha below 1, dimmed.
function Add-Player($G, $Col, [float]$Alpha) {
    $Dark = [System.Drawing.Color]::FromArgb([int](230 * $Alpha), 20, 20, 20)
    $Edge = New-Object System.Drawing.Pen $Dark, 2.5
    $Fill = [System.Drawing.Color]::FromArgb([int](255 * $Alpha), $Col.R, $Col.G, $Col.B)
    $Body = New-Object System.Drawing.Drawing2D.GraphicsPath
    $Body.AddArc(5, 31, 30, 40, 180, 180)
    $Body.AddLine(35, 51, 35, 58)
    $Body.AddLine(35, 58, 5, 58)
    $Body.CloseFigure()
    $G.FillPath((New-Brush $Fill), $Body)
    $G.DrawPath($Edge, $Body)
    $G.FillEllipse((New-Brush $Fill), 10.5, 8, 19, 19)
    $G.DrawEllipse($Edge, 10.5, 8, 19, 19)
}

# A player who changed team, in a 64x64 cell at its origin: a player in the
# colour of the team they left (left), an arrow toward the team they joined
# (right; down, or with $Up up): solid white for the balancer's moves; with
# $Hollow, a wider white outline around a dark inside for a player's own
# switch (a yellow arrow looked too much like the white one). Dark outlines.
function Add-Mover($G, $From, [bool]$Up, [bool]$Hollow) {
    $Dark = [System.Drawing.Color]::FromArgb(230, 20, 20, 20)
    Add-Player $G $From 1.0
    # the arrow down (flipped in its place for up)
    if ($Up) { $G.TranslateTransform(0, 64); $G.ScaleTransform(1, -1) }
    $Arrow = New-Object System.Drawing.Drawing2D.GraphicsPath
    if ($Hollow) {
        # wider, so the inside still shows at the timeline's size; round
        # joins keep the outline inside the cell
        $Arrow.AddPolygon([System.Drawing.PointF[]]@(
            (New-Object System.Drawing.PointF 42, 6), (New-Object System.Drawing.PointF 54, 6),
            (New-Object System.Drawing.PointF 54, 34), (New-Object System.Drawing.PointF 60, 34),
            (New-Object System.Drawing.PointF 48, 57), (New-Object System.Drawing.PointF 36, 34),
            (New-Object System.Drawing.PointF 42, 34)))
        $G.FillPath((New-Brush ([System.Drawing.Color]::FromArgb(150, 20, 20, 20))), $Arrow)
        $Edge = New-RoundPen $Dark 8
        $G.DrawPath($Edge, $Arrow)
        $G.DrawPath((New-RoundPen $White 4.5), $Arrow)
        return
    }
    $Edge = New-Object System.Drawing.Pen $Dark, 2.5
    $Arrow.AddPolygon([System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF 45, 6), (New-Object System.Drawing.PointF 53, 6),
        (New-Object System.Drawing.PointF 53, 38), (New-Object System.Drawing.PointF 61, 38),
        (New-Object System.Drawing.PointF 49, 58), (New-Object System.Drawing.PointF 37, 38),
        (New-Object System.Drawing.PointF 45, 38)))
    $G.FillPath((New-Brush $White), $Arrow)
    $G.DrawPath($Edge, $Arrow)
}

# A player who joined (a green plus) or left (dimmed, a red minus), in a
# 64x64 cell at its origin; the player in their team's colour.
function Add-Joiner($G, $Col, [bool]$Joined) {
    $Dark = [System.Drawing.Color]::FromArgb(230, 20, 20, 20)
    if ($Joined) {
        Add-Player $G $Col 1.0
        $Badge = [System.Drawing.Color]::FromArgb(255, 25, 135, 35)    # dark enough for the white plus to stand out
    }
    else {
        Add-Player $G $Col 0.45
        $Badge = [System.Drawing.Color]::FromArgb(255, 235, 70, 70)
    }
    # the badge: big and bold, over the player's shoulder, so it reads small
    $G.FillEllipse((New-Brush $Dark), 23, 21, 41, 41)
    $G.FillEllipse((New-Brush $Badge), 26, 24, 35, 35)
    $Sign = New-Object System.Drawing.Pen $White, 8
    $G.DrawLine($Sign, 33, 41.5, 54, 41.5)
    if ($Joined) { $G.DrawLine($Sign, 43.5, 31, 43.5, 52) }
}

# A vote to turn balancing off, in a 64x64 cell at its origin: a white
# balance scale (the logo's) on a dark disc, under a red "no" sign.
function Add-VoteOff($G) {
    $Dark = [System.Drawing.Color]::FromArgb(235, 25, 25, 25)
    $No = [System.Drawing.Color]::FromArgb(255, 235, 60, 60)
    $G.FillEllipse((New-Brush $Dark), 3, 3, 58, 58)
    # the scale: post, beam, strings, bowls, base
    $G.FillRectangle((New-Brush $White), 30, 17, 4, 28)
    $G.FillPath((New-Brush $White), (New-RoundRect 15 16 34 4 2))
    $Pen = New-RoundPen $White 2
    $G.DrawLine($Pen, 19, 19, 14, 33); $G.DrawLine($Pen, 19, 19, 24, 33)
    $G.DrawLine($Pen, 45, 19, 40, 33); $G.DrawLine($Pen, 45, 19, 50, 33)
    $G.FillPie((New-Brush $White), 12, 27, 14, 12, 0, 180)
    $G.FillPie((New-Brush $White), 38, 27, 14, 12, 0, 180)
    $G.FillPath((New-Brush $White), (New-RoundRect 23 43 18 4 2))
    # the sign: ring and slash
    $G.DrawEllipse((New-Object System.Drawing.Pen $No, 6), 6, 6, 52, 52)
    $G.DrawLine((New-Object System.Drawing.Pen $No, 6), 14, 14, 50, 50)
}

# A push pin, in a 64x64 cell at its origin: a gold head, neck and flange
# (your name's gold) with a dark outline and a light streak, and a silver
# needle, drawn upright and tilted 40 degrees, as if stuck in.
function Add-Pin($G) {
    $Dark = [System.Drawing.Color]::FromArgb(235, 25, 20, 10)
    $Edge = New-Object System.Drawing.Pen $Dark, 2.5
    $G.TranslateTransform(32, 32); $G.RotateTransform(40); $G.TranslateTransform(-32, -32)
    # the needle under the rest: dark, then silver
    $G.DrawLine((New-RoundPen $Dark 5.5), 32, 36, 32, 60)
    $G.DrawLine((New-RoundPen ([System.Drawing.Color]::FromArgb(255, 210, 210, 215)) 2.5), 32, 37, 32, 59)
    $Body = New-Object System.Drawing.Drawing2D.GraphicsPath
    $Body.AddPolygon([System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF 26, 15), (New-Object System.Drawing.PointF 38, 15),
        (New-Object System.Drawing.PointF 36, 31), (New-Object System.Drawing.PointF 28, 31)))
    $Head = New-RoundRect 19 5 26 11 5
    $Flange = New-RoundRect 15 29 34 9 4.5
    foreach ($Part in $Body, $Head, $Flange) {
        $G.FillPath((New-Brush $Gold), $Part)
        $G.DrawPath($Edge, $Part)
    }
    $Shine = New-RoundPen ([System.Drawing.Color]::FromArgb(200, 255, 240, 170)) 2.5
    $G.DrawLine($Shine, 23, 9, 30, 9)
    $G.DrawLine($Shine, 20, 32.5, 27, 32.5)
}

# A flame, in a 64x64 cell at its origin: red-orange below to orange above,
# a yellow core, a dark outline (a killing spree).
function Add-Flame($G) {
    $Dark = [System.Drawing.Color]::FromArgb(235, 40, 15, 5)
    $Outer = New-Object System.Drawing.Drawing2D.GraphicsPath
    $Outer.AddBezier(32, 61, 15, 61, 8, 47, 14, 35)
    $Outer.AddBezier(14, 35, 18, 27, 26, 22, 28, 5)
    $Outer.AddBezier(28, 5, 34, 16, 46, 24, 50, 36)
    $Outer.AddBezier(50, 36, 55, 49, 48, 61, 32, 61)
    $Outer.CloseFigure()
    $Grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.PointF 0, 61), (New-Object System.Drawing.PointF 0, 5),
        ([System.Drawing.Color]::FromArgb(255, 225, 60, 20)), ([System.Drawing.Color]::FromArgb(255, 255, 170, 40))
    $G.FillPath($Grad, $Outer)
    $G.DrawPath((New-RoundPen $Dark 2.5), $Outer)
    $Inner = New-Object System.Drawing.Drawing2D.GraphicsPath
    $Inner.AddBezier(32, 57, 24, 57, 20, 50, 23, 43)
    $Inner.AddBezier(23, 43, 26, 37, 30, 34, 31, 25)
    $Inner.AddBezier(31, 25, 35, 32, 42, 37, 42, 45)
    $Inner.AddBezier(42, 45, 43, 52, 39, 57, 32, 57)
    $Inner.CloseFigure()
    $G.FillPath((New-Brush ([System.Drawing.Color]::FromArgb(255, 255, 230, 100))), $Inner)
}

# A skull, in a 64x64 cell at its origin: bone white with a dark outline,
# dark eyes, nose and teeth (a multi-kill).
function Add-Skull($G) {
    $Dark = New-Brush ([System.Drawing.Color]::FromArgb(235, 25, 25, 25))
    $Bone = New-Brush ([System.Drawing.Color]::FromArgb(255, 236, 232, 220))
    # the outline: the same shapes a little bigger, in dark, under them
    $G.FillEllipse($Dark, 9.5, 3.5, 45, 41)
    $G.FillPath($Dark, (New-RoundRect 17.5 33.5 29 21 6))
    $G.FillEllipse($Bone, 12, 6, 40, 36)
    $G.FillPath($Bone, (New-RoundRect 20 36 24 16 4))
    $G.FillEllipse($Dark, 18.5, 19, 11.5, 12)
    $G.FillEllipse($Dark, 34, 19, 11.5, 12)
    $G.FillPolygon($Dark, [System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF 32, 31), (New-Object System.Drawing.PointF 29, 37.5),
        (New-Object System.Drawing.PointF 35, 37.5)))
    $Teeth = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(235, 25, 25, 25)), 2
    foreach ($TX in 26.5, 32, 37.5) { $G.DrawLine($Teeth, $TX, 43, $TX, 51) }
}

# A blood drop, in a 64x64 cell at its origin: bright red at the top left to
# dark red below, a dark outline, a light streak on the left (First Blood).
function Add-BloodDrop($G) {
    $Dark = [System.Drawing.Color]::FromArgb(235, 40, 5, 5)
    $Drop = New-Object System.Drawing.Drawing2D.GraphicsPath
    $Drop.AddBezier(32, 4, 35, 15, 50, 29, 50, 42)
    $Drop.AddBezier(50, 42, 50, 53, 42, 61, 32, 61)
    $Drop.AddBezier(32, 61, 22, 61, 14, 53, 14, 42)
    $Drop.AddBezier(14, 42, 14, 29, 29, 15, 32, 4)
    $Drop.CloseFigure()
    $Grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.PointF 18, 18), (New-Object System.Drawing.PointF 46, 62),
        ([System.Drawing.Color]::FromArgb(255, 240, 50, 45)), ([System.Drawing.Color]::FromArgb(255, 140, 0, 10))
    $G.FillPath($Grad, $Drop)
    $G.DrawPath((New-RoundPen $Dark 2.5), $Drop)
    $G.DrawArc((New-RoundPen ([System.Drawing.Color]::FromArgb(200, 255, 205, 195)) 3), 19, 30, 22, 24, 165, 60)
}

# A sniper's sight on a head, in a 64x64 cell at its origin: a light grey
# head and shoulders on a dark disc, a green ring, four ticks and a dot on
# the head (Head Hunter).
function Add-Reticle($G) {
    $Dark = [System.Drawing.Color]::FromArgb(235, 25, 25, 25)
    $Sight = [System.Drawing.Color]::FromArgb(255, 70, 225, 70)
    $Light = New-Brush ([System.Drawing.Color]::FromArgb(255, 205, 205, 210))
    $G.FillEllipse((New-Brush $Dark), 3, 3, 58, 58)
    $State = $G.Save()
    $Disc = New-Object System.Drawing.Drawing2D.GraphicsPath
    $Disc.AddEllipse(3, 3, 58, 58)
    $G.SetClip($Disc)
    $G.FillEllipse($Light, 23, 17, 18, 20)                                      # the head, its middle at 32, 27
    $Body = New-Object System.Drawing.Drawing2D.GraphicsPath
    $Body.AddArc(13, 41, 38, 40, 180, 180)
    $Body.CloseFigure()
    $G.FillPath($Light, $Body)
    $G.Restore($State)
    $G.DrawEllipse((New-Object System.Drawing.Pen $Sight, 3.5), 15, 10, 34, 34)
    $Tick = New-RoundPen $Sight 3.5
    $G.DrawLine($Tick, 32, 5, 32, 17);  $G.DrawLine($Tick, 32, 37, 32, 49)
    $G.DrawLine($Tick, 10, 27, 22, 27); $G.DrawLine($Tick, 42, 27, 54, 27)
    $G.FillEllipse((New-Brush $Sight), 29.5, 24.5, 5, 5)
}

# A top hat, in a 64x64 cell at its origin: dark grey, lit from the left,
# with a light outline (it is dark on a dark display) and a gold band, the
# captures' gold (a Hat Trick).
function Add-TopHat($G) {
    $Edge = New-RoundPen ([System.Drawing.Color]::FromArgb(255, 215, 215, 225)) 2.5
    $Felt = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.PointF 6, 0), (New-Object System.Drawing.PointF 58, 0),
        ([System.Drawing.Color]::FromArgb(255, 80, 80, 92)), ([System.Drawing.Color]::FromArgb(255, 35, 35, 42))
    $Crown = New-RoundRect 17 11 30 39 4
    $G.FillPath($Felt, $Crown)
    $G.DrawPath($Edge, $Crown)
    $G.FillRectangle((New-Brush $Gold), 18.25, 37, 27.5, 8)
    $G.DrawLine((New-RoundPen ([System.Drawing.Color]::FromArgb(140, 255, 255, 255)) 2.5), 22, 16, 22, 32)
    $Brim = New-RoundRect 6 46 52 10 5
    $G.FillPath($Felt, $Brim)
    $G.DrawPath($Edge, $Brim)
}

# The logo texture: the logo at $Pixels (left), and the vote-off sign at the
# same size (right) - the corners of the display when balancing is off.
function New-LogoPair([int]$Pixels) {
    $Bmp = New-Object System.Drawing.Bitmap ($Pixels * 2), $Pixels, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $G = [System.Drawing.Graphics]::FromImage($Bmp)
    $G.SmoothingMode = 'AntiAlias'
    $G.PixelOffsetMode = 'HighQuality'
    $G.Clear([System.Drawing.Color]::Transparent)
    $One = New-Logo $Pixels
    $G.DrawImage($One, 0, 0, $Pixels, $Pixels)
    $One.Dispose()
    $G.TranslateTransform($Pixels, 0)
    $G.ScaleTransform($Pixels / 64.0, $Pixels / 64.0)
    Add-VoteOff $G
    $G.Dispose()
    $Bmp
}

# The icons in a 256x512 picture (4 to a row), scaled to $Pixels wide.
function New-Icons([int]$Pixels) {
    $Bmp = New-Object System.Drawing.Bitmap $Pixels, ($Pixels * 2), ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $G = [System.Drawing.Graphics]::FromImage($Bmp)
    $G.SmoothingMode = 'AntiAlias'
    $G.PixelOffsetMode = 'HighQuality'
    $G.Clear([System.Drawing.Color]::Transparent)
    $G.ScaleTransform($Pixels / 256.0, $Pixels / 256.0)
    $Base = $G.Save()
    Add-Flag $G $false                                    # 0: yellow
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(64, 0)
    Add-BloodDrop $G                                      # 1: First Blood
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(128, 0)
    Add-Flag $G $true                                     # 2: checkered
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(192, 0)
    Add-Mover $G $Red $false $false                       # 3: the balancer, Red to Blue
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(0, 64)
    Add-Mover $G $Blue $true $false                       # 4: the balancer, Blue to Red
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(64, 64)
    Add-Mover $G $Red $false $true                        # 5: own switch, Red to Blue
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(128, 64)
    Add-Mover $G $Blue $true $true                        # 6: own switch, Blue to Red
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(192, 64)
    Add-Joiner $G $Red $true                              # 7: joined Red
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(0, 128)
    Add-Joiner $G $Blue $true                             # 8: joined Blue
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(64, 128)
    Add-Joiner $G $Red $false                             # 9: left Red
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(128, 128)
    Add-Joiner $G $Blue $false                            # 10: left Blue
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(192, 128)
    Add-VoteOff $G                                       # 11: voted balancing off
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(0, 192)
    Add-Pin $G                                            # 12: pinned
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(64, 192)
    Add-Flame $G                                          # 13: killing spree
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(128, 192)
    Add-Skull $G                                          # 14: multi-kill
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(192, 192)
    Add-Reticle $G                                        # 15: Head Hunter
    $G.Restore($Base); $Base = $G.Save()
    $G.TranslateTransform(0, 256)
    Add-TopHat $G                                         # 16: Hat Trick
    $G.Restore($Base)
    $G.Dispose()
    $Bmp
}

# The dash pattern: 64x8, white where on (no smoothing, so the ends stay
# sharp at the texture's own size; the game filters it when scaled).
function New-Dashes {
    $Bmp = New-Object System.Drawing.Bitmap 64, 8, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    for ($y = 0; $y -lt 8; $y++) {
        if ($y -lt 4) { $On = 38 } else { $On = 21 }
        for ($x = 0; $x -lt 64; $x++) {
            if ($x -lt $On) { $Bmp.SetPixel($x, $y, [System.Drawing.Color]::FromArgb(255, 255, 255, 255)) }
            else            { $Bmp.SetPixel($x, $y, [System.Drawing.Color]::FromArgb(0, 255, 255, 255)) }
        }
    }
    $Bmp
}

# TGA: 32-bit, uncompressed, rows bottom-up (the usual origin)
function Save-Tga($Bmp, [string]$Path) {
    $W = $Bmp.Width; $H = $Bmp.Height
    $Header = New-Object byte[] 18
    $Header[2] = 2                                          # true colour
    $Header[12] = $W % 256; $Header[13] = [Math]::Floor($W / 256)
    $Header[14] = $H % 256; $Header[15] = [Math]::Floor($H / 256)
    $Header[16] = 32; $Header[17] = 8                       # 32 bits, 8 of them alpha
    $Rect = New-Object System.Drawing.Rectangle(0, 0, $W, $H)
    $Data = $Bmp.LockBits($Rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $Row = New-Object byte[] ($W * 4)
    New-Item -ItemType Directory -Force -Path (Split-Path $Path) | Out-Null
    $Out = [System.IO.File]::Create($Path)
    try {
        $Out.Write($Header, 0, 18)
        for ($y = $H - 1; $y -ge 0; $y--) {
            [System.Runtime.InteropServices.Marshal]::Copy([IntPtr]($Data.Scan0.ToInt64() + $y * $Data.Stride), $Row, 0, $Row.Length)
            $Out.Write($Row, 0, $Row.Length)                # already B,G,R,A
        }
    }
    finally { $Out.Close(); $Bmp.UnlockBits($Data) }
}

$OutIcons = Join-Path $Repo "TeamBalanceTeams_V1\Textures\Icons.tga"
$Logo = New-LogoPair $Size
$Icons = New-Icons 256
if ($Preview -ne "") {
    $Big = New-LogoPair 512
    $Big.Save($Preview, [System.Drawing.Imaging.ImageFormat]::Png)
    $Big.Dispose()
    $Big = New-Icons 1024
    $Big.Save(($Preview -replace '\.png$', '-icons.png'), [System.Drawing.Imaging.ImageFormat]::Png)
    $Big.Dispose()
}
$OutDashes = Join-Path $Repo "TeamBalanceTeams_V1\Textures\Dashes.tga"
$Dashes = New-Dashes
Save-Tga $Logo $OutTga
Save-Tga $Icons $OutIcons
Save-Tga $Dashes $OutDashes
$Logo.Dispose(); $Icons.Dispose(); $Dashes.Dispose()
"Logo: $OutTga ($($Size * 2) x $Size)"
"Icons: $OutIcons (256 x 512)"
"Dashes: $OutDashes (64 x 8)"
