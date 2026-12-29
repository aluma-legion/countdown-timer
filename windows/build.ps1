# Builds "windows\build\Countdown Timer.exe" with the C# compiler that ships with Windows 10 and 11.
$ErrorActionPreference = 'Stop'
$build = Join-Path $PSScriptRoot 'build'
$exe = Join-Path $build 'Countdown Timer.exe'
$framework = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
New-Item -ItemType Directory -Force $build | Out-Null

# An .ico is a small directory followed by one PNG per size.
Add-Type -AssemblyName System.Drawing
$source = [Drawing.Image]::FromFile((Join-Path $PSScriptRoot '..\icon.png'))
$sizes = 16, 24, 32, 48, 256
$images = foreach ($size in $sizes) {
    $bitmap = New-Object Drawing.Bitmap $size, $size
    $graphics = [Drawing.Graphics]::FromImage($bitmap)
    $graphics.InterpolationMode = 'HighQualityBicubic'
    $graphics.PixelOffsetMode = 'HighQuality'
    $graphics.DrawImage($source, 0, 0, $size, $size)
    $png = New-Object IO.MemoryStream
    $bitmap.Save($png, [Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose(); $bitmap.Dispose()
    , $png.ToArray()
}
$source.Dispose()
$ico = New-Object IO.MemoryStream
$writer = New-Object IO.BinaryWriter $ico
foreach ($n in 0, 1, $sizes.Count) { $writer.Write([uint16]$n) }
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $side = [byte]($sizes[$i] % 256)     # 0 stands for 256
    $writer.Write([byte[]]($side, $side, 0, 0))
    $writer.Write([uint16]1); $writer.Write([uint16]32)
    $writer.Write([uint32]$images[$i].Length); $writer.Write([uint32]$offset)
    $offset += $images[$i].Length
}
foreach ($image in $images) { $writer.Write([byte[]]$image) }
[IO.File]::WriteAllBytes((Join-Path $build 'icon.ico'), $ico.ToArray())

$references = 'WPF\PresentationFramework', 'WPF\PresentationCore', 'WPF\WindowsBase', 'WPF\UIAutomationProvider',
              'WPF\UIAutomationTypes', 'System.Xaml', 'System.Windows.Forms' | ForEach-Object { "/reference:$framework\$_.dll" }
& "$framework\csc.exe" /nologo /target:winexe /optimize /codepage:65001 "/out:$exe" $references `
    "/win32icon:$build\icon.ico" "/win32manifest:$PSScriptRoot\app.manifest" `
    "/resource:$PSScriptRoot\widget.xaml,widget.xaml" "$PSScriptRoot\main.cs"
if ($LASTEXITCODE) { throw 'Build failed. If the widget is running, quit it first.' }
Remove-Item (Join-Path $build 'icon.ico')
Write-Output "Built $exe"
