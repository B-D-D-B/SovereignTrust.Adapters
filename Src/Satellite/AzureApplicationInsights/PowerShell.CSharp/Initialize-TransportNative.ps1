if(-not('SovereignTrust.Adapters.Transport.MappedTransportInvocation'-as[type])){Add-Type -Path (Join-Path $PSScriptRoot 'lib/SovereignTrust.Adapters.Shared.dll') -ErrorAction Stop}
if(-not(Get-Module SovereignTrust.Foundation)){Import-Module SovereignTrust.Foundation -ErrorAction Stop}
if(-not('SovereignTrust.Adapters.Transport.ApplicationInsightsAdapter' -as [type])){Add-Type -Path (Join-Path $PSScriptRoot 'lib/SovereignTrust.Adapters.Satellite.AzureApplicationInsights.dll')}
