$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$projectRoot = Split-Path $PSScriptRoot -Parent
$galleryRoot = Join-Path $projectRoot 'build/design-review/gallery'
$previewRoot = Join-Path $projectRoot 'docs/previews'
$null = New-Item -ItemType Directory -Path $previewRoot -Force
$canvas = New-Object System.Drawing.Bitmap 1640,1080
$graphics = [System.Drawing.Graphics]::FromImage($canvas)
$graphics.SmoothingMode = 'AntiAlias'
$graphics.InterpolationMode = 'HighQualityBicubic'
$graphics.Clear([System.Drawing.ColorTranslator]::FromHtml('#153A49'))
$white = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White)
$mint = New-Object System.Drawing.SolidBrush ([System.Drawing.ColorTranslator]::FromHtml('#BFEADC'))
$titleFont = New-Object System.Drawing.Font 'Segoe UI',32,([System.Drawing.FontStyle]::Bold)
$labelFont = New-Object System.Drawing.Font 'Segoe UI',15,([System.Drawing.FontStyle]::Regular)
$graphics.DrawString('MediSuivi', $titleFont, $white, 48,24)
$graphics.DrawString('Nouvelle experience visuelle | FR / AR', $labelFont, $mint, 50,85)
$screens = @(
    @('mobile_fr__role.png', 'Bienvenue'),
    @('mobile_fr__patient_home.png', 'Votre quotidien'),
    @('mobile_ar__patient_home.png', 'Version arabe'),
    @('mobile_fr__patient_treatments.png', 'Vos traitements')
)
for ($index = 0; $index -lt $screens.Count; $index++) {
    $left = 48 + $index * 396
    $graphics.DrawString($screens[$index][1], $labelFont, $white, $left,143)
    $screen = [System.Drawing.Image]::FromFile((Join-Path $galleryRoot $screens[$index][0]))
    try { $graphics.DrawImage($screen, $left,186,356,771) } finally { $screen.Dispose() }
}
$graphics.DrawString('Captures de l application | Donnees fictives de demonstration', $labelFont, $mint,48,1004)
$canvas.Save((Join-Path $previewRoot 'medisuivi-redesign.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$graphics.Dispose()
$canvas.Dispose()
$titleFont.Dispose()
$labelFont.Dispose()
$white.Dispose()
$mint.Dispose()
Copy-Item -LiteralPath (Join-Path $galleryRoot 'desktop_fr__patient_home.png') -Destination (Join-Path $previewRoot 'medisuivi-desktop.png')
