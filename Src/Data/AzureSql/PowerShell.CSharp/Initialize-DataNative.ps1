if(-not(Get-Module SovereignTrust.Foundation)){Import-Module SovereignTrust.Foundation -ErrorAction Stop}
. (Join-Path $PSScriptRoot 'Import-AzureSqlProvider.ps1')

if(-not('SovereignTrust.Adapters.Transport.MappedTransportInvocation'-as[type])){Add-Type -Path (Join-Path $PSScriptRoot 'lib/SovereignTrust.Adapters.Shared.dll') -ErrorAction Stop}
if(-not('SovereignTrust.Adapters.Data.AzureSqlAdapter' -as [type])){Add-Type -Path (Join-Path $PSScriptRoot 'lib/SovereignTrust.Adapters.Data.AzureSql.dll')}
