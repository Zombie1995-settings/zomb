$ErrorActionPreference = 'Stop'
if ((Get-OSArchitectureWidth) -ne 64 -or $env:PROCESSOR_ARCHITECTURE -eq 'ARM64') {
    throw 'zomb requires Windows x64.'
}
$root = Join-Path $env:LOCALAPPDATA 'Programs\zomb'
$app = Join-Path $root 'app'
$bin = Join-Path $root 'bin'
$marker = Join-Path $root '.zomb-chocolatey'
if ((Test-Path -LiteralPath $root) -and !(Test-Path -LiteralPath $marker)) {
    throw "Another installation uses $root. Move it before installing zomb."
}
if (Get-Process | Where-Object { $_.Path -and $_.Path.StartsWith("$app\", [StringComparison]::OrdinalIgnoreCase) }) {
    throw 'Close zomb and its sessions before upgrading.'
}
New-Item -ItemType Directory -Path $bin -Force | Out-Null
Set-Content -LiteralPath $marker -Value 'zomb' -Encoding ASCII
$stage = Join-Path $root ([Guid]::NewGuid().ToString('N'))
$packageArgs = @{
    packageName = $env:ChocolateyPackageName
    unzipLocation = $stage
    url64bit = 'https://github.com/Zombie1995-settings/zomb/releases/download/v0.1.0/zomb-0.1.0-windows-x64.zip'
    checksum64 = '08C0CAF00CF36B269FFEFC75E745387FE897F93CC68A24F57829CBC31D21D519'
    checksumType64 = 'sha256'
    disableLogging = $true
}
Install-ChocolateyZipPackage @packageArgs
if (!(Test-Path -LiteralPath (Join-Path $stage 'zomb.exe'))) { throw 'Invalid zomb archive.' }
$previous = Join-Path $root ('previous-' + [Guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $app) {
    $oldConfig = Join-Path $app 'configs'
    if (Test-Path -LiteralPath $oldConfig) {
        Copy-Item -LiteralPath $oldConfig -Destination $stage -Recurse -Force
    }
    Move-Item -LiteralPath $app -Destination $previous
}
try {
    Move-Item -LiteralPath $stage -Destination $app
    $exe = Join-Path $app 'zomb.exe'
    $p = Start-Process -FilePath $exe -ArgumentList '--install' -WindowStyle Hidden -Wait -PassThru
    if ($p.ExitCode -ne 0) { throw 'Cannot register the Explorer menu.' }
    Set-Content -LiteralPath (Join-Path $bin 'zomb.cmd') -Value '@start "" "%~dp0..\app\zomb.exe" %*' -Encoding ASCII
    Install-ChocolateyPath -PathToInstall $bin -PathType User
} catch {
    if (Test-Path -LiteralPath $app) { Move-Item -LiteralPath $app -Destination $stage }
    if (Test-Path -LiteralPath $previous) { Move-Item -LiteralPath $previous -Destination $app }
    throw
}
