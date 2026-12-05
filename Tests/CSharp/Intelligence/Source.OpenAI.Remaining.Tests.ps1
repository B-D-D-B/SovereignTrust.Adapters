param([string]$RepositoryRoot,[string]$SelectionPacket,[string]$ResourceRoot,[string]$OutputRoot)
. "$PSScriptRoot/Initialize-IntelligenceTestFoundation.ps1" -SelectionPacket $SelectionPacket -OutputRoot $OutputRoot -ResourceRoot $ResourceRoot
Import-Module "$PSScriptRoot/SourceOracle/OpenAI/Intelligence_OpenAI.psm1" -Force
function Assert([bool]$Condition,[string]$Message){Invoke-SourceAssert $Condition $Message}
function Jacket([string]$credential) {
    [pscustomobject]@{SchemaVersion=2
        Resource=@([pscustomobject]@{Key='openai';Credentials=$credential})
        Routes=@([pscustomobject]@{Key='responses';ApiKind='OpenAIResponses';Address='https://api.openai.com/v1/responses';ResourceKey='openai';AuthMode='ApiKey'},
            [pscustomobject]@{Key='generate';ApiKind='OpenAIImageGeneration';Address='https://api.openai.com/v1/images/generations';ResourceKey='openai';AuthMode='ApiKey'},
            [pscustomobject]@{Key='edit';ApiKind='OpenAIImageEdit';Address='https://api.openai.com/v1/images/edits';ResourceKey='openai';AuthMode='ApiKey'})
        Profiles=@([pscustomobject]@{Key='Text';IsDefault=$true;RouteKey='responses';Model='fixture-text'},
            [pscustomobject]@{Key='ArtGenerate';IsDefault=$false;RouteKey='generate';Model='fixture-image-generation'},
            [pscustomobject]@{Key='ArtEdit';IsDefault=$false;RouteKey='edit';Model='fixture-image-edit'})}
}
function Plan([string]$key='ArtGenerate',[object]$prompt=$null) {
    if ($null -eq $prompt) { $prompt=[pscustomobject]@{model='fixture-image-generation';prompt='literal image text';n=2;size='1536x1024';output_format='jpeg';quality='high';extras=[pscustomobject]@{weights=@(1,2);labels=@('a','b')}} }
    [pscustomobject]@{Config=[pscustomobject]@{Profile=[pscustomobject]@{Key=$key};Prompt=$prompt}}
}
$failure=$null
try{
 $signal=[SignalGraph.Signal]::Start('Source.Amended');$a=Resolve-Intelligence_OpenAI;Assert (!$a.Construct((Jacket 'synthetic-key')).Failure()) 'Remaining.SourceSetupConstruct'
 $empty=[SignalGraph.Signal]::Start('Source.Empty');$handled=$a.Invoke('OpenAI','HandleMessage',$signal,[pscustomobject]@{Path='@'},$empty)
 Assert ($handled.Failure()-and!$handled.HasResult()-and@($handled.Entries|Where-Object {$_.Level-eq'Critical'}).Count-gt0) 'Amended.EmptyCriticalNoResult'
 SourceFact Empty @{Failure=$handled.Failure();HasResult=$handled.HasResult();Critical=@($handled.Entries|Where-Object {$_.Level-eq'Critical'}|ForEach-Object Message);ActualCalls=0}
 $module=Get-Module Intelligence_OpenAI;$global:ImageRestCalls=0;$global:ImageRestResult=[pscustomobject]@{data=@([pscustomobject]@{b64_json='owned synthetic'})}
 &$module {Set-Item Function:script:Invoke-MappedAdapter -Value {param($Adapter,$Activity,$Signal,$Plan,$ItemSignal)if($Adapter-cne'Condenser.Rest'-or$Activity-cne'POST'){throw 'Denied source route'};$global:ImageRestCalls++;$global:ImageRestRequest=[pscustomobject]@{Adapter=$Adapter;Activity=$Activity;Plan=$Plan};$r=[SignalGraph.Signal]::Start('FakeRest',$Signal);$r.SetResult($global:ImageRestResult)|Out-Null;return ,$r}}
 $plan=Plan;$made=$a.Invoke('OpenAI','SendMessage',$signal,$plan,$signal);Assert (!$made.Failure()-and[object]::ReferenceEquals($made.GetResult(),$global:ImageRestResult)) 'Remaining.SerializationSetupImage';$restPlan=$global:ImageRestRequest.Plan
 $actualRest=&$module {param($request,$context)&(Get-Module SovereignTrust.Foundation){param($request,$context)
  Set-Item Function:script:Invoke-RestMethod -Value {param($Uri,$Method,$Headers,$Body)if($Uri-cne'https://api.openai.com/v1/images/generations'){throw 'Denied synthetic serialization endpoint'};$global:ActualRestBody=$Body;[pscustomobject]@{data=@([pscustomobject]@{b64_json='offline'})}}
  $owner=[SovereignTrust.Foundation.Classes.Conduction.Conductor]::new();$nativeRest=[RestCondenser]::Start($null,$owner)
  Invoke-RestCondenserCore -RestCondenser $nativeRest -Activity POST -Slot '' -Signal $context -ItemSignal $context -Plan $request|Select-Object -Last 1
 } $request $context} $restPlan $signal
 Assert (!$actualRest.Failure()-and($global:ActualRestBody|ConvertFrom-Json|ConvertTo-Json -Depth 100 -Compress)-ceq($plan.Config.Prompt|ConvertTo-Json -Depth 100 -Compress)) 'actual REST serialization changed native body'
 SourceFact RestSerialization @{Failure=$actualRest.Failure();Body=$global:ActualRestBody;PublicNonNullConductor=$true;NoNetwork=$true}
$calls=$global:ImageRestCalls
foreach($change in @('auth','origin','path','resource','profile')) {
    $invalid=Jacket 'dummy'
    switch($change) {
        'auth' {$invalid.Routes[1].AuthMode='None'}
        'origin' {$invalid.Routes[1].Address='https://attacker.test/v1/images/generations'}
        'path' {$invalid.Routes[1].Address='https://api.openai.com/v1/images/edits'}
        'resource' {$invalid.Routes[1].ResourceKey='absent'}
        'profile' {$invalid.Profiles[2].Key=$invalid.Profiles[1].Key}
    }
    Assert ((Resolve-Intelligence_OpenAI).Construct($invalid).Failure()) "invalid registration accepted: $change"
}
$bad=Plan;$bad.Config.Prompt|Add-Member -NotePropertyName stream -NotePropertyValue $true
Assert ($a.Invoke('OpenAI','SendMessage',$signal,$bad,$signal).Failure() -and $global:ImageRestCalls -eq $calls) 'stream true dispatched'
$bad=Plan;$bad.Config.Prompt|Add-Member -NotePropertyName stream -NotePropertyValue $null
Assert ($a.Invoke('OpenAI','SendMessage',$signal,$bad,$signal).Failure() -and $global:ImageRestCalls -eq $calls) 'null stream dispatched'
$oversize=Plan 'ArtGenerate' ([pscustomobject]@{model='fixture-image-generation';items=([int[]]::new(260000))})
$compact=$oversize.Config.Prompt|ConvertTo-Json -Depth 100 -Compress
$expanded=$oversize.Config.Prompt|ConvertTo-Json -Depth 100
Assert ([Text.Encoding]::UTF8.GetByteCount($compact) -lt 1MB -and [Text.Encoding]::UTF8.GetByteCount($expanded) -gt 1MB) 'size fixture does not straddle boundary'
Assert ($a.Invoke('OpenAI','SendMessage',$signal,$oversize,$signal).Failure() -and $global:ImageRestCalls -eq $calls) 'REST-sized body dispatched'
$nested=[pscustomobject]@{value='leaf'}
for($i=0;$i -lt 105;$i++) { $nested=[pscustomobject]@{next=$nested} }
$deep=Plan 'ArtGenerate' ([pscustomobject]@{model='fixture-image-generation';options=$nested})
Assert ($a.Invoke('OpenAI','SendMessage',$signal,$deep,$signal).Failure() -and $global:ImageRestCalls -eq $calls) 'depth overflow dispatched'
'OpenAI REST image send fixture: PASS'

}catch{$failure=@{Message=$_.Exception.Message;Exception=$_.Exception.ToString();Stack=$_.ScriptStackTrace};$global:W5bSourceChecks.Add(@{Id='Remaining.UnexpectedOrFailedAssertion';Pass=$false;Error=$failure})}
$bad=@($global:W5bSourceChecks|Where-Object {!$_.Pass}).Count
@{Pass=$global:W5bSourceChecks.Count-$bad;Fail=$bad;Total=$global:W5bSourceChecks.Count;Checks=@($global:W5bSourceChecks);Failure=$failure;SourceBodyNativeCompat=$true;SourceAmendment='577407BD7B5EE041A558EA8C4EA8BEFD7984A0A2B13502B56EC7278B540F59F8';NativeImplementationApplied=$false;ActualNetworkCalls=0}|ConvertTo-Json -Depth 20|Set-Content -LiteralPath "$OutputRoot/result.json" -Encoding utf8
Write-Host "Source.OpenAI.Amended $($global:W5bSourceChecks.Count-$bad)/$bad/$($global:W5bSourceChecks.Count)";if($bad){exit 1}