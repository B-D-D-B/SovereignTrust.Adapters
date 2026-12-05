param([string]$Case,[string]$RepositoryRoot,[string]$FoundationSelectionPacket,[string]$ExpectedAdapterHash,[string]$OutputRoot,[string]$ReceiptRoot,[string]$GuardManifest)
$ErrorActionPreference='Stop'
if($Case-ceq'Regression.StorageThin'){
 . "$RepositoryRoot/Tests/CSharp/Data/Initialize-DataTestFoundation.ps1" -FoundationSelectionPacket $FoundationSelectionPacket
 . "$RepositoryRoot/Src/Data/AzureSql/PowerShell.CSharp/Import-AzureSqlProvider.ps1"
 & "$RepositoryRoot/Tests/CSharp/Storage/ThinWrapperStorage.Tests.ps1" -FoundationSelectionPacket $FoundationSelectionPacket -AdapterRepositoryRoot $RepositoryRoot -ExpectedAdapterHash $ExpectedAdapterHash -OutputRoot $OutputRoot
 $result=Get-Content -LiteralPath "$OutputRoot/receipts/thin.json" -Raw|ConvertFrom-Json
 [IO.File]::Copy("$OutputRoot/receipts/thin.json","$OutputRoot/result.json",$false)
 if($result.Fail){exit 1};exit 0
}
if($Case-ceq'Regression.Data.Helper'){
 & "$RepositoryRoot/Tests/CSharp/Data/HelperParity.Data.Tests.ps1" -Case All -FoundationSelectionPacket $FoundationSelectionPacket -OutputRoot $OutputRoot -ReceiptRoot $ReceiptRoot -GuardManifest $GuardManifest
 $result=Get-Content -LiteralPath "$OutputRoot/result.json" -Raw|ConvertFrom-Json
 if($result.Fail){exit 1};exit 0
}
throw 'Unknown bounded W4 role'
