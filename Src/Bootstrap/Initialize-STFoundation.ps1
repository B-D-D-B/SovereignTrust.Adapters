# Runs before manifest RequiredModules/root parsing on PowerShell 7.6.
$stTrustedRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../SovereignTrust.Foundation/Src/PowerShell'))
. (Join-Path $stTrustedRoot 'Bootstrap/STFoundationSelection.ps1')
$stSelection = Get-STFoundationSelection -LegacyManifest (Join-Path $stTrustedRoot 'SovereignTrust.Foundation.psd1')
Initialize-STSelectedProcessDiscovery -Selection $stSelection
Initialize-STSelectedDependency -Selection $stSelection
if ($stSelection.Schema -eq 'ST.Foundation.Selection/1') { Import-STSelectedFoundation -Selection $stSelection } else { Import-Module -Name SignalGraph -ErrorAction Stop }
