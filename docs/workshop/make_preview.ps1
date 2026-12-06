# Draws the Workshop preview image (512x512 PNG): the mod's order icon scaled up 2x, with the title and subtitle,
# on a dark background in the colours of the game's UI. System.Drawing only.
# Run from anywhere: pwsh -NoProfile -File docs/workshop/make_preview.ps1
# Input: HoldFire/holdfire_order.png (128x128, opened read-only). Output: docs/workshop/previews/preview.png.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$iconFile = Join-Path $repo 'HoldFire/holdfire_order.png'
$outDir = Join-Path $PSScriptRoot 'previews'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$outFile = Join-Path $outDir 'preview.png'

function New-Color([string]$hex) { [System.Drawing.ColorTranslator]::FromHtml($hex) }
function New-Brush([string]$hex) { New-Object System.Drawing.SolidBrush (New-Color $hex) }

# Read the icon through a read-only stream and copy it, so no lock stays on the mod's file.
$stream = [System.IO.File]::Open($iconFile, 'Open', 'Read', 'ReadWrite')
try {
    $loaded = [System.Drawing.Image]::FromStream($stream)
    $icon = New-Object System.Drawing.Bitmap $loaded
    $loaded.Dispose()
} finally {
    $stream.Dispose()
}

$bmp = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'
$g.TextRenderingHint = 'AntiAliasGridFit'

# Background: dark blue-grey, a little lighter in the middle band, with thin rules above and below the icon.
$rect = New-Object System.Drawing.Rectangle 0, 0, 512, 512
$bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (New-Color '#0d1418'), (New-Color '#18252b'), 90
$g.FillRectangle($bg, $rect)
$g.FillRectangle((New-Brush '#3d5a5c'), 56, 112, 400, 2)
$g.FillRectangle((New-Brush '#3d5a5c'), 56, 398, 400, 2)

# Title and subtitle, centered.
$center = New-Object System.Drawing.StringFormat
$center.Alignment = 'Center'
$titleFont = New-Object System.Drawing.Font 'Segoe UI', 64, ([System.Drawing.FontStyle]::Bold), 'Pixel'
$subFont = New-Object System.Drawing.Font 'Segoe UI', 36, ([System.Drawing.FontStyle]::Regular), 'Pixel'
$g.DrawString('HOLD FIRE', $titleFont, (New-Brush '#e6dfcc'), (New-Object System.Drawing.RectangleF 0, 18, 512, 90), $center)
$g.DrawString('Turret Orders', $subFont, (New-Brush '#8fc2b0'), (New-Object System.Drawing.RectangleF 0, 414, 512, 56), $center)

# The icon at exactly 2x (256x256), centered between the rules. Half-pixel offset and mirrored edges keep the
# border from bleeding.
$g.InterpolationMode = 'HighQualityBicubic'
$g.PixelOffsetMode = 'HighQuality'
$wrap = New-Object System.Drawing.Imaging.ImageAttributes
$wrap.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)
$dest = New-Object System.Drawing.Rectangle 128, 128, 256, 256
$g.DrawImage($icon, $dest, 0, 0, $icon.Width, $icon.Height, [System.Drawing.GraphicsUnit]::Pixel, $wrap)

$bmp.Save($outFile, [System.Drawing.Imaging.ImageFormat]::Png)
$wrap.Dispose()
$g.Dispose()
$bmp.Dispose()
$icon.Dispose()
Write-Output "wrote $outFile"
