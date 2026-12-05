Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'
$theme = Join-Path $PSScriptRoot 'theme'
$png = [Drawing.Imaging.ImageFormat]::Png
$wallpaper = [Drawing.Image]::FromFile((Join-Path $PSScriptRoot '..\tv-wallpapers\dark-09.jpg'))
$background = [Drawing.Bitmap]::new(1280, 720, [Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [Drawing.Graphics]::FromImage($background)
$g.InterpolationMode = 'HighQualityBicubic'
$g.DrawImage($wallpaper, 0, 0, 1280, 720)
$shade = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(116, 5, 9, 20))
$g.FillRectangle($shade, 0, 0, 1280, 720)
$g.Dispose()
$shade.Dispose()
$wallpaper.Dispose()
$background.Save((Join-Path $theme 'night.png'), $png)

$preview = [Drawing.Graphics]::FromImage($background)
$names = 'arc-tv', 'arc-more'
$tints = '#CFF5F2', '#BCD1E7'
for ($i = 0; $i -lt $names.Count; $i++) {
    $icon = [Drawing.Bitmap]::new(96, 84)
    $g = [Drawing.Graphics]::FromImage($icon)
    $g.SmoothingMode = 'AntiAlias'
    $tile = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(218, 14, 23, 39))
    $color = [Drawing.ColorTranslator]::FromHtml($tints[$i])
    $pen = [Drawing.Pen]::new($color, 3.5)
    $pen.StartCap = 'Round'
    $pen.EndCap = 'Round'
    $pen.LineJoin = 'Round'
    $g.FillEllipse($tile, 15, 9, 66, 66)
    switch ($names[$i]) {
        'arc-more' {
            $dot = [Drawing.SolidBrush]::new($color)
            foreach ($x in 37,52) {
                foreach ($y in 31,46) {
                    $g.FillEllipse($dot, $x, $y, 7, 7)
                }
            }
            $dot.Dispose()
        }
        'arc-tv' {
            $g.DrawRectangle($pen, 31, 30, 34, 21)
            $g.DrawLine($pen, 48, 51, 48, 56)
            $g.DrawLine($pen, 41, 56, 55, 56)
        }
    }
    $g.Dispose()
    $tile.Dispose()
    $pen.Dispose()
    $icon.Save((Join-Path $theme "icons/$($names[$i]).png"), $png)
    $preview.DrawImageUnscaled($icon, 592, (271 + 94 * $i))
    $icon.Dispose()
}
$focus = [Drawing.Bitmap]::new(99, 84)
$g = [Drawing.Graphics]::FromImage($focus)
$g.SmoothingMode = 'AntiAlias'
$ring = [Drawing.Pen]::new([Drawing.Color]::FromArgb(238, 161, 231, 226), 2.5)
$g.DrawEllipse($ring, 11, 5, 74, 74)
$g.Dispose()
$ring.Dispose()
$focus.Save((Join-Path $theme 'focus_c.png'), $png)
$preview.DrawImageUnscaled($focus, 592, 271)
$preview.Dispose()
$focus.Dispose()
$background.Save((Join-Path $PSScriptRoot 'preview.png'), $png)
$background.Dispose()
$highlight = [Drawing.Bitmap]::new(16, 12)
$g = [Drawing.Graphics]::FromImage($highlight)
$g.Clear([Drawing.ColorTranslator]::FromHtml('#A1E7E2'))
$g.Dispose()
$highlight.Save((Join-Path $theme 'recovery-focus_c.png'), $png)
$highlight.Dispose()
