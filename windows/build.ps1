# Builds SARATHI.exe with the compiler that comes with Windows. Nothing to install.
param([string]$out = "$PSScriptRoot\SARATHI.exe")
$ErrorActionPreference = 'Stop'
$net = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319"
$examples = "$PSScriptRoot\..\app\examples.txt"
$wake = Get-ChildItem "$PSScriptRoot\..\wake\*.onnx" | ForEach-Object { "/resource:$($_.FullName),$($_.Name)" }   # the small models that know the name
$refs = 'System.dll','System.Core.dll','System.Drawing.dll','System.Windows.Forms.dll','System.Web.Extensions.dll','System.Management.dll','System.Security.dll','System.Data.dll','System.IO.Compression.dll','System.IO.Compression.FileSystem.dll','Microsoft.CSharp.dll' | ForEach-Object { "/r:$_" }
$refs += 'UIAutomationClient.dll','UIAutomationTypes.dll','WindowsBase.dll' | ForEach-Object { "/r:$net\WPF\$_" }
$refs += "/r:$net\WPF\System.Speech.dll"
$refs += 'System.Runtime.dll','System.Runtime.WindowsRuntime.dll','System.Runtime.InteropServices.WindowsRuntime.dll','System.Threading.Tasks.dll' | ForEach-Object { "/r:$net\$_" }
$refs += 'Foundation','Devices','Graphics','Media','Storage','Globalization' | ForEach-Object { "/r:$env:WINDIR\System32\WinMetadata\Windows.$_.winmd" }   # Windows' own text reader
& "$net\csc.exe" /nologo /codepage:65001 /optimize /platform:x64 /target:winexe "/out:$out" "/resource:$examples,examples.txt" $wake $refs "$PSScriptRoot\src\*.cs"
if ($LASTEXITCODE) { throw 'The build failed.' }
Write-Output "Built $out"
