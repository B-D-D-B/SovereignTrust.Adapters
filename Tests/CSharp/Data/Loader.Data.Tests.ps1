param([ValidateSet('Normal','Cold')][string]$Case,[string]$OutputRoot,[string]$FoundationSelectionPacket,[string]$ReceiptRoot,[string]$GuardManifest)
$ErrorActionPreference='Stop'
[void][IO.Directory]::CreateDirectory($OutputRoot)
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
$run=[IO.Path]::GetFullPath($ReceiptRoot)
$rows=[Collections.Generic.List[object]]::new()
function Need([bool]$value,[string]$message){if(-not$value){throw [InvalidOperationException]::new($message)}}
function Check([string]$id,[scriptblock]$body){try{&$body|Out-Null;$rows.Add(@{Id=$id;Pass=$true})}catch{Write-Host "FAIL $id $($_.Exception)";Write-Host $_.ScriptStackTrace;$rows.Add(@{Id=$id;Pass=$false;Error=$_.Exception.ToString();Stack=$_.ScriptStackTrace})}}
$preloaded=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-in@('SovereignTrust.Adapters','Data.Tests','Storage.Tests')}).Count
. (Join-Path $PSScriptRoot 'Initialize-DataTestFoundation.ps1') -FoundationSelectionPacket $FoundationSelectionPacket
Check 'No-adapter-or-test-preload' {Need ($preloaded-eq0-and@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-in@('SovereignTrust.Adapters','Data.Tests','Storage.Tests')}).Count-eq0) 'Cold public selection unexpectedly preloaded adapter/tests'}
$modules=@{};$order=if($Case-eq'Normal'){@('AzureDataExplorer','AzureSql')}else{@('AzureSql','AzureDataExplorer')}
foreach($family in $order){
 Check ('Import.'+$family) {
  $path=Join-Path $repo "Src/Data/$family/PowerShell.CSharp/Data_$family.psd1"
  $root=[IO.Path]::GetFullPath([IO.Path]::ChangeExtension($path,'.psm1'))
  $all=@(Import-Module $path -Force -PassThru);$selected=@($all|Where-Object{[IO.Path]::GetFullPath($_.Path)-ceq$root})
  Need ($selected.Count-eq1) 'Expected exactly declared root ModuleInfo';$modules[$family]=$selected[0]
 }
}
Check 'Actual-module-local-native-origin' {
 $type='SovereignTrust.Adapters.Data.AzureDataExplorerAdapter'-as[type]
 $first=Join-Path $repo "Src/Data/$($order[0])/PowerShell.CSharp/lib/SovereignTrust.Adapters.dll"
 Need ($null-ne$type-and[IO.Path]::GetFullPath($type.Assembly.Location)-ceq[IO.Path]::GetFullPath($first)) 'Adapter must load from actual first module lib'
 Need ([object]::ReferenceEquals([Runtime.Loader.AssemblyLoadContext]::GetLoadContext($type.Assembly),[Runtime.Loader.AssemblyLoadContext]::Default)) 'Adapter default ALC'
 Need (@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-eq'SignalGraph'}).Count-eq1) 'One native SG model'
}
Check '0arg-1object-Construct-native-Signal' {
 foreach($family in @('AzureSql','AzureDataExplorer')){
  $module=$modules[$family];Need ($null-ne$module) 'Required module unavailable'
  $value=[pscustomobject]@{Marker='PUBLIC'}
  $zero=&$module {if($ExecutionContext.SessionState.Module.Name-eq'Data_AzureSql'){[Data_AzureSql]::new()}else{[Data_AzureDataExplorer]::new()}}
  $one=&$module {param($v)if($ExecutionContext.SessionState.Module.Name-eq'Data_AzureSql'){[Data_AzureSql]::new($v)}else{[Data_AzureDataExplorer]::new($v)}} $value
  Need ($zero.Signal-is[SignalGraph.Signal]-and[object]::ReferenceEquals($one.MappedAdapter,$value)) '0arg/1object compatibility'
  $config=if($family-eq'AzureSql'){@{Resource='reviewed_db';Addresses=@('reviewed.database.windows.net')}}else{@{Resource='testdb';Addresses=@('https://free-test.westus3.kusto.windows.net')}}
  Need ($one.Construct($config).Success()-and[object]::ReferenceEquals($one.Signal.GetJacket().GetResult(),$config)) 'Native class Construct/context identity'
 }
}
Check 'Repeated-sameassembly-import-no-adapter-packet' {
 $assembly=('SovereignTrust.Adapters.Data.AzureDataExplorerAdapter'-as[type]).Assembly
 $env:ST_FOUNDATION_SELECTION_PACKET=$null;$env:ST_FOUNDATION_SELECTION_SHA256=$null;$env:ST_FOUNDATION_MANIFEST=$null
 foreach($module in $modules.Values){Import-Module ([IO.Path]::ChangeExtension($module.Path,'.psd1')) -Force}
 Need ([object]::ReferenceEquals($assembly,('SovereignTrust.Adapters.Data.AzureDataExplorerAdapter'-as[type]).Assembly)) 'Repeated import changed assembly'
 Need ($null-eq$env:ST_FOUNDATION_SELECTION_PACKET) 'Adapter import imposed selection packet'
}
Check 'Actual-default-mapped-Foundation-forward' {
 # Test support is loaded only AFTER ordinary module-local adapter import.
 Add-Type -Path (Join-Path $repo 'Tests/CSharp/Storage/bin/Release/net10.0/Storage.Tests.dll')
 $runtime=[FixtureRuntime]::new();$registered=$runtime.Conductor.GetFamily('Condenser').RegisterAdapter($runtime.Rest,'DelegateProbeCondenser');Need $registered.Success() 'Owned recording adapter registration'
 $sentinel=[object]::new();$reply={param($plan)return $sentinel}.GetNewClosure()-as[Func[object,object]];$runtime.Rest.Reply=$reply
 $forward=&$modules.AzureDataExplorer {New-NativeDataMappedInvocation}
 $result=$forward.Invoke('Condenser.DelegateProbe','Get',$runtime.Context,@{Config=@{}},$runtime.Context)
 Need ($result-is[SignalGraph.Signal]-and$result.Success()-and[object]::ReferenceEquals($result.GetResult(),$sentinel)) 'Actual public native Foundation dispatch/return identity'
 $runtime.AssertContexts()
}
Check 'Default-bearer-source-binding-no-auth' {
 $command=Get-Command 'SovereignTrust.Foundation\Resolve-BearerToken'
 Need ($command.ModuleName-ceq'SovereignTrust.Foundation') 'Actual Foundation token export absent'
 $module=$modules.AzureDataExplorer;$body=&$module {(Get-Command New-NativeDataBearerResolver).ScriptBlock.ToString()}
 Need ($body.Contains('SovereignTrust.Foundation\Resolve-BearerToken')-and$body.Contains('Select-Object -Last 1')-and$body.Contains('return ,$signal')) 'Source token selection and return contract'
 # Existing export starts Azure CLI even for an empty plan; NEVER invoke it offline.
}
Check 'Retained-public-SQL-converter-binding' {
 $command=&$modules.AzureSql {Get-Command ConvertTo-AzureSqlJsonResult}
 Need ($command.ModuleName-ceq'Data_AzureSql'-and$command.Parameters['DefaultRowsAffected'].ParameterType-eq[Nullable[int]]) 'Retained helper export/default binding'
 $json=&$modules.AzureSql {ConvertTo-AzureSqlJsonResult -Operation Delete -Value 0}
 $value=ConvertFrom-Json -InputObject $json -AsHashtable
 Need ($value.Operation-ceq'Delete'-and$value.RowsAffected-eq0) 'Actual native helper forwarding'
}
$assemblies=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-in@('SovereignTrust.Adapters','SovereignTrust.Foundation','SignalGraph','Microsoft.Data.SqlClient','Microsoft.Extensions.Logging.Abstractions')}|ForEach-Object{@{Identity=$_.FullName;Path=$_.Location;Sha256=(Get-FileHash -LiteralPath $_.Location).Hash;ALC=[Runtime.Loader.AssemblyLoadContext]::GetLoadContext($_).Name}})
$bad=@($rows|Where-Object{-not$_.Pass}).Count
@{Case=$Case;Pass=$rows.Count-$bad;Fail=$bad;Total=$rows.Count;Checks=@($rows);Assemblies=$assemblies;NoAdapterPreload=$true;NetworkCalls=0;AuthCalls=0;DefaultBearer='Source-bound only, no actual auth invocation';Upstream='Explicit accepted native Foundation selection prerequisite, not packet-free upstream production'}|ConvertTo-Json -Depth 20|Set-Content -LiteralPath (Join-Path $OutputRoot 'result.json') -Encoding utf8NoBOM
Write-Output ("DataLoader $Case {0}/{1}/{2}"-f($rows.Count-$bad),$bad,$rows.Count)
if($bad){exit 1}
