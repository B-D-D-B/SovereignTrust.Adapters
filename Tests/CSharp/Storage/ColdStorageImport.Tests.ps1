param([Parameter(Mandatory)][string]$FoundationSelectionPacket,[Parameter(Mandatory)][string]$AdapterRepositoryRoot,[Parameter(Mandatory)][string]$OutputRoot,[Parameter(Mandatory)][string]$ExpectedAdapterHash,[string]$OriginalRepositoryRoot)
$ErrorActionPreference='Stop'
$rows=[Collections.Generic.List[object]]::new()
function Need([bool]$value,[string]$message){if(-not$value){throw [InvalidOperationException]::new($message)}}
function Check([string]$id,[scriptblock]$body){&$body|Out-Null;$rows.Add(@{Id=$id;Pass=$true})}
[void][IO.Directory]::CreateDirectory((Join-Path $OutputRoot 'receipts'))
$receipt=Join-Path $OutputRoot 'receipts/cold.json';$failure=$null
try{
 Check 'Cold.no-adapter-or-test-preload' {
  Need (@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-in@('SovereignTrust.Adapters','Storage.Tests')}).Count-eq0) 'Adapter/test assembly was preloaded'
 }
 $packet=[IO.Path]::GetFullPath($FoundationSelectionPacket);$selected=Get-Content -Raw -LiteralPath $packet|ConvertFrom-Json
 . (Join-Path $selected.Foundation.Root 'Bootstrap/STFoundationSelection.ps1')
 $selection=Read-STSelectionPacket $packet ((Get-FileHash -LiteralPath $packet).Hash)
 $env:ST_FOUNDATION_MANIFEST=$selection.Foundation.Manifest;$env:ST_FOUNDATION_SELECTION_PACKET=$packet;$env:ST_FOUNDATION_SELECTION_SHA256=(Get-FileHash -LiteralPath $packet).Hash
 $env:PSModulePath=Get-STSelectedDiscoveryPath $selection
 Import-STSelectedFoundation $selection;Assert-STFoundationSelection $selection -RequireLoaded
 Check 'Cold.real-selected-native-Foundation-only' {
  Need (@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-in@('SovereignTrust.Adapters','Storage.Tests')}).Count-eq0) 'Foundation selection preloaded adapter/test assembly'
  Need ((Get-Command 'SovereignTrust.Foundation\Invoke-MappedAdapter').Module.Path-ceq$selection.Foundation.Manifest.Replace('.psd1','.psm1')) 'Real selected Foundation export required'
 }
 $modules=[ordered]@{}
 foreach($family in @('AzureKeyVault','AzureStorageAccount','LocalFileSystem')){
  $name=if($family-eq'LocalFileSystem'){'SovereignTrust.Adapters.Storage.LocalFileSystem'}else{'Storage_'+$family}
  $manifest=Join-Path $AdapterRepositoryRoot ('Src/Storage/'+$family+'/PowerShell.CSharp/'+$name+'.psd1')
  Import-Module $manifest -ErrorAction Stop;$modules[$family]=Get-Module $name
 }
 $adapterType='SovereignTrust.Adapters.Storage.AzureKeyVaultAdapter' -as[type]
 $firstLib=Join-Path $AdapterRepositoryRoot 'Src/Storage/AzureKeyVault/PowerShell.CSharp/lib/SovereignTrust.Adapters.dll'
 Check 'Cold.actual-modulelocal-native-load-and-single-family' {
  Need ($null-ne$adapterType-and[IO.Path]::GetFullPath($adapterType.Assembly.Location)-ceq[IO.Path]::GetFullPath($firstLib)) 'Native adapter must load through first ordinary module-local helper'
  Need ((Get-FileHash -LiteralPath $firstLib).Hash-ceq$ExpectedAdapterHash) 'Current delivery artifact mismatch'
  Need ([object]::ReferenceEquals([Runtime.Loader.AssemblyLoadContext]::GetLoadContext($adapterType.Assembly),[Runtime.Loader.AssemblyLoadContext]::Default)) 'Default adapter ALC'
  Need (@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-eq'SignalGraph'}).Count-eq1-and@(Get-Module -All SignalGraph).Count-eq0) 'Single native SG family without legacy module'
 }
 Check 'Cold.constructors-and-sameassembly-reimport' {
  foreach($family in @('AzureKeyVault','AzureStorageAccount')){
   $module=$modules[$family];$zero=&$module {if($ExecutionContext.SessionState.Module.Name-eq'Storage_AzureKeyVault'){[Storage_AzureKeyVault]::new()}else{[Storage_AzureStorageAccount]::new()}}
   $value=[pscustomobject]@{Marker='PUBLIC'};$one=&$module {param($v)if($ExecutionContext.SessionState.Module.Name-eq'Storage_AzureKeyVault'){[Storage_AzureKeyVault]::new($v)}else{[Storage_AzureStorageAccount]::new($v)}} $value
   Need ([object]::ReferenceEquals($one.MappedAdapter,$value)-and$zero.Signal-is[SignalGraph.Signal]) '0arg/1object semantics/native Signal'
   Import-Module ([IO.Path]::ChangeExtension($module.Path,'.psd1')) -Force -ErrorAction Stop
   Need ([object]::ReferenceEquals($adapterType.Assembly,('SovereignTrust.Adapters.Storage.AzureStorageAccountAdapter'-as[type]).Assembly)) 'Repeated imports must reuse native assembly'
  }
 }
 Check 'Cold.actual-local-class-through-delivered-facade' {
  $local=&$modules.LocalFileSystem {[Storage_LocalFileSystem]::new()}
  $root=Join-Path $OutputRoot ('fixtures/cold-'+[guid]::NewGuid().ToString('N'));[void][IO.Directory]::CreateDirectory($root)
  [IO.File]::WriteAllText((Join-Path $root 'value.json'),'[1]')
  $read=$local.ReadObjectAsJson($root,'value.json');Need ($read.Success()-and$read.GetResult($true)-is[long]-and$read.GetResult($true)-eq1) 'Delivered native JSON shape'
  [void][IO.Directory]::CreateDirectory((Join-Path $root 'empty'))
  $deleted=$local.DeleteFile($root,'empty');Need ($deleted.Success()-and-not$deleted.HasResult()-and-not[IO.Directory]::Exists((Join-Path $root 'empty'))) 'Delivered native empty-directory method'
 }
 # Test support is deliberately loaded only after ordinary adapter loading above.
 Add-Type -Path (Join-Path $PSScriptRoot 'bin/Release/net10.0/Storage.Tests.dll')
 $runtime=[FixtureRuntime]::new()
 Check 'Cold.actual-default-Foundation-dispatch-return-identity' {
  $registered=$runtime.Conductor.GetFamily('Condenser').RegisterAdapter($runtime.Rest,'DelegateProbeCondenser');Need $registered.Success() 'Probe registration'
  $sentinel=[object]::new();$value=$sentinel;$reply={param($plan)return $value}.GetNewClosure();$runtime.Rest.Reply=$reply-as[Func[object,object]]
  $forward=&$modules.AzureKeyVault {New-NativeStorageInvocation}
  $result=$forward.Invoke('Condenser.DelegateProbe','Get',$runtime.Context,[pscustomobject]@{Config=[pscustomobject]@{}},$runtime.Context)
  Need ($result-is[SignalGraph.Signal]-and$result.Success()-and[object]::ReferenceEquals($result.GetResult($true),$sentinel)) 'Real module-qualified Foundation dispatch and return identity'
  $runtime.AssertContexts()
 }
 Check 'Cold.no-adapter-packet-prerequisite-after-upstream-selection' {
  $env:ST_FOUNDATION_SELECTION_PACKET=$null;$env:ST_FOUNDATION_SELECTION_SHA256=$null;$env:ST_FOUNDATION_MANIFEST=$null
  foreach($module in $modules.Values){Import-Module ([IO.Path]::ChangeExtension($module.Path,'.psd1')) -Force -ErrorAction Stop}
  $again=&(Get-Module Storage_AzureKeyVault) {[Storage_AzureKeyVault]::new()}
  Need ($again.Native.GetType()-eq$adapterType-and$null-eq$env:ST_FOUNDATION_SELECTION_PACKET) 'Adapter import/constructor does not require a packet or fresh assembly'
 }
}catch{$failure=$_.Exception.ToString();$rows.Add(@{Id='Cold.failure';Pass=$false;Error=$failure;Stack=$_.ScriptStackTrace});Write-Output $failure;Write-Output $_.ScriptStackTrace}
$bad=@($rows|Where-Object{-not$_.Pass}).Count
$assemblies=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-in@('SovereignTrust.Adapters','SovereignTrust.Foundation','SignalGraph','Newtonsoft.Json','Storage.Tests')}|ForEach-Object{@{Identity=$_.FullName;Path=$_.Location;Sha256=(Get-FileHash -LiteralPath $_.Location).Hash;ALC=[Runtime.Loader.AssemblyLoadContext]::GetLoadContext($_).Name}})
@{Pass=$rows.Count-$bad;Fail=$bad;Total=$rows.Count;Cases=@($rows);Assemblies=$assemblies;ExpectedAdapter=$ExpectedAdapterHash;Upstream='Explicit existing public native Foundation selection contract; not packet-free upstream production proof';NoAdapterPreload=$true;ProviderCalls=0;NetworkCalls=0}|ConvertTo-Json -Depth 25|Set-Content -LiteralPath $receipt -Encoding utf8NoBOM
Write-Output ('ColdStorage {0}/{1}/{2}'-f($rows.Count-$bad),$bad,$rows.Count)
if($bad){exit 1}
