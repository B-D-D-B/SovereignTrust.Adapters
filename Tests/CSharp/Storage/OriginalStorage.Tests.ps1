param([Parameter(Mandatory)][string]$FoundationSelectionPacket,[Parameter(Mandatory)][string]$AdapterRepositoryRoot,[Parameter(Mandatory)][string]$OutputRoot,[string]$ExpectedAdapterHash,[string]$OriginalRepositoryRoot,[string]$AdapterPackageManifest)
$Receipt=Join-Path $OutputRoot 'receipts/original.json'
. "$PSScriptRoot/fixtures/Fixture.Bootstrap.ps1"
$storage=Join-Path $script:TestSourcesRoot 'OracleSource/SovereignTrust.Adapters/Src/Storage'
Import-Module (Join-Path $storage 'AzureStorageAccount/PowerShell/Storage_AzureStorageAccount.psd1') -ErrorAction Stop
Import-Module (Join-Path $storage 'AzureKeyVault/PowerShell/Storage_AzureKeyVault.psd1') -ErrorAction Stop
Import-Module (Join-Path $storage 'LocalFileSystem/PowerShell/SovereignTrust.Adapters.Storage.LocalFileSystem.psd1') -ErrorAction Stop
. "$PSScriptRoot/fixtures/SignalTypeProbe.ps1"
$blobDeclared=&(Get-Module Storage_AzureStorageAccount) {[Storage_AzureStorageAccount]};$vaultDeclared=&(Get-Module Storage_AzureKeyVault) {[Storage_AzureKeyVault]}
Assert-StorageSignalTypes -Role original-declarations -Blob $blobDeclared -Vault $vaultDeclared -LocalModule (Get-Module SovereignTrust.Adapters.Storage.LocalFileSystem)
$script:Blob=Resolve-Storage_AzureStorageAccount
$script:Vault=Resolve-Storage_AzureKeyVault
$script:LocalModule=Get-Module SovereignTrust.Adapters.Storage.LocalFileSystem
# Deliberate fixture-only public transport command; no private module/registry mutation.
$runtime=$script:Runtime
$command={param([string]$Adapter,[string]$Activity,[SignalGraph.Signal]$Signal,[object]$Plan,[SignalGraph.Signal]$ItemSignal)
 return $runtime.Mapped($Adapter,$Activity,$Signal,$Plan,$ItemSignal)
}.GetNewClosure()
Set-Item -LiteralPath Function:global:Invoke-MappedAdapter -Value $command
. "$PSScriptRoot/fixtures/SignalTypeProbe.ps1"
Assert-StorageSignalTypes -Role original -Blob $script:Blob -Vault $script:Vault -LocalModule $script:LocalModule
. "$PSScriptRoot/fixtures/Storage.ParityCases.ps1" -Lane original
. "$PSScriptRoot/fixtures/Storage.AdditionalParityCases.ps1" -Lane original
Case 'NativeSG3.ErrorRecord-Exception-identity' {
 try{throw [ArgumentException]::new('PUBLIC synthetic ABI exception')}catch{
  $record=$_;$actual=$record.Exception
  Need ($record-is[Management.Automation.ErrorRecord]-and$actual-is[Exception]) 'Actual ErrorRecord and Exception boundary types'
  $signal=[SignalGraph.Signal]::Start('ABI.Exception.Identity');$returned=$signal.LogCritical('PUBLIC binding',$null,$actual)
  Need ([object]::ReferenceEquals($signal,$returned)-and$signal.Failure()-and$signal.Level-ceq'Critical') 'Same Signal and unchanged Critical/failure semantics'
  Need ([object]::ReferenceEquals($signal.Entries[$signal.Entries.Count-1].Exception,$actual)-and$signal.Entries[$signal.Entries.Count-1].Exception.GetType()-eq$actual.GetType()) 'Exact caught exception identity/type retained at native public LogCritical boundary'
 }
}
. "$PSScriptRoot/fixtures/Storage.DeleteCases.ps1" -Lane original
Finish $Receipt 'Original selected storage business source on native compatibility support, explicit public recordingtransport command; not originalFoundationbackend'
