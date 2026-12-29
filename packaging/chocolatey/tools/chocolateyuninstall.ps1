$ErrorActionPreference = 'Stop'
$root = Join-Path $env:LOCALAPPDATA 'Programs\zomb'
$app = Join-Path $root 'app'
$bin = Join-Path $root 'bin'
$marker = Join-Path $root '.zomb-chocolatey'
if (!(Test-Path -LiteralPath $marker)) { return }
if (Get-Process | Where-Object { $_.Path -and $_.Path.StartsWith("$app\", [StringComparison]::OrdinalIgnoreCase) }) {
    throw 'Close zomb and its sessions before uninstalling.'
}
$exe = Join-Path $app 'zomb.exe'
if (Test-Path -LiteralPath $exe) {
    $p = Start-Process -FilePath $exe -ArgumentList '--uninstall' -WindowStyle Hidden -Wait -PassThru
    if ($p.ExitCode -ne 0) { throw 'Cannot unregister the Explorer menu.' }
}
$path = [Environment]::GetEnvironmentVariable('Path', 'User')
if ($path -and ($path.Split(';') -contains $bin)) {
    [Environment]::SetEnvironmentVariable('Path', (($path.Split(';') | Where-Object { $_ -ne $bin }) -join ';'), 'User')
}
$shim = Join-Path $bin 'zomb.cmd'
if (Test-Path -LiteralPath $shim) { Remove-Item -LiteralPath $shim }
if (Test-Path -LiteralPath $app) {
    $settings = Join-Path $app 'configs'
    if (Test-Path -LiteralPath $settings) {
        $backup = Join-Path $root ('configs-' + [Guid]::NewGuid().ToString('N'))
        Move-Item -LiteralPath $settings -Destination $backup
        Write-Host "Saved zomb settings in $backup"
    }
    $item = Get-Item -LiteralPath $app
    if ($item.FullName -ne $app -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unexpected application path.' }
    Remove-Item -LiteralPath $app -Recurse -Force
}
