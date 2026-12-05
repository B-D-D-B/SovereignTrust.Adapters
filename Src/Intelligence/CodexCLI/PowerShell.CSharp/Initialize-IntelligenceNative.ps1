$ErrorActionPreference='Stop'
if(-not(Get-Module SovereignTrust.Foundation)){Import-Module SovereignTrust.Foundation -ErrorAction Stop}
$schemaRoot=(Join-Path $PSScriptRoot 'lib')
foreach($name in @('Json.More','JsonPointer.Net','JsonSchema.Net')){if(-not@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object {$_.GetName().Name-ceq$name}).Count){Add-Type -Path (Join-Path $schemaRoot ($name+'.dll')) -ErrorAction Stop}}
if(-not('SovereignTrust.Adapters.Transport.MappedTransportInvocation'-as[type])){Add-Type -Path (Join-Path $PSScriptRoot 'lib/SovereignTrust.Adapters.Shared.dll') -ErrorAction Stop}
if(-not('SovereignTrust.Adapters.Intelligence.CodexCLIAdapter'-as[type])){Add-Type -Path (Join-Path $PSScriptRoot 'lib/SovereignTrust.Adapters.Intelligence.CodexCLI.dll') -ErrorAction Stop}