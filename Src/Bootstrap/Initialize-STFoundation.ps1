# Load the normal Foundation runtime before adapter root-module parsing.
$stTrustedRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../SovereignTrust.Foundation/Src/PowerShell'))
. (Join-Path $stTrustedRoot 'Bootstrap/STFoundationSelection.ps1')
$stSelection = Get-STFoundationSelection -LegacyManifest (Join-Path $stTrustedRoot 'SovereignTrust.Foundation.psd1')
Import-STSelectedFoundation -Selection $stSelection
