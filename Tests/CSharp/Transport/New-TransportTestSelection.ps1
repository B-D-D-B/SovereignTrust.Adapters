param([Parameter(Mandatory)][string]$AdapterRepositoryRoot,[Parameter(Mandatory)][string]$OutputPath)
$ErrorActionPreference='Stop';$repo=[IO.Path]::GetFullPath($AdapterRepositoryRoot)
$s=Get-Content -LiteralPath "$PSScriptRoot/FoundationSelection.template.json" -Raw|ConvertFrom-Json -Depth 100
$s.Foundation.Root=[IO.Path]::GetFullPath((Join-Path $repo 'Dependencies/AdapterLayout/Foundation.Selected/3.0.1-idict.1/PowerShell.CSharp'))
$s.Foundation.Manifest=[IO.Path]::GetFullPath((Join-Path $s.Foundation.Root 'SovereignTrust.Foundation.psd1'))
$s.Foundation.NativeCore.Path=[IO.Path]::GetFullPath((Join-Path $repo 'Dependencies/AdapterLayout/Foundation.Native/SovereignTrust.Foundation.dll'))
$s.SignalGraph.Assembly.Path=[IO.Path]::GetFullPath((Join-Path $repo 'Dependencies/AdapterLayout/SignalGraph/3.0.1-idict.1/SignalGraph.dll'))
foreach($d in $s.SignalGraph.Dependencies){$name=([Reflection.AssemblyName]::new($d.Identity)).Name;if($name-notin@('Newtonsoft.Json','Microsoft.Extensions.Logging.Abstractions')){throw 'Unknown inherited dependency'};if($name-eq'Newtonsoft.Json'){$d.Path=[IO.Path]::GetFullPath((Join-Path $PSHOME 'Newtonsoft.Json.dll'))}else{$d.Path=[IO.Path]::GetFullPath((Join-Path $repo ('Dependencies/AdapterLayout/Foundation.Native/'+$name+'.dll')))}}
$dest=[IO.Path]::GetFullPath($OutputPath);$bytes=[Text.UTF8Encoding]::new($false).GetBytes(($s|ConvertTo-Json -Depth 100))
$stream=[IO.File]::Open($dest,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
Write-Output $dest