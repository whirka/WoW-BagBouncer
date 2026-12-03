<#
.SYNOPSIS
  Draws the project logo: a loot bag with gold spilling from it, guarded by a
  shield with a check mark (loot kept safe).

.EXAMPLE
  .\scripts\make-icon.ps1             # media\icon-400.png
  .\scripts\make-icon.ps1 -Size 1024  # media\icon-1024.png
#>
param([int]$Size = 400)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root "media\icon-$Size.png"
New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null

$s = $Size / 400.0 # everything below is laid out on a 400 px canvas
function P([double]$v) { [float]($v * $s) }
function Color([int]$a, [int]$r, [int]$g, [int]$b) { [Drawing.Color]::FromArgb($a, $r, $g, $b) }
function Pt([double]$x, [double]$y) { New-Object Drawing.PointF (P $x), (P $y) }

$bmp = New-Object Drawing.Bitmap $Size, $Size
$g = [Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.Clear([Drawing.Color]::Transparent)

# Background: a dark disc, lighter in the middle
$disc = New-Object Drawing.Drawing2D.GraphicsPath
$disc.AddEllipse((P 8), (P 8), (P 384), (P 384))
$bg = New-Object Drawing.Drawing2D.PathGradientBrush $disc
$bg.CenterColor = Color 255 46 40 54
$bg.SurroundColors = @(Color 255 14 12 18)
$g.FillPath($bg, $disc)

# Metal rim: dark edge, bronze band, light bevel
$g.DrawEllipse((New-Object Drawing.Pen (Color 255 8 6 4), (P 10)), (P 13), (P 13), (P 374), (P 374))
$g.DrawEllipse((New-Object Drawing.Pen (Color 255 150 122 74), (P 8)), (P 18), (P 18), (P 364), (P 364))
$g.DrawEllipse((New-Object Drawing.Pen (Color 200 222 196 140), (P 2)), (P 23), (P 23), (P 354), (P 354))

# Warm glow behind the bag
$glowPath = New-Object Drawing.Drawing2D.GraphicsPath
$glowPath.AddEllipse((P 70), (P 80), (P 240), (P 240))
$glow = New-Object Drawing.Drawing2D.PathGradientBrush $glowPath
$glow.CenterColor = Color 120 255 190 80
$glow.SurroundColors = @(Color 0 255 160 40)
$g.FillPath($glow, $glowPath)

# The bag: a round leather body, a gathered neck and a flared top
$body = New-Object Drawing.Drawing2D.GraphicsPath
$body.AddBezier((Pt 150 150), (Pt 70 190), (Pt 80 315), (Pt 185 318))
$body.AddBezier((Pt 185 318), (Pt 290 320), (Pt 300 190), (Pt 220 150))
$body.CloseFigure()
$bodyRect = New-Object Drawing.RectangleF (P 80), (P 150), (P 220), (P 170)
$leather = New-Object Drawing.Drawing2D.LinearGradientBrush $bodyRect, (Color 255 168 110 58), (Color 255 82 48 22), 70
$g.FillPath($leather, $body)
$g.DrawPath((New-Object Drawing.Pen (Color 255 46 26 10), (P 5)), $body)
# A highlight on the leather
$shine = New-Object Drawing.Drawing2D.GraphicsPath
$shine.AddBezier((Pt 120 205), (Pt 108 240), (Pt 118 275), (Pt 140 292))
$g.DrawPath((New-Object Drawing.Pen (Color 110 255 220 170), (P 7)), $shine)

$top = New-Object Drawing.Drawing2D.GraphicsPath
$top.AddPolygon(@((Pt 140 112), (Pt 230 112), (Pt 214 150), (Pt 156 150)))
$topRect = New-Object Drawing.RectangleF (P 140), (P 108), (P 90), (P 44)
$g.FillPath((New-Object Drawing.Drawing2D.LinearGradientBrush $topRect, (Color 255 150 98 50), (Color 255 96 58 26), 90), $top)
$g.DrawPath((New-Object Drawing.Pen (Color 255 46 26 10), (P 4)), $top)

# The tie: a gold cord round the neck
$cord = New-Object Drawing.Pen (Color 255 236 190 80), (P 9)
$cord.StartCap = [Drawing.Drawing2D.LineCap]::Round
$cord.EndCap = [Drawing.Drawing2D.LineCap]::Round
$g.DrawLine($cord, (P 150), (P 152), (P 222), (P 152))

# Gold coins spilling out of the top
function Coin([double]$x, [double]$y, [double]$r) {
    $rect = New-Object Drawing.RectangleF (P ($x - $r)), (P ($y - $r * 0.8)), (P ($r * 2)), (P ($r * 1.6))
    $fill = New-Object Drawing.Drawing2D.LinearGradientBrush $rect, (Color 255 255 232 130), (Color 255 206 140 30), 90
    $g.FillEllipse($fill, $rect)
    $g.DrawEllipse((New-Object Drawing.Pen (Color 255 120 78 14), (P 3)), $rect)
}
Coin 168 104 20
Coin 204 96 18
Coin 186 82 16

# The shield, lower right: guarded loot
$shield = New-Object Drawing.Drawing2D.GraphicsPath
$shield.AddLine((Pt 248 220), (Pt 318 220))
$shield.AddBezier((Pt 318 220), (Pt 322 290), (Pt 300 318), (Pt 283 336))
$shield.AddBezier((Pt 283 336), (Pt 266 318), (Pt 244 290), (Pt 248 220))
$shield.CloseFigure()
$shieldRect = New-Object Drawing.RectangleF (P 244), (P 218), (P 78), (P 120)
$g.FillPath((New-Object Drawing.Drawing2D.LinearGradientBrush $shieldRect, (Color 255 72 170 96), (Color 255 24 92 48), 90), $shield)
$g.DrawPath((New-Object Drawing.Pen (Color 255 12 30 16), (P 8)), $shield)
$g.DrawPath((New-Object Drawing.Pen (Color 255 222 196 140), (P 4)), $shield)

# The check mark on the shield
$check = New-Object Drawing.Pen (Color 255 250 250 240), (P 11)
$check.StartCap = [Drawing.Drawing2D.LineCap]::Round
$check.EndCap = [Drawing.Drawing2D.LineCap]::Round
$check.LineJoin = [Drawing.Drawing2D.LineJoin]::Round
$g.DrawLines($check, @((Pt 264 274), (Pt 279 292), (Pt 303 252)))

$g.Dispose()
$bmp.Save($out, [Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Host "Saved $out"
