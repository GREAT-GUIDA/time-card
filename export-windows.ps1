param(
    [string]$Godot = 'E:/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe',
    [switch]$UseUPX
)
$ErrorActionPreference = 'Stop'
$build = Join-Path $PSScriptRoot 'build'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$release = New-Item -ItemType Directory (Join-Path $build "history/$stamp")
$exe = Join-Path $release.FullName 'TimeCard.exe'
# Import in isolation so exporting with another Godot version leaves the editor cache intact.
$tempRoot = (Get-Item -LiteralPath $env:TEMP).FullName
$stageName = "TimeCardBuild-" + [guid]::NewGuid()
$stage = (New-Item -ItemType Directory -Path (Join-Path $tempRoot $stageName)).FullName
try {
    $skip = @('build','.godot','.git','downloads','verification')
    Get-ChildItem -LiteralPath $PSScriptRoot -Force |
        Where-Object { $_.Name -notin $skip } |
        Copy-Item -Destination $stage -Recurse
    # Use the slim template only with the editor version it was built for.
    $version = (Get-Item -LiteralPath $Godot).VersionInfo.FileVersion
    $template = Join-Path $build "templates/$version/windows_release_x86_64.exe"
    $upx = Join-Path $build 'tools/upx/upx.exe'
    $compact = $UseUPX -and (Test-Path -LiteralPath $template) -and (Test-Path -LiteralPath $upx)
    if (Test-Path -LiteralPath $template) {
        $preset = Join-Path $stage 'export_presets.cfg'
        $settings = [IO.File]::ReadAllText($preset).Replace('custom_template/release=""',
            ('custom_template/release="{0}"' -f $template.Replace('\','/')))
        if ($compact) {
            $settings = $settings.Replace('binary_format/embed_pck=true','binary_format/embed_pck=false')
        }
        [IO.File]::WriteAllText($preset, $settings)
    }
    & $Godot --headless --path $stage --import | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'Godot import failed' }
    $output = if ($compact) { Join-Path $stage '.godot/TimeCard.exe' } else { $exe }
    & $Godot --headless --path $stage --export-release 'Windows Desktop' $output | Out-Host
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $output)) { throw 'Godot export failed' }
    if ($compact) {
        $pack = Get-Item -LiteralPath ([IO.Path]::ChangeExtension($output,'pck'))
        $packed = Join-Path $stage '.godot/compact.exe'
        & $upx --best --lzma --no-progress -o $packed $output | Out-Host
        if ($LASTEXITCODE -ne 0) { throw 'Executable compression failed' }
        # Godot locates the appended resource pack using its length and GDPC footer.
        $writer = [IO.BinaryWriter]::new([IO.File]::Open($packed,[IO.FileMode]::Append))
        try {
            while ($writer.BaseStream.Position % 8) { $writer.Write([byte]0) }
            $source = $pack.OpenRead()
            try { $source.CopyTo($writer.BaseStream) } finally { $source.Dispose() }
            $writer.Write([int64]$pack.Length)
            $writer.Write([Text.Encoding]::ASCII.GetBytes('GDPC'))
        } finally { $writer.Dispose() }
        Move-Item -LiteralPath $packed -Destination $exe
    }
} finally {
    $actual = (Resolve-Path -LiteralPath $stage).Path
    if ((Split-Path $actual -Parent) -eq $tempRoot -and (Split-Path $actual -Leaf) -eq $stageName) {
        Remove-Item -LiteralPath $actual -Recurse -Force
    }
}
Copy-Item $exe (Join-Path $build 'TimeCard.exe') -Force
Compress-Archive -LiteralPath $exe -DestinationPath (Join-Path $build 'TimeCard.zip') -CompressionLevel Optimal -Force
Write-Output $exe
