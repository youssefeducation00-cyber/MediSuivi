Add-Type -AssemblyName System.Drawing
$reviewDirectory = Join-Path (Get-Location) 'build/figma-review'
foreach ($reviewLanguage in @('fr', 'ar')) {
    $reviewFiles = @(Get-ChildItem -LiteralPath $reviewDirectory -Filter "$reviewLanguage*.png" | Sort-Object Name)
    for ($reviewOffset = 0; $reviewOffset -lt $reviewFiles.Count; $reviewOffset += 15) {
        $reviewPage = [Drawing.Bitmap]::new(780, 2620)
        $reviewGraphics = [Drawing.Graphics]::FromImage($reviewPage)
        $reviewGraphics.Clear([Drawing.Color]::White)
        $reviewFont = [Drawing.Font]::new('Arial', 9)
        for ($reviewIndex = 0; $reviewIndex -lt 15 -and ($reviewOffset + $reviewIndex) -lt $reviewFiles.Count; $reviewIndex++) {
            $reviewFile = $reviewFiles[$reviewOffset + $reviewIndex]
            $reviewImage = [Drawing.Image]::FromFile($reviewFile.FullName)
            $reviewX = ($reviewIndex % 3) * 260
            $reviewY = [Math]::Floor($reviewIndex / 3) * 524
            $reviewGraphics.DrawString($reviewFile.BaseName, $reviewFont, [Drawing.Brushes]::Black, $reviewX, $reviewY)
            $reviewGraphics.DrawImage($reviewImage, [Drawing.Rectangle]::new($reviewX, $reviewY + 18, 234, 506))
            $reviewImage.Dispose()
        }
        $reviewNumber = [int]($reviewOffset / 15) + 1
        $reviewPage.Save((Join-Path $reviewDirectory "contact-$reviewLanguage-$reviewNumber.png"), [Drawing.Imaging.ImageFormat]::Png)
        $reviewFont.Dispose()
        $reviewGraphics.Dispose()
        $reviewPage.Dispose()
    }
}
