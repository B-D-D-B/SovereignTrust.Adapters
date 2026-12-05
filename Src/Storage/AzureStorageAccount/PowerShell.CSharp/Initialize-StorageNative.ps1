# Ordinary module dependency ordering, before root-module class parsing.
if (-not (Get-Module SovereignTrust.Foundation)) { Import-Module SovereignTrust.Foundation -ErrorAction Stop }
if (-not ('SovereignTrust.Adapters.Storage.AzureStorageAccountAdapter' -as [type])) {
if(-not('SovereignTrust.Adapters.Transport.MappedTransportInvocation'-as[type])){Add-Type -Path (Join-Path $PSScriptRoot 'lib/SovereignTrust.Adapters.Shared.dll') -ErrorAction Stop}
    Add-Type -Path (Join-Path $PSScriptRoot 'lib/SovereignTrust.Adapters.Storage.AzureStorageAccount.dll')
}