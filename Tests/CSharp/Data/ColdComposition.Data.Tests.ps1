param([Parameter(Mandatory)][string]$FoundationSelectionPacket,[Parameter(Mandatory)][string]$OutputRoot,[Parameter(Mandatory)][string]$ExpectedAdapterHash,[string]$ReceiptRoot,[string]$GuardManifest,[string]$Case='StorageFirst')
$ErrorActionPreference='Stop';[void][IO.Directory]::CreateDirectory($OutputRoot)
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'));$checks=[Collections.Generic.List[object]]::new()
function Need([bool]$value,[string]$message){if(-not$value){throw $message}}
function Check([string]$id,[scriptblock]$body){try{&$body|Out-Null;$checks.Add(@{Id=$id;Pass=$true})}catch{$checks.Add(@{Id=$id;Pass=$false;Error=$_.Exception.ToString();Stack=$_.ScriptStackTrace});Write-Host "FAIL $id $($_.Exception)"}}
$preloaded=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-in@('SovereignTrust.Adapters','Data.Tests','Storage.Tests')})
. "$PSScriptRoot/Initialize-DataTestFoundation.ps1" -FoundationSelectionPacket $FoundationSelectionPacket
Check 'No-adapter-or-test-preload' {Need ($preloaded.Count-eq0-and@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-in@('SovereignTrust.Adapters','Data.Tests','Storage.Tests')}).Count-eq0) 'Cold composition must not preload adapter/tests'}
$manifests=@(
 'Src/Storage/LocalFileSystem/PowerShell.CSharp/SovereignTrust.Adapters.Storage.LocalFileSystem.psd1',
 'Src/Storage/AzureStorageAccount/PowerShell.CSharp/Storage_AzureStorageAccount.psd1',
 'Src/Storage/AzureKeyVault/PowerShell.CSharp/Storage_AzureKeyVault.psd1',
 'Src/Data/AzureDataExplorer/PowerShell.CSharp/Data_AzureDataExplorer.psd1',
 'Src/Data/AzureSql/PowerShell.CSharp/Data_AzureSql.psd1'
)
$modules=@();foreach($relative in $manifests){Check ('Import.'+$relative) {$path=Join-Path $repo $relative;$root=[IO.Path]::ChangeExtension([IO.Path]::GetFullPath($path),'.psm1');$selected=@(Import-Module $path -Force -PassThru|Where-Object{[IO.Path]::GetFullPath($_.Path)-ceq$root});Need ($selected.Count-eq1) 'Exactly declared root required';$script:modules+=,$selected[0]}}
Check 'First-Storage-module-local-origin-and-one-native-family' {
 $type='SovereignTrust.Adapters.Storage.LocalFileSystemAdapter'-as[type];Need ($null-ne$type) 'Native Storage type unavailable'
 $first=Join-Path $repo 'Src/Storage/LocalFileSystem/PowerShell.CSharp/lib/SovereignTrust.Adapters.dll'
 Need ([IO.Path]::GetFullPath($type.Assembly.Location)-ceq[IO.Path]::GetFullPath($first)) 'First Storage module must load its own native asset'
 Need ((Get-FileHash -LiteralPath $type.Assembly.Location).Hash-ceq$ExpectedAdapterHash) 'Current build identity required'
 foreach($name in @('SovereignTrust.Adapters.Data.AzureSqlAdapter','SovereignTrust.Adapters.Data.AzureDataExplorerAdapter')){Need ([object]::ReferenceEquals(($name-as[type]).Assembly,$type.Assembly)) 'Data/Storage assembly split'}
 foreach($name in @('SignalGraph','SovereignTrust.Adapters','Microsoft.Data.SqlClient','Microsoft.Extensions.Logging.Abstractions')){Need (@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-eq$name}).Count-eq1) ('One selected dependency family: '+$name)}
}
Check 'All-five-assets-match-and-reimport-same-assembly' {
 $assembly=('SovereignTrust.Adapters.Storage.LocalFileSystemAdapter'-as[type]).Assembly
 foreach($relative in $manifests){$path=Join-Path $repo $relative;$asset=Join-Path (Split-Path $path) 'lib/SovereignTrust.Adapters.dll';Need ((Get-FileHash -LiteralPath $asset).Hash-ceq$ExpectedAdapterHash) 'Asset epoch mismatch';Import-Module $path -Force}
 Need ([object]::ReferenceEquals($assembly,('SovereignTrust.Adapters.Data.AzureSqlAdapter'-as[type]).Assembly)) 'Reimport changed native family'
}
$assemblies=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-in@('SovereignTrust.Adapters','SignalGraph','SovereignTrust.Foundation','Microsoft.Data.SqlClient','Microsoft.Extensions.Logging.Abstractions')}|ForEach-Object{@{Identity=$_.FullName;Path=$_.Location;Sha256=(Get-FileHash -LiteralPath $_.Location).Hash;ALC=[Runtime.Loader.AssemblyLoadContext]::GetLoadContext($_).Name}})
$bad=@($checks|Where-Object{-not$_.Pass}).Count
@{Pass=$checks.Count-$bad;Fail=$bad;Total=$checks.Count;Checks=@($checks);Assemblies=$assemblies;NoAdapterOrTestPreload=$true;ProviderInvocations=0;AuthCalls=0;NetworkCalls=0;Upstream='Explicit accepted native Foundation selection prerequisite; no new adapter packet/hash/freshprocess gate'}|ConvertTo-Json -Depth 20|Set-Content -LiteralPath "$OutputRoot/result.json" -Encoding utf8NoBOM
Write-Output ("ColdComposition {0}/{1}/{2}"-f($checks.Count-$bad),$bad,$checks.Count);if($bad){exit 1}
