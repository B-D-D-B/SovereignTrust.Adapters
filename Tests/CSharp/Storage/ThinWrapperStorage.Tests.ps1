param([Parameter(Mandatory)][string]$FoundationSelectionPacket,[Parameter(Mandatory)][string]$AdapterRepositoryRoot,[Parameter(Mandatory)][string]$OutputRoot,[string]$ExpectedAdapterHash,[string]$OriginalRepositoryRoot,[string]$AdapterPackageManifest)
$Receipt=Join-Path $OutputRoot 'receipts/thin.json'
. "$PSScriptRoot/fixtures/Fixture.Bootstrap.ps1"
$storage=Join-Path $script:AdapterRepoRoot 'Src/Storage'
Import-Module (Join-Path $storage 'AzureStorageAccount/PowerShell.CSharp/Storage_AzureStorageAccount.psd1') -ErrorAction Stop
Import-Module (Join-Path $storage 'AzureKeyVault/PowerShell.CSharp/Storage_AzureKeyVault.psd1') -ErrorAction Stop
Import-Module (Join-Path $storage 'LocalFileSystem/PowerShell.CSharp/SovereignTrust.Adapters.Storage.LocalFileSystem.psd1') -ErrorAction Stop
$blobModule=Get-Module Storage_AzureStorageAccount;$vaultModule=Get-Module Storage_AzureKeyVault
. "$PSScriptRoot/fixtures/SignalTypeProbe.ps1"
$blobDeclared=&$blobModule {[Storage_AzureStorageAccount]};$vaultDeclared=&$vaultModule {[Storage_AzureKeyVault]}
Assert-StorageSignalTypes -Role thin-declarations -Blob $blobDeclared -Vault $vaultDeclared -LocalModule (Get-Module SovereignTrust.Adapters.Storage.LocalFileSystem)
$script:Blob=& $blobModule {param($callback) [Storage_AzureStorageAccount]::new($null,$callback)} $script:Mapped
$script:Vault=& $vaultModule {param($callback) [Storage_AzureKeyVault]::new($null,$callback)} $script:Mapped
$script:LocalModule=Get-Module SovereignTrust.Adapters.Storage.LocalFileSystem
. "$PSScriptRoot/fixtures/SignalTypeProbe.ps1"
Assert-StorageSignalTypes -Role thin -Blob $script:Blob -Vault $script:Vault -LocalModule $script:LocalModule
Case 'Thin.actual-native-implementation' {
 Need ($script:Blob.Native.GetType().FullName-ceq'SovereignTrust.Adapters.Storage.AzureStorageAccountAdapter'-and$script:Vault.Native.GetType().FullName-ceq'SovereignTrust.Adapters.Storage.AzureKeyVaultAdapter') 'Native implementation type'
 Assert-LayoutAdapter 'Storage' 'AzureStorageAccount'|Out-Null;Assert-LayoutAdapter 'Storage' 'AzureKeyVault'|Out-Null
}
. "$PSScriptRoot/fixtures/Storage.ParityCases.ps1" -Lane thin
. "$PSScriptRoot/fixtures/Storage.AdditionalParityCases.ps1" -Lane thin
. "$PSScriptRoot/fixtures/Storage.DeleteCases.ps1" -Lane thin
Finish $Receipt 'Thin facade explicit additive public typed transport overload; native business implementation, no PowerShell fallback'
