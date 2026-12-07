# Renders shaped Arabic text (GDI+ handles joining + RTL) as white masks: fill and outline.
param([string]$TextFile,[string]$Font,[float]$Size,[int]$W,[int]$H,[float]$Stroke,[float]$Skew,[string]$Out,[string]$Align="center")
Add-Type -AssemblyName System.Drawing
$Text = (Get-Content -Raw -Encoding UTF8 $TextFile).Trim()
$pfc = New-Object System.Drawing.Text.PrivateFontCollection
$pfc.AddFontFile($Font)
$fam = $pfc.Families[0]
$fmt = New-Object System.Drawing.StringFormat
$fmt.FormatFlags = [System.Drawing.StringFormatFlags]::DirectionRightToLeft
$path = New-Object System.Drawing.Drawing2D.GraphicsPath
$path.AddString($Text, $fam, 0, $Size, (New-Object System.Drawing.PointF 0,0), $fmt)
$m = New-Object System.Drawing.Drawing2D.Matrix 1,0,(-$Skew),1,0,0
$path.Transform($m)
$b = $path.GetBounds()
$scale = [Math]::Min(1.0, [Math]::Min(($W - 2*$Stroke - 40) / $b.Width, ($H - 2*$Stroke - 30) / $b.Height))
$m2 = New-Object System.Drawing.Drawing2D.Matrix
$m2.Scale($scale, $scale)
$path.Transform($m2)
$b = $path.GetBounds()
if ($Align -eq "left") { $dx = 20 + $Stroke - $b.X } else { $dx = ($W - $b.Width)/2 - $b.X }
$dy = ($H - $b.Height)/2 - $b.Y
$m3 = New-Object System.Drawing.Drawing2D.Matrix
$m3.Translate($dx, $dy)
$path.Transform($m3)
foreach ($kind in "fill","stroke") {
  $bmp = New-Object System.Drawing.Bitmap $W,$H,([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.Clear([System.Drawing.Color]::Transparent)
  if ($kind -eq "fill") { $g.FillPath([System.Drawing.Brushes]::White, $path) }
  else { $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), $Stroke; $pen.LineJoin = "Round"; $g.DrawPath($pen, $path) }
  $bmp.Save("$Out-$kind.png", [System.Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $bmp.Dispose()
}
"scale=$scale"
