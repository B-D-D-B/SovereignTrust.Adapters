param([string]$RepositoryRoot,[string]$OriginalRepositoryRoot,[string]$SourceOracleRoot,[string]$SelectionPacket,[string]$FixtureCliPath,[string]$ResourceRoot,[string]$OutputRoot)
$AdapterLayoutRepositoryRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../'))
$AdapterLayoutBuildRoot=if($env:ST_ADAPTER_LAYOUT_BUILD_ROOT){[IO.Path]::GetFullPath($env:ST_ADAPTER_LAYOUT_BUILD_ROOT)}else{Join-Path $AdapterLayoutRepositoryRoot '.artifacts/adapter-layout/Release'}
. "$PSScriptRoot/Initialize-IntelligenceTestFoundation.ps1" -SelectionPacket $SelectionPacket -OutputRoot $OutputRoot -ResourceRoot $ResourceRoot
$failure=$null
try{
& (Join-Path $AdapterLayoutRepositoryRoot 'Tests/CSharp/Layout/OpenAIResponses.Offline.Tests.ps1')
$expected=(Get-Content (Join-Path $AdapterLayoutRepositoryRoot 'Tests/CSharp/Layout/OpenAIResponses.Offline.Selection.json') -Raw|ConvertFrom-Json).ExpectedOrderedPrefixIds
if($script:SourceChecks.Count-ne47){throw 'Exact47 source prefix occurrences required'}
for($i=0;$i-lt47;$i++){if(!$script:SourceChecks[$i].Pass-or$script:SourceChecks[$i].Id-cne$expected[$i]){throw 'Original ordered source prefix membership/result required'}}
& "$PSScriptRoot/SourceCases/OpenAIImageSend.Tests.ps1"
}catch{$failure=@{Message=$_.Exception.Message;Exception=$_.Exception.ToString();Stack=$_.ScriptStackTrace};$script:SourceChecks.Add(@{Id='Source.UnexpectedOrFailedAssertion';Pass=$false;Error=$failure})}
$bad=@($script:SourceChecks|Where-Object {!$_.Pass}).Count
@{Provider='OpenAI';Pass=$script:SourceChecks.Count-$bad;Fail=$bad;Total=$script:SourceChecks.Count;Checks=@($script:SourceChecks);SourceBodyNativeCompat=$true;ActualProviderCalls=0;ActualNetworkCalls=0;Failure=$failure;ResourceRoot=$ResourceRoot}|ConvertTo-Json -Depth 20|Set-Content -LiteralPath "$OutputRoot/result.json" -Encoding utf8
Write-Host "Source.OpenAI $($script:SourceChecks.Count-$bad)/$bad/$($script:SourceChecks.Count)";if($bad){exit 1}