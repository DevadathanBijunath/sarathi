# Builds and installs SARATHI for you only. No administrator rights needed. Run it again to update.
$ErrorActionPreference = 'Stop'
$dir = "$env:LOCALAPPDATA\Programs\Sarathi"; $exe = "$dir\SARATHI.exe"
New-Item -ItemType Directory -Force $dir | Out-Null
& "$PSScriptRoot\build.ps1" -out "$dir\SARATHI.new.exe"
Get-Process SARATHI -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | ForEach-Object { $_.Kill(); $_.WaitForExit() }
Move-Item -Force "$dir\SARATHI.new.exe" $exe
$s = (New-Object -ComObject WScript.Shell).CreateShortcut("$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Sarathi.lnk")
$s.TargetPath = $exe; $s.WorkingDirectory = $dir; $s.Save()
Start-Process $exe
Write-Output "Done. Look for the genie at the bottom of the screen, or press Ctrl+Alt+C."
