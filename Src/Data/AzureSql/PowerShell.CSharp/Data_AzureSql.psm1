. "$PSScriptRoot/Import-AzureSqlProvider.ps1"

# Validate exact origin even when a same-name Foundation module is loaded.
. (Join-Path $PSScriptRoot '../../../Bootstrap/Initialize-STFoundation.CSharp.ps1')
# Guarded manifest/bootstrap has already initialized the selected native dependency.
. "$PSScriptRoot/ConvertTo-AzureSqlJsonResult.ps1"
. "$PSScriptRoot/Resolve-AzureSqlWriteInput.ps1"
. "$PSScriptRoot/Open-AzureSqlConnection.ps1"
. "$PSScriptRoot/Add-AzureSqlParameters.ps1"
. "$PSScriptRoot/New-AzureSqlCommand.ps1"
. "$PSScriptRoot/New-AzureSqlSession.ps1"
. "$PSScriptRoot/Invoke-AzureSqlWrite.ps1"
. "$PSScriptRoot/Invoke-AzureSqlQuery.ps1"
. "$PSScriptRoot/Invoke-AzureSqlDelete.ps1"
. "$PSScriptRoot/Invoke-AzureSqlAdmin.ps1"
. "$PSScriptRoot/Invoke-Data_AzureSql.ps1"
. "$PSScriptRoot/Data_AzureSql.ps1"

Export-ModuleMember -Function Resolve-Data_AzureSql, ConvertTo-AzureSqlJsonResult
