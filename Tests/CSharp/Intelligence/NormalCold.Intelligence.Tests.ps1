param([string]$Mode,[string]$RepositoryRoot,[string]$SelectionPacket,[string]$OutputRoot)
$ErrorActionPreference='Stop';[void][IO.Directory]::CreateDirectory($OutputRoot)
$checks=[Collections.Generic.List[object]]::new()
function Check($id,[scriptblock]$body){try{& $body;$checks.Add(@{Id=$id;Pass=$true})}catch{$checks.Add(@{Id=$id;Pass=$false;Error=$_.Exception.ToString()})};$checks|ConvertTo-Json -Depth 10|Set-Content -LiteralPath "$OutputRoot/checks.json"}
function Need([bool]$condition,[string]$message){if(!$condition){throw $message}}
$s=Get-Content -LiteralPath $SelectionPacket -Raw|ConvertFrom-Json -Depth 100
Check 'NoAdapterOrTestPreload' {Need (-not ('SovereignTrust.Adapters.Intelligence.OpenAIAdapter'-as[type])) 'Adapter preloaded';Need (-not ('IntelligenceFixtures.Cases'-as[type])) 'Test assembly preloaded'}
. (Join-Path $s.Foundation.Root 'Bootstrap/STFoundationSelection.ps1')
$selection=Read-STSelectionPacket $SelectionPacket ((Get-FileHash -LiteralPath $SelectionPacket).Hash)
$env:ST_FOUNDATION_MANIFEST=$selection.Foundation.Manifest;$env:ST_FOUNDATION_SELECTION_PACKET=$SelectionPacket;$env:ST_FOUNDATION_SELECTION_SHA256=(Get-FileHash -LiteralPath $SelectionPacket).Hash;$env:PSModulePath=Get-STSelectedDiscoveryPath $selection
Import-STSelectedFoundation $selection
Assert-STFoundationSelection $selection -RequireLoaded
$intelligence=@($s.AdapterModules|Where-Object {$_.Kind -eq 'Intelligence'})
$old=@($s.AdapterModules|Where-Object {$_.Kind -ne 'Intelligence'})
$order=if($Mode -eq 'ColdProviderFirst'){@($old)+@($intelligence)}else{@($intelligence)+@($old)}
foreach($entry in $order){Check "Import.$($entry.Kind).$($entry.Provider)" {Import-Module -Name (Join-Path $entry.Root $entry.EntryPoints[0]) -Global -ErrorAction Stop}}
foreach($entry in $intelligence){Check "PublicConstructors.$($entry.Provider)" {
 $manifest=Join-Path $entry.Root $entry.EntryPoints[0];$data=Import-PowerShellDataFile -LiteralPath $manifest;$path=Join-Path $entry.Root $data.RootModule
 $m=@(Get-Module -All|Where-Object {$_.Path -and [IO.Path]::GetFullPath($_.Path) -ieq [IO.Path]::GetFullPath($path)})
 Need ($m.Count -eq 1) 'One actual RootModule'
 $objects=@(& $m[0] {param($name)$t=([Management.Automation.PSTypeName]$name).Type;[Activator]::CreateInstance($t);[Activator]::CreateInstance($t,[object[]]@([pscustomobject]@{Marker='owned'}))} "Intelligence_$($entry.Provider)")
 Need ($objects.Count -eq 2) '0arg and1object constructors'
 foreach($o in $objects){Need ($null -ne $o.Native) 'Native constructor';$configuration=@{};$signal=$o.Construct($configuration);if($entry.Provider -eq 'CodexCLI'){Need ($signal -is [SignalGraph.Signal] -and !$signal.Failure() -and $signal.HasResult() -and [object]::ReferenceEquals($signal.GetResult(),$o) -and [object]::ReferenceEquals($o.Native.Configuration,$configuration)) 'Codex Construct retains live configuration and facade identity; Send validates prerequisites'}else{Need ($signal -is [SignalGraph.Signal] -and $signal.Failure()) 'Invalid configuration must Critical'};Need ([object]::ReferenceEquals($o.Signal,$o.Native.Signal)) 'Signal state identity'}
 $before=$objects[0].Native.GetType().Assembly;Import-Module -Name $manifest -Global -Force -ErrorAction Stop
 Need ([object]::ReferenceEquals($before,('SovereignTrust.Adapters.Intelligence.OpenAIAdapter'-as[type]).Assembly)) 'Repeated same-assembly import'
 $text=Get-Content -LiteralPath $path -Raw;Need ($text.Contains('SovereignTrust.Foundation\Invoke-CondenserAdapter')) 'Public default condenser forwarding';if($entry.Provider -ne 'CodexCLI'){Need ($text.Contains('SovereignTrust.Foundation\Invoke-MappedAdapter')) 'Public mapped forwarding'}
}}
Check 'SingleFamilyAndCurrentAssets' {
 foreach($name in 'SovereignTrust.Adapters','SovereignTrust.Foundation','SignalGraph'){$a=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object {$_.GetName().Name -eq $name});Need ($a.Count -eq 1) "One $name";Need ([Runtime.Loader.AssemblyLoadContext]::GetLoadContext($a[0]) -eq [Runtime.Loader.AssemblyLoadContext]::Default) 'DefaultALC'}
 $assembly=('SovereignTrust.Adapters.Intelligence.OpenAIAdapter'-as[type]).Assembly;$sha=(Get-FileHash -LiteralPath $assembly.Location).Hash
 foreach($e in $s.AdapterModules){Need ((Get-FileHash -LiteralPath (Join-Path $e.Root 'lib/SovereignTrust.Adapters.dll')).Hash -ceq $sha) 'All11 assets same current DLL'}
 Need ((Get-FileHash -LiteralPath ('SignalGraph.Signal'-as[type]).Assembly.Location).Hash -ceq $s.SignalGraph.Assembly.Sha256) 'Selected SG exact'
}
Check 'OldStorageVirtualPathABI' {Need ([SovereignTrust.Adapters.Storage.LocalFileSystemAdapter]::GetVirtualFilePath('/owned/','tiny.json') -ceq 'owned/tiny.json') 'Unchanged old Storage pure ABI'}
Check 'DefaultHttpConstructionNoSend' {$http=[SovereignTrust.Adapters.Intelligence.IntelligenceHttpTransport]::new();Need ($null -ne $http) 'Default transport construction';$r=[SovereignTrust.Adapters.Intelligence.IntelligenceHttpRequest]::new();Need ($r.MaximumRetryCount -eq 0 -and $r.MaximumRedirection -eq 0 -and $r.ConnectionTimeoutSeconds -eq 30) 'Declared default policy'}
$origins=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object {$_.GetName().Name -in @('SovereignTrust.Adapters','SovereignTrust.Foundation','SignalGraph','JsonSchema.Net','JsonPointer.Net','Json.More')}|ForEach-Object {@{Identity=$_.FullName;Path=$_.Location;Sha256=(Get-FileHash -LiteralPath $_.Location).Hash;ALC=[Runtime.Loader.AssemblyLoadContext]::GetLoadContext($_).Name}})
$bad=@($checks|Where-Object {!$_.Pass}).Count
@{Mode=$Mode;Pass=$checks.Count-$bad;Fail=$bad;Total=$checks.Count;Checks=$checks;Origins=$origins;ProviderCalls=0;DefaultCallbackProof='Source-qualified module forwarding and constructors only; no actual provider dispatch'}|ConvertTo-Json -Depth 15|Set-Content -LiteralPath "$OutputRoot/result.json"
exit ([int]($bad -gt 0))