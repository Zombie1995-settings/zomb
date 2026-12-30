function Set-ZombExplorerMenu {
    param([string]$Exe, [switch]$Uninstall)

    # Use the same commands as src/explorer.rs. Do not start the GUI during setup.
    $user = [Microsoft.Win32.Registry]::CurrentUser
    $icon = Join-Path (Split-Path -Parent $Exe) 'alacritty.exe'
    foreach ($folder in 'Directory', 'Directory\Background') {
        $arg = if ($folder -eq 'Directory') { '%1' } else { '%V' }
        $path = "Software\Classes\$folder\shell\OpenInZomb"
        $command = '"{0}" --open "{1}\."' -f $Exe, $arg
        try {
            if ($Uninstall) {
                $sub = $user.OpenSubKey("$path\command")
                if ($null -eq $sub) { continue }
                try { $current = $sub.GetValue('') } finally { $sub.Dispose() }
                # Keep the menu if another installation owns it.
                if ($current -ceq $command) { $user.DeleteSubKeyTree($path, $false) }
                continue
            }
            $key = $user.CreateSubKey($path)
            try {
                $key.SetValue('', '&zomb')
                $key.SetValue('Icon', ('"{0}",0' -f $icon))
                $sub = $key.CreateSubKey('command')
                try { $sub.SetValue('', $command) } finally { $sub.Dispose() }
            } finally { $key.Dispose() }
        } catch {
            throw "Cannot update Explorer menu at HKCU\$path. $($_.Exception.Message)"
        }
    }
}
