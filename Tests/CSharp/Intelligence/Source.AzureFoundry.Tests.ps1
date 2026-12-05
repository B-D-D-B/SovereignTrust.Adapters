param([string]$RepositoryRoot,[string]$OriginalRepositoryRoot,[string]$SourceOracleRoot,[string]$SelectionPacket,[string]$FixtureCliPath,[string]$ResourceRoot,[string]$OutputRoot)
if([string]::IsNullOrWhiteSpace($SourceOracleRoot)){$SourceOracleRoot=Join-Path $PSScriptRoot 'SourceOracle/AzureFoundry'}
. "$PSScriptRoot/Initialize-IntelligenceTestFoundation.ps1" -SelectionPacket $SelectionPacket -OutputRoot $OutputRoot -ResourceRoot $ResourceRoot
$failure=$null
try{
& "$PSScriptRoot/SourceCases/FoundryProfiles.Tests.ps1"
& "$PSScriptRoot/SourceCases/FoundryImageSend.Tests.ps1"
}catch{$failure=@{Message=$_.Exception.Message;Exception=$_.Exception.ToString();Stack=$_.ScriptStackTrace};$script:SourceChecks.Add(@{Id='Source.UnexpectedOrFailedAssertion';Pass=$false;Error=$failure})}
$bad=@($script:SourceChecks|Where-Object {!$_.Pass}).Count
@{Provider='AzureFoundry';Pass=$script:SourceChecks.Count-$bad;Fail=$bad;Total=$script:SourceChecks.Count;Checks=@($script:SourceChecks);SourceBodyNativeCompat=$true;ActualProviderCalls=0;ActualNetworkCalls=0;Failure=$failure;ResourceRoot=$ResourceRoot}|ConvertTo-Json -Depth 20|Set-Content -LiteralPath "$OutputRoot/result.json" -Encoding utf8
Write-Host "Source.AzureFoundry $($script:SourceChecks.Count-$bad)/$bad/$($script:SourceChecks.Count)";if($bad){exit 1}