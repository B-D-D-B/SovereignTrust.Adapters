$AdapterLayoutRepositoryRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../../'))
$AdapterLayoutBuildRoot=if($env:ST_ADAPTER_LAYOUT_BUILD_ROOT){[IO.Path]::GetFullPath($env:ST_ADAPTER_LAYOUT_BUILD_ROOT)}else{Join-Path $AdapterLayoutRepositoryRoot '.artifacts/adapter-layout/Release'}
$ErrorActionPreference='Stop'
$script:RunRoot=[IO.Path]::GetFullPath($OutputRoot)
$script:TestSourcesRoot=Split-Path $PSScriptRoot
$script:AdapterRepoRoot=[IO.Path]::GetFullPath($AdapterRepositoryRoot)
$script:OriginalRepoRoot=if($OriginalRepositoryRoot){[IO.Path]::GetFullPath($OriginalRepositoryRoot)}else{$script:AdapterRepoRoot}
$script:CurrentAdapterHash=$ExpectedAdapterHash
[void][IO.Directory]::CreateDirectory((Join-Path $script:RunRoot 'receipts'))
[void][IO.Directory]::CreateDirectory((Join-Path $script:RunRoot 'fixtures'))
function Need([bool]$value,[string]$message){if(-not$value){throw [InvalidOperationException]::new($message)}}
$script:Cases=[Collections.Generic.List[object]]::new();$script:Observed=[ordered]@{}
function Case([string]$id,[scriptblock]$body){try{&$body|Out-Null;$script:Cases.Add(@{Id=$id;Pass=$true})}catch{Write-Host ('FAIL '+$id+' '+$_.Exception.ToString());Write-Host $_.ScriptStackTrace;$script:Cases.Add(@{Id=$id;Pass=$false;Error=$_.Exception.ToString();Stack=$_.ScriptStackTrace})}}
function Good($signal){Need ($signal-is[SignalGraph.Signal]-and$signal.Success()) ('Expected native successful Signal: '+(($signal.Entries|ForEach-Object Message)-join';'))}
function Bad($signal){Need ($signal-is[SignalGraph.Signal]-and$signal.Failure()) 'Expected native failed Signal'}
$packet=[IO.Path]::GetFullPath($FoundationSelectionPacket)
$selected=Get-Content -LiteralPath $packet -Raw|ConvertFrom-Json -Depth 100
. (Join-Path $selected.Foundation.Root 'Bootstrap/STFoundationSelection.ps1')
$selection=Read-STSelectionPacket $packet ((Get-FileHash -LiteralPath $packet).Hash)
$env:ST_FOUNDATION_MANIFEST=$selection.Foundation.Manifest;$env:ST_FOUNDATION_SELECTION_PACKET=$packet;$env:ST_FOUNDATION_SELECTION_SHA256=(Get-FileHash -LiteralPath $packet).Hash
$env:PSModulePath=Get-STSelectedDiscoveryPath $selection
Import-STSelectedFoundation $selection
Assert-STFoundationSelection $selection -RequireLoaded
. (Join-Path $script:AdapterRepoRoot 'Tests/CSharp/Layout/AdapterSelection.ps1') -AdapterPackageManifest $AdapterPackageManifest
foreach($provider in @('LocalFileSystem','AzureKeyVault','AzureStorageAccount')){Import-LayoutAdapter 'Storage' $provider}
Add-Type -Path (Join-Path $AdapterLayoutBuildRoot 'Storage.Tests/bin/Storage.Tests.dll')
foreach($provider in @('LocalFileSystem','AzureKeyVault','AzureStorageAccount')){Assert-LayoutAdapter 'Storage' $provider|Out-Null}
$script:Runtime=[FixtureRuntime]::new()
$runtime=$script:Runtime
$callback={param($adapter,$activity,$conduction,$plan,$item) return $runtime.Mapped($adapter,$activity,$conduction,$plan,$item)}.GetNewClosure()
$script:Mapped=$callback -as ('SovereignTrust.Adapters.Storage.MappedStorageInvocation' -as [type])
Need ($null-ne$script:Mapped) 'Typed public mapped transport callback'
function InvokeCase($adapter,[string]$activity,[object]$config){$plan=[pscustomobject]@{Config=[pscustomobject]$config};return $adapter.Invoke('Test',$activity,$script:Runtime.Context,$plan,$script:Runtime.Context)}
function Finish([string]$receipt,[string]$mode){
 $bad=@($script:Cases|Where-Object{-not$_.Pass}).Count
 $assemblies=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{($_.GetName().Name-like'SovereignTrust.Adapters.*'-or$_.GetName().Name-in@('SovereignTrust.Foundation','SignalGraph','Newtonsoft.Json','Microsoft.Extensions.Logging.Abstractions'))}|ForEach-Object{@{Identity=$_.FullName;Path=$_.Location;Sha256=(Get-FileHash -LiteralPath $_.Location).Hash;ALC=[Runtime.Loader.AssemblyLoadContext]::GetLoadContext($_).Name}})
 @{Mode=$mode;Pass=$script:Cases.Count-$bad;Fail=$bad;Total=$script:Cases.Count;Cases=@($script:Cases);Observed=$script:Observed;Assemblies=$assemblies;NetworkCalls=0;SourceLane='Original storage body on accepted native compatibility support, NOT original Foundation backend or provider acceptance'}|ConvertTo-Json -Depth 35|Set-Content -LiteralPath $receipt -Encoding utf8NoBOM
 Write-Output ("StoragePS {0}/{1}/{2}"-f($script:Cases.Count-$bad),$bad,$script:Cases.Count)
 if($bad){exit 1}else{exit 0}
}
