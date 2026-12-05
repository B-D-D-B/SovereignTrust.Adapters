param([ValidateSet('Source','Thin')][string]$Lane,[string]$Fixture,[string]$RunId,[string]$FoundationSelectionPacket,[string]$ExpectedAdapterHash,[string]$OutputRoot,[string]$AdapterPackageManifest)
$AdapterLayoutRepositoryRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../'))
$AdapterLayoutBuildRoot=if($env:ST_ADAPTER_LAYOUT_BUILD_ROOT){[IO.Path]::GetFullPath($env:ST_ADAPTER_LAYOUT_BUILD_ROOT)}else{Join-Path $AdapterLayoutRepositoryRoot '.artifacts/adapter-layout/Release'}
. ($AdapterLayoutRepositoryRoot+'/Tests/CSharp/Layout/AdapterSelection.ps1') -AdapterPackageManifest $AdapterPackageManifest
$ExpectedAdapterHash=(Get-LayoutEntry 'Queue' 'AzureStorageQueue').Sha256
$ErrorActionPreference='Stop';[void][IO.Directory]::CreateDirectory($OutputRoot)
. "$PSScriptRoot/../Data/Initialize-DataTestFoundation.ps1" -FoundationSelectionPacket $FoundationSelectionPacket
Import-LayoutShared
function global:W4EnvelopeNeed([bool]$value,[string]$message){if(-not$value){throw [InvalidOperationException]::new($message)}}
$records=@(Get-Content -LiteralPath $Fixture -Raw|ConvertFrom-Json -Depth 60|Where-Object Name -CEQ 'STTest-QueueHandle-Fixtures');W4EnvelopeNeed ($records.Count-eq1) 'Exact named existing fixture required';$fixtureRecord=$records[0]
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
$path=if($Lane-eq'Source'){Join-Path $PSScriptRoot 'SourceOracle/Queue_AzureStorageQueue.psm1'}else{Join-Path $repo 'Src/Queue/AzureStorageQueue/PowerShell.CSharp/Queue_AzureStorageQueue.psd1'}
$rootPath=[IO.Path]::ChangeExtension([IO.Path]::GetFullPath($path),'.psm1');$selected=@(Import-Module $path -Force -PassThru|Where-Object{[IO.Path]::GetFullPath($_.Path)-ceq$rootPath});W4EnvelopeNeed ($selected.Count-eq1) 'Exact root module cardinality';$module=$selected[0]
& $module {
 function script:Invoke-MappedAdapter {
  param($Adapter,$Activity,$Signal,$Plan,$ItemSignal)
  $f=$global:W4Envelope;$call=[ordered]@{Adapter=$Adapter;Activity=$Activity;ConductionSame=[object]::ReferenceEquals($Signal,$f.Conduction);ItemType=$ItemSignal.GetType().FullName;PointerType=$(if($ItemSignal.GetPointer()){$ItemSignal.GetPointer().GetType().FullName}else{$null})};$f.Calls.Add($call)
  W4EnvelopeNeed ($call.ConductionSame) 'Five-argument conduction identity'
  $reply=[SignalGraph.Signal]::Start('Owned.Envelope.Reply')
  switch($Adapter){
   'Session.System' {
    W4EnvelopeNeed ($Activity-ceq'RequestOrRegister'-and$Plan.Path-ceq('*.#.'+$f.Channel)) 'Exact session request route'
    $id=if($f.Mode-eq'WrongSession'){'wrong'}else{$f.Channel};$reply.SetResult([pscustomobject]@{Id=$id})|Out-Null;$reply.CreateGraph()|Out-Null;$f.Session=$reply;$f.SessionItem=$ItemSignal
   }
   'Condenser.Memory' {
    W4EnvelopeNeed ($Activity-ceq'Generate') 'Exact memory generation route'
    W4EnvelopeNeed ($ItemSignal.GetPointer()-is[SignalGraph.Graph]) 'Caller must create typed Graph before memory; no fixture replacement'
    $mapping=@($Plan.Steps);W4EnvelopeNeed ($mapping.Count-eq1-and$mapping[0].Adapter-ceq'Storage.Content'-and$mapping[0].Activity-ceq'Read'-and$mapping[0].Container-ceq'plans'-and$mapping[0].Resource-ceq($f.Resource+'.Json')-and$mapping[0].Path-ceq'C2Plan') 'Exact source-derived selected plan mapping'
    W4EnvelopeNeed ([object]::ReferenceEquals($ItemSignal.GetPointer().Grid['Session'],$f.Session)) 'Exact Session Signal registration'
    $f.Sent=$ItemSignal;$f.SessionRegistrationSame=$true
    if($f.Mode-eq'Filtered'){
     $value=$ItemSignal.GetJacket().GetResult();$sentData=$ItemSignal.GetPointer().Grid['Data'];$sessionData=$f.Session.GetPointer().Grid['Data']
     W4EnvelopeNeed ($sentData-is[SignalGraph.Signal]-and$sessionData-is[SignalGraph.Signal]) 'Public graph Data nodes must be Signals'
     W4EnvelopeNeed ([object]::ReferenceEquals($sentData.GetResult(),$value)-and[object]::ReferenceEquals($sessionData.GetResult(),$value)-and$value.Name-ceq'Owned') 'Same live filter object across jacket/graphs'
     $f.FilterReferenceSame=$true
    }
    if($f.Mode-eq'MemoryFailure'){return ($reply.LogCritical('Owned memory failure'))}
    if($f.Mode-ne'MissingPlan'){$ItemSignal.GetPointer().RegisterResultAsSignal('Plan',$f.SelectedPlan)|Out-Null}
    $reply.SetResult($true)|Out-Null
   }
   'Conduction.System' {
    W4EnvelopeNeed ($Activity-ceq'Invoke'-and[object]::ReferenceEquals($Plan,$f.SelectedPlan)-and[object]::ReferenceEquals($ItemSignal,$f.Session)) 'Selected plan and Session Signal passed by reference'
    if($f.Mode-eq'ConductionFailure'){return ($reply.LogCritical('Owned conduction failure'))}
    $f.Session.GetPointer().RegisterResultAsSignal('OwnedCompletion',$f.Marker)|Out-Null;$f.SelectedPlanReferenceSame=$true;$reply.SetResult($true)|Out-Null
   }
   default {throw "OFFLINE DENY unexpected envelope route $Adapter"}
  }
  return $reply
 }
}
function NewAdapter {
 if($Lane-eq'Source'){return (& $module {[Queue_AzureStorageQueue]::new()})}
 $owner=$module;$body={param($adapter,$activity,$conduction,$plan,$item)$result=&$owner {param($adapter,$activity,$conduction,$plan,$item)Invoke-MappedAdapter -Adapter $adapter -Activity $activity -Signal $conduction -Plan $plan -ItemSignal $item} $adapter $activity $conduction $plan $item;return ,$result}.GetNewClosure()
 $callback=$body-as('SovereignTrust.Adapters.Transport.MappedTransportInvocation'-as[type]);return (& $module {param($callback)[Queue_AzureStorageQueue]::new($null,$callback)} $callback)
}
$cases=[Collections.Generic.List[object]]::new();$failed=0
foreach($mode in @('Detail','Filtered','Default','False','WrongSession','MemoryFailure','MissingPlan','ConductionFailure','InvalidString','InvalidNull','Question','Unwrapped')){
 try{
  $inputText=$fixtureRecord.RunPathDetail.HandleOwnedPathMessage.MessageText.Replace('__RUN_ID__',$RunId)
  if($mode-eq'Question'){$inputText=$fixtureRecord.RejectUnsupportedRoute.HandleQuestionDetail.MessageText.Replace('__RUN_ID__',$RunId)}
  $payload=ConvertFrom-Json -InputObject $inputText -Depth 30;$channel=$payload.Result.channel.id;$resource=([string]$payload.Result.data.options[0].value-split'\.')[1]
  if($mode-eq'Filtered'){$payload.Result.data.options[0].value+='[Name="Owned"]';$inputText=ConvertTo-Json -InputObject $payload -Depth 30 -Compress}
  if($mode-eq'Unwrapped'){$inputText=ConvertTo-Json -InputObject $payload.Result -Depth 30 -Compress}
  $config=[pscustomobject]@{MessageText=$inputText;ResultDetail=$true};if($mode-eq'Default'){$config.PSObject.Properties.Remove('ResultDetail')};if($mode-eq'False'){$config.ResultDetail=$false};if($mode-eq'InvalidString'){$config.ResultDetail='false'};if($mode-eq'InvalidNull'){$config.ResultDetail=$null}
  $conduction=[SignalGraph.Signal]::Start('Owned.Envelope.Conduction');$item=[SignalGraph.Signal]::Start('Owned.Envelope.Item');$item.CreateGraph()|Out-Null;$item.SetResult([pscustomobject]@{})|Out-Null;$item.SetJacketResult([pscustomobject]@{})|Out-Null
  $marker=[object]::new();$plan=[pscustomobject]@{Config=$config};$before=ConvertTo-Json -InputObject $plan -Depth 40 -Compress
  $global:W4Envelope=[pscustomobject]@{Mode=$mode;Calls=[Collections.Generic.List[object]]::new();Conduction=$conduction;Channel=$channel;Resource=$resource;Session=$null;SessionItem=$null;Sent=$null;Marker=$marker;SelectedPlan=[pscustomobject]@{Name='Owned.Envelope.Plan';Phases=@([pscustomobject]@{Name='OwnedPhase';Steps=@([pscustomobject]@{Name='OwnedCompletion'})})};SessionRegistrationSame=$false;FilterReferenceSame=$false;SelectedPlanReferenceSame=$false}
  $adapter=NewAdapter;W4EnvelopeNeed (-not$adapter.Construct([pscustomobject]@{Addresses='https://offline.invalid/queue';Resource='owned/messages'}).Failure()) 'Actual class Construct'
  $result=$adapter.Invoke('Owned','HandleMessage',$conduction,$plan,$item)
  $expectedCalls=switch($mode){WrongSession{1}MemoryFailure{2}MissingPlan{2}ConductionFailure{3}InvalidString{0}InvalidNull{0}Question{0}Unwrapped{0}default{3}}
  $negative=$mode-in@('WrongSession','MemoryFailure','MissingPlan','ConductionFailure','InvalidString','InvalidNull','Question','Unwrapped')
  W4EnvelopeNeed ($global:W4Envelope.Calls.Count-eq$expectedCalls) 'Exact reached callback count'
  W4EnvelopeNeed ($result.Failure()-eq$negative) 'Source-defined failure/success outcome'
  if(-not$negative){
   W4EnvelopeNeed $result.HasResult() 'Positive result required'
   if($mode-in@('Detail','Filtered')){W4EnvelopeNeed ($result.GetResult().Route-ceq'path'-and$result.GetResult().SessionResolved-eq$true-and$result.GetResult().PlanLoaded-eq$true-and$result.GetResult().ConductionCompleted-eq$true) 'Actual expected detail object'}else{W4EnvelopeNeed ($result.GetResult().Result.channel.id-ceq$channel) 'Decoded Result wrapper preserved'}
   W4EnvelopeNeed ($global:W4Envelope.SessionRegistrationSame-and$global:W4Envelope.SelectedPlanReferenceSame) 'Live Session/selected plan references required'
   W4EnvelopeNeed ([object]::ReferenceEquals($global:W4Envelope.Session.GetPointer().Grid['OwnedCompletion'].GetResult(),$marker)) 'Owned completion marker reached public session graph'
   if($mode-eq'Filtered'){W4EnvelopeNeed $global:W4Envelope.FilterReferenceSame 'Filter graph identity'}
  }else{W4EnvelopeNeed (-not$result.HasResult()) 'Detail negatives must not manufacture result'}
  W4EnvelopeNeed ((ConvertTo-Json -InputObject $plan -Depth 40 -Compress)-ceq$before) 'Input plan/message nonmutation'
  $entry=@{Id=$mode;Pass=$true;Failure=$result.Failure();HasResult=$result.HasResult();Calls=@($global:W4Envelope.Calls);SessionRegistrationSame=$global:W4Envelope.SessionRegistrationSame;FilterReferenceSame=$global:W4Envelope.FilterReferenceSame;SelectedPlanReferenceSame=$global:W4Envelope.SelectedPlanReferenceSame;Result=$(if($result.HasResult()){$result.GetResult()}else{$null});Entries=@($result.Entries|ForEach-Object{@{Level=$_.Level;Message=$_.Message}});InputText=$inputText}
 }catch{$failed++;$entry=@{Id=$mode;Pass=$false;Error=$_.Exception.ToString();Stack=$_.ScriptStackTrace;Calls=@($global:W4Envelope.Calls)};Write-Host "FAIL Envelope.$mode $($_.Exception.Message)"}
 $cases.Add($entry);$entry|ConvertTo-Json -Depth 40|Set-Content -LiteralPath "$OutputRoot/$mode.json" -Encoding utf8
}
@{Lane=$Lane;Pass=$cases.Count-$failed;Fail=$failed;Total=$cases.Count;Cases=@($cases);Fixture=(Get-FileHash -LiteralPath $Fixture).Hash;RunId=$RunId;SourceBodyNativeCompatibility=($Lane-eq'Source');ProviderAcceptance=$false;ProviderCalls=0;AuthCalls=0;NetworkCalls=0}|ConvertTo-Json -Depth 50|Set-Content -LiteralPath "$OutputRoot/result.json" -Encoding utf8
Write-Host "Envelope $Lane $($cases.Count-$failed)/$failed/$($cases.Count)";if($failed){exit 1}
