$AdapterLayoutRepositoryRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../'))
$AdapterLayoutBuildRoot=if($env:ST_ADAPTER_LAYOUT_BUILD_ROOT){[IO.Path]::GetFullPath($env:ST_ADAPTER_LAYOUT_BUILD_ROOT)}else{Join-Path $AdapterLayoutRepositoryRoot '.artifacts/adapter-layout/Release'}
$ErrorActionPreference='Stop'
$script:PrivateRepositoryRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
$script:CampaignRoot=[IO.Path]::GetFullPath($ReceiptRoot)
$script:SourceOracleRoot=Join-Path $PSScriptRoot 'SourceOracle'
. (Join-Path $PSScriptRoot 'Initialize-DataTestFoundation.ps1') -FoundationSelectionPacket $FoundationSelectionPacket
$sdk=Join-Path $script:PrivateRepositoryRoot 'Src/Data/AzureSql/PowerShell.CSharp/dependencies'
[void][Runtime.Loader.AssemblyLoadContext]::Default.LoadFromAssemblyPath((Join-Path $sdk 'Microsoft.Data.SqlClient.dll'))
. (Join-Path $script:PrivateRepositoryRoot 'Tests/CSharp/Layout/AdapterSelection.ps1') -AdapterPackageManifest $AdapterPackageManifest
Import-LayoutAdapter 'Data' 'AzureSql';Import-LayoutAdapter 'Data' 'AzureDataExplorer'
Add-Type -Path (Join-Path $AdapterLayoutBuildRoot 'Data.Tests/bin/Data.Tests.dll')
[DataChecks]::InstallResolver($sdk)
$script:Cases=[Collections.Generic.List[object]]::new()
$script:Observed=[ordered]@{}
function Need([bool]$condition,[string]$message='Assertion failed'){if(-not$condition){throw [InvalidOperationException]::new($message)}}
function Case([string]$name,[scriptblock]$body){try{&$body|Out-Null;$script:Cases.Add(@{Id=$name;Pass=$true})}catch{Write-Host "FAIL $name $($_.Exception)";Write-Host $_.ScriptStackTrace;$script:Cases.Add(@{Id=$name;Pass=$false;Error=$_.Exception.ToString();Stack=$_.ScriptStackTrace})}}
function Snapshot($signal){@{Success=$signal.Success();Failure=$signal.Failure();HasResult=$signal.HasResult();Result=if($signal.HasResult()){$signal.GetResult()}else{$null}}}
function Finish([string]$lane){
 $bad=@($script:Cases|Where-Object{-not$_.Pass}).Count
 $assemblies=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-in@('SovereignTrust.Adapters','SovereignTrust.Foundation','SignalGraph','Microsoft.Data.SqlClient','Microsoft.Extensions.Logging.Abstractions')}|ForEach-Object{@{Identity=$_.FullName;Path=$_.Location;Sha256=(Get-FileHash -LiteralPath $_.Location).Hash;ALC=[Runtime.Loader.AssemblyLoadContext]::GetLoadContext($_).Name}})
 @{Lane=$lane;Case=$Case;Pass=$script:Cases.Count-$bad;Fail=$bad;Total=$script:Cases.Count;Checks=@($script:Cases);Observed=$script:Observed;Assemblies=$assemblies;ExternalCalls=0;OriginalBackendParity=$false}|ConvertTo-Json -Depth 70|Set-Content -LiteralPath (Join-Path $OutputRoot 'result.json') -Encoding utf8NoBOM
 Write-Output ("DataPS $lane $Case {0}/{1}/{2}"-f($script:Cases.Count-$bad),$bad,$script:Cases.Count)
 if($bad){exit 1}
}
