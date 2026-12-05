param([Parameter(Mandatory)][string]$FoundationSelectionPacket,[Parameter(Mandatory)][string]$AdapterRepositoryRoot,[Parameter(Mandatory)][string]$OutputRoot,[Parameter(Mandatory)][string]$ExpectedAdapterHash,[string]$OriginalRepositoryRoot)
$Receipt=Join-Path $OutputRoot 'receipts/lifecycle.json'
. "$PSScriptRoot/fixtures/Fixture.Bootstrap.ps1"
$storage=Join-Path $script:AdapterRepoRoot 'Src/Storage'
Import-Module (Join-Path $storage 'AzureKeyVault/PowerShell.CSharp/Storage_AzureKeyVault.psd1') -ErrorAction Stop
Import-Module (Join-Path $storage 'LocalFileSystem/PowerShell.CSharp/SovereignTrust.Adapters.Storage.LocalFileSystem.psd1') -ErrorAction Stop
$module=Get-Module Storage_AzureKeyVault
Case 'Default.real-Foundation-route-and-return-shape' {
 $registration=$script:Runtime.Conductor.GetFamily('Condenser').RegisterAdapter($script:Runtime.Rest,'DelegateProbeCondenser');Good $registration
 $sentinel=[object]::new();$value=$sentinel;$reply={param($plan)return $value}.GetNewClosure();$script:Runtime.Rest.Reply=$reply -as [Func[object,object]]
 $forward=&$module {New-NativeStorageInvocation}
 $before=$script:Runtime.Conductor.DispatchCount
 $result=$forward.Invoke('Condenser.DelegateProbe','Get',$script:Runtime.Context,[pscustomobject]@{Config=[pscustomobject]@{}},$script:Runtime.Context)
 Good $result;Need ([object]::ReferenceEquals($result.GetResult(),$sentinel)) 'Default callback live result identity'
 Need ($result-is[SignalGraph.Signal]-and$script:Runtime.Conductor.DispatchCount-gt$before) 'Actual native mapped Foundation route'
 $script:Runtime.AssertContexts()
 $body=&$module {(Get-Command New-NativeStorageInvocation).ScriptBlock.ToString()}
 Need ($body.Contains('SovereignTrust.Foundation\Invoke-MappedAdapter')-and$body.Contains('return ,$result')) 'Default modulequalified route/return preservation'
}
Case 'Crosslane.original-and-thin-actual-values' {
 & "$PSScriptRoot/StorageObservation.Comparison.Tests.ps1" -Original "$script:RunRoot/receipts/original.json" -Thin "$script:RunRoot/receipts/thin.json" -Receipt "$script:RunRoot/receipts/comparison.json"
 $comparison=Get-Content -Raw -LiteralPath "$script:RunRoot/receipts/comparison.json"|ConvertFrom-Json
 Need ($comparison.Fail-eq0-and$comparison.Total-eq9) 'Exact strict comparison and collision controls must all pass'
}
Case 'Cancellation-propagation-no-later-effect' {
 $script:Runtime.Rest.Reply=[Func[object,object]]{param($p)throw [OperationCanceledException]::new('Owned synthetic cancellation')}
 $adapter=[SovereignTrust.Adapters.Storage.AzureKeyVaultAdapter]::new($script:Mapped)
 Good ($adapter.Construct([pscustomobject]@{Addresses=@('https://fixture.vault.azure.net');Resource='fixture'}))
 $script:Runtime.Rest.Calls.Clear();Bad (InvokeCase $adapter List @{});Need ($script:Runtime.Rest.Calls.Count-eq1) 'Cancelled page continued'
 $script:Runtime.AssertContexts()
}
Case 'Final.ownership-inputguards-and-no-PS-fallback' {
 $sourceMap=Get-Content -Raw -LiteralPath (Join-Path $script:TestSourcesRoot 'SourceOracle.map.json')|ConvertFrom-Json
 foreach($pin in $sourceMap.OriginalParents){$path=Join-Path $script:OriginalRepoRoot $pin.Relative;Need ((Get-FileHash -LiteralPath $path).Hash-ceq$pin.Sha256) ('Readonly original input changed '+$pin.Relative)}
 foreach($pin in $sourceMap.Snapshots){$path=Join-Path $script:TestSourcesRoot $pin.Relative;Need ((Get-FileHash -LiteralPath $path).Hash-ceq$pin.Sha256) ('Source oracle snapshot changed '+$pin.Relative)}
 foreach($file in @('AzureKeyVault/PowerShell.CSharp/Storage_AzureKeyVault.psm1','AzureStorageAccount/PowerShell.CSharp/Storage_AzureStorageAccount.psm1','LocalFileSystem/PowerShell.CSharp/SovereignTrust.Adapters.Storage.LocalFileSystem.psm1') | ForEach-Object { Get-Item -LiteralPath (Join-Path $storage $_) }){$body=[IO.File]::ReadAllText($file.FullName);Need (-not$body.Contains('Invoke-AzureStorageAccount_ReadObject')-and-not$body.Contains('Invoke-AzureStorageAccount_WriteObject')-and-not$body.Contains('Invoke-AzureKeyVault_ListObject')) 'Active business helper fallback in wrapper'}
 $files=@(Get-ChildItem -LiteralPath (Join-Path $script:RunRoot 'fixtures') -Recurse -File);Need (($files|Measure-Object Length -Sum).Sum-le33554432) 'Owned fixture output bound'
 Need (@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-eq'SignalGraph'}).Count-eq1) 'Duplicate default SG family'
}
Finish $Receipt 'Default actual Foundation dispatcher, differential source values, native cancellation and final input/ownership guards'
