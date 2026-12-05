param([ValidateSet('Discord','Queue','Satellite')][string]$Case,[ValidateSet('Characterize','Parity')][string]$Mode='Characterize',[string]$FoundationSelectionPacket,[string]$OutputRoot,[string]$GuardManifest,[ValidateSet('Source','Thin')][string]$Lane='Source',[string]$ExpectedAdapterHash,[string]$AdapterPackageManifest)
$AdapterLayoutRepositoryRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../'))
$AdapterLayoutBuildRoot=if($env:ST_ADAPTER_LAYOUT_BUILD_ROOT){[IO.Path]::GetFullPath($env:ST_ADAPTER_LAYOUT_BUILD_ROOT)}else{Join-Path $AdapterLayoutRepositoryRoot '.artifacts/adapter-layout/Release'}
. ($AdapterLayoutRepositoryRoot+'/Tests/CSharp/Layout/AdapterSelection.ps1') -AdapterPackageManifest $AdapterPackageManifest
$ExpectedAdapterHash=(Get-LayoutEntry (@{Discord='Network';Queue='Queue';Satellite='Satellite'}[$Case]) (@{Discord='DiscordBot';Queue='AzureStorageQueue';Satellite='AzureApplicationInsights'}[$Case])).Sha256
$ErrorActionPreference='Stop';[void][IO.Directory]::CreateDirectory($OutputRoot)
. "$PSScriptRoot/../Data/Initialize-DataTestFoundation.ps1" -FoundationSelectionPacket $FoundationSelectionPacket
Import-LayoutShared
function global:Invoke-CondenserAdapter {throw 'OFFLINE DENY unexpected condenser'}
$names=@{Discord='Network_DiscordBot';Queue='Queue_AzureStorageQueue';Satellite='Satellite_AzureApplicationInsights'};$name=$names[$Case]
$modulePath=if($Lane-eq'Source'){Join-Path $PSScriptRoot "SourceOracle/$name.psm1"}else{$sub=@{Discord='Network/DiscordBot';Queue='Queue/AzureStorageQueue';Satellite='Satellite/AzureApplicationInsights'};Join-Path (Join-Path $PSScriptRoot '../../..') "Src/$($sub[$Case])/PowerShell.CSharp/$name.psd1"};$rootModulePath=[IO.Path]::ChangeExtension([IO.Path]::GetFullPath($modulePath),'.psm1');$module=@(Import-Module $modulePath -Force -PassThru|Where-Object{[IO.Path]::GetFullPath($_.Path)-ceq[IO.Path]::GetFullPath($rootModulePath)})
if($module.Count-ne1){throw 'Exactly source root module required'};$module=$module[0]
$script:observations=[Collections.Generic.List[object]]::new();$script:failed=0
function Need([bool]$condition,[string]$message){if(-not$condition){throw [InvalidOperationException]::new($message)}}
function global:Snap($value,[int]$depth=0){
 if($depth-gt10){throw 'Synthetic snapshot depth exceeded'}
 if($null-eq$value){return $null};if($value-is[string]-or$value.GetType().IsValueType){return $value}
 if($value-is[SignalGraph.Signal]){return [ordered]@{NativeSignal=$value.Name;HasResult=$value.HasResult();Failure=$value.Failure()}}
 if($value-is[System.Xml.XmlNode]){return [ordered]@{Xml=$value.OuterXml}}
 if($value-is[Collections.IDictionary]){$d=[ordered]@{};foreach($k in $value.Keys){$d[[string]$k]=Snap $value[$k] ($depth+1)};return $d}
 if($value-is[Collections.IEnumerable]){$l=[Collections.Generic.List[object]]::new();foreach($x in $value){$l.Add((Snap $x ($depth+1)))};return ,$l.ToArray()}
 $d=[ordered]@{};foreach($p in $value.PSObject.Properties){$d[$p.Name]=Snap $p.Value ($depth+1)};return $d
}
function Outcome([SignalGraph.Signal]$s){$raw=$s.GetResult();return [ordered]@{Type=$s.GetType().FullName;Failure=$s.Failure();Success=$s.Success();HasResult=$s.HasResult();ResultType=$(if($null-ne$raw){$raw.GetType().FullName}else{$null});Result=(Snap $raw);Entries=@($s.Entries|ForEach-Object{@{Level=[string]$_.Level;Message=$_.Message;Tags=@($_.Tags)}})}}
function SignalResult($value){$s=[SignalGraph.Signal]::Start('W4.Synthetic.Return');[void]$s.SetResult($value);return ,$s}
function NewState([string]$activity){
 $global:W4Fixture=[pscustomobject]@{Calls=[Collections.Generic.List[object]]::new();RestResponse=[pscustomobject]@{id='response'};Body='{"name":"synthetic"}';Behavior='Success';Activity=$activity;Handled=[pscustomobject]@{ItemsReceived=1L;ItemsAccepted=1L;Result=$true};OmitHandled=$false;CachedPlan=[pscustomobject]@{Name='Synthetic';Phases=@()};SessionId='channel';SelectedPlan=[pscustomobject]@{Name='Synthetic';Phases=@()};Conduction=$null;Item=$null;Path='Body'}
}
& $module {
 function script:Invoke-MappedAdapter {
  param($Adapter,$Activity,$Signal,$Plan,$ItemSignal)
  $st=$global:W4Fixture;$st.Calls.Add([ordered]@{Kind='Mapped';Adapter=$Adapter;Activity=$Activity;Plan=(Snap $Plan);ConductionSame=[object]::ReferenceEquals($Signal,$st.Conduction);ItemSame=[object]::ReferenceEquals($ItemSignal,$st.Item)})
  $s=[SignalGraph.Signal]::Start('W4.Synthetic.Mapped');if($st.Behavior-eq'Throw'){throw [InvalidOperationException]::new('Synthetic callback exception')};if($st.Behavior-eq'Failure'){return $s.LogCritical('Synthetic callback failed')};if($st.Behavior-eq'NoResult'){return $s}
  switch($Adapter){
   'Condenser.Rest'{[void]$s.SetResult($st.RestResponse)}
   'Token.Memory'{[void]$s.SetResult($st.Body)}
   'Session.System'{[void]$s.SetResult([pscustomobject]@{Id=$st.SessionId})}
   'Condenser.Memory'{$ItemSignal.GetPointer().RegisterResultAsSignal('Plan',$st.SelectedPlan)|Out-Null;[void]$s.SetResult($true)}
   'Conduction.System'{[void]$s.SetResult($true)}
   default {throw "OFFLINE DENY unexpected mapped route $Adapter"}
  };return $s
 }
 function script:Invoke-CondenserAdapter {
  param($Slot,$Activity,$Signal,$Plan,$ItemSignal)
  $st=$global:W4Fixture;$st.Calls.Add([ordered]@{Kind='Condenser';Adapter=$Slot;Activity=$Activity;Plan=(Snap $Plan);ConductionSame=[object]::ReferenceEquals($Signal,$st.Conduction);ItemSame=[object]::ReferenceEquals($ItemSignal,$st.Item)})
  $s=[SignalGraph.Signal]::Start('W4.Synthetic.Condenser');if($st.Behavior-eq'Throw'){throw [InvalidOperationException]::new('Synthetic callback exception')};if($st.Behavior-eq'Failure'){return $s.LogCritical('Synthetic callback failed')}
  if($Slot-eq'Token'-and$Activity-eq'Parse'){[void]$s.SetResult($st.CachedPlan)}elseif($Slot-eq'Conduction'-and$Activity-eq'ST'){if(-not$st.OmitHandled){$ItemSignal.GetPointer().RegisterResultAsSignal("TelemetryHandled_$($st.Activity)",$st.Handled)|Out-Null};[void]$s.SetResult($true)}else{throw 'OFFLINE DENY unexpected condenser route'};return $s
 }
}
function Adapter {
 if($Lane-eq'Source'){return (& $module {param($family)switch($family){Discord{[Network_DiscordBot]::new()}Queue{[Queue_AzureStorageQueue]::new()}Satellite{[Satellite_AzureApplicationInsights]::new()}}} $Case)}
 $selectedModule=$module
 $mappedBody={param($adapter,$activity,$conduction,$plan,$item)$answer=&$selectedModule {param($adapter,$activity,$conduction,$plan,$item) Invoke-MappedAdapter -Adapter $adapter -Activity $activity -Signal $conduction -Plan $plan -ItemSignal $item} $adapter $activity $conduction $plan $item;return ,$answer}.GetNewClosure()
 $condenserBody={param($slot,$activity,$conduction,$plan,$item)$answer=&$selectedModule {param($slot,$activity,$conduction,$plan,$item) Invoke-CondenserAdapter -Slot $slot -Activity $activity -Signal $conduction -Plan $plan -ItemSignal $item} $slot $activity $conduction $plan $item;return ,$answer}.GetNewClosure()
 $mapped=$mappedBody-as('SovereignTrust.Adapters.Transport.MappedTransportInvocation'-as[type]);$condenser=$condenserBody-as('SovereignTrust.Adapters.Transport.CondenserTransportInvocation'-as[type]);Need ($null-ne$mapped-and$null-ne$condenser) 'Typed host dispatch required'
 return (& $module {param($family,$mapped,$condenser)switch($family){Discord{[Network_DiscordBot]::new($null,$mapped)}Queue{[Queue_AzureStorageQueue]::new($null,$mapped)}Satellite{[Satellite_AzureApplicationInsights]::new($null,$mapped,$condenser)}}} $Case $mapped $condenser)
}
function Observe([string]$id,[scriptblock]$body){
 try{$value=&$body;$entry=[ordered]@{Id=$id;Pass=$true;Observation=$value};$script:observations.Add($entry);$entry|ConvertTo-Json -Depth 30|Set-Content -LiteralPath (Join-Path $OutputRoot ($id+'.json')) -Encoding utf8}
 catch{$script:failed++;$entry=[ordered]@{Id=$id;Pass=$false;Error=$_.Exception.ToString();Stack=$_.ScriptStackTrace};$script:observations.Add($entry);$entry|ConvertTo-Json -Depth 12|Set-Content -LiteralPath (Join-Path $OutputRoot ($id+'.json')) -Encoding utf8;Write-Host "FAIL $id $($_.Exception)";Write-Host $_.ScriptStackTrace}
}
function RunCase([string]$id,[string]$activity,$config,$itemValue,$jacket,[scriptblock]$setup=$null){
 Observe $id {
  NewState $activity;$adapter=Adapter;$construct=$adapter.Construct($jacket);Need (-not$construct.Failure()) 'Owned legacy Construct must succeed';$c=[SignalGraph.Signal]::Start('W4.Conduction');$i=[SignalGraph.Signal]::Start('W4.Item');$i.CreateGraph()|Out-Null;[void]$i.SetResult($itemValue);[void]$i.SetJacketResult($itemValue);$global:W4Fixture.Conduction=$c;$global:W4Fixture.Item=$i
  if($setup){&$setup $adapter $i};$plan=[pscustomobject]@{Config=$config;Path=$global:W4Fixture.Path;Visibilitytimeout=10};$before=Snap $plan;$out=$adapter.Invoke('Owned',$activity,$c,$plan,$i)
  Need ($out-is[SignalGraph.Signal]) 'Actual class must return native Signal';if($id-ceq'Handle.ExplicitResultPath'){Need ([object]::ReferenceEquals($out.GetResult(),$i.GetResult().Body)) 'Explicit result path must preserve live object identity'};if($id-ceq'Handle.BarePathCounterfactual'){Need (-not$out.HasResult()) 'Bare path counterfactual must remain unresolved'};[ordered]@{Outcome=(Outcome $out);Calls=@($global:W4Fixture.Calls);PlanBefore=$before;PlanAfter=(Snap $plan);ItemResult=(Snap($i.GetResult()));SignalType=$adapter.Signal.GetType().FullName}
 }
}
$discord=[pscustomobject]@{Addresses='https://offline.invalid/discord';Resource='synthetic-public-token'};$queue=[pscustomobject]@{Addresses='https://offline.invalid/queue';Resource='owned/messages'};$satellite=[pscustomobject]@{Addresses='https://offline.invalid/telemetry';PlanTokens=[pscustomobject]@{EmitEntries='Entries';EmitSignal='Signal'}}
Observe 'ConstructorTypes' {$a=Adapter;$bad=$a.Construct($null);[ordered]@{Type=$a.GetType().FullName;NullConstruct=(Outcome $bad)}}
if($Case-eq'Discord'){
 foreach($length in @(0,1,2000,2001,4000)){RunCase "SendMessage.$length" 'SendMessage' ([pscustomobject]@{Content=('a'*$length)}) ([pscustomobject]@{Id='channel'}) $discord}
 RunCase 'SendFailure' 'SendMessage' ([pscustomobject]@{Content=('b'*2001)}) ([pscustomobject]@{Id='channel'}) $discord {$global:W4Fixture.Behavior='Failure'}
 RunCase 'SendThrow' 'SendMessage' ([pscustomobject]@{Content='b'}) ([pscustomobject]@{Id='channel'}) $discord {$global:W4Fixture.Behavior='Throw'}
 $attachment=Join-Path $OutputRoot 'attachment.txt';[IO.File]::WriteAllText($attachment,'owned-synthetic')
 RunCase 'SendFile' 'SendFile' ([pscustomobject]@{Content='caption';FullPath=$attachment}) ([pscustomobject]@{Id='channel'}) $discord
 RunCase 'ReadBatch' 'ReadBatch' ([pscustomobject]@{PollUntilResponse=$false;MessageLimit=2;PollingDelayMS=1}) ([pscustomobject]@{Id='channel'}) $discord {$global:W4Fixture.RestResponse=@([pscustomobject]@{id='a'},[pscustomobject]@{id='b'})}
 RunCase 'HandleMessage' 'HandleMessage' ([pscustomobject]@{}) ([pscustomobject]@{Id='channel'}) $discord
 Observe 'SplitContent' {$a=Adapter;[ordered]@{EmptyBadWidth=@($a.SplitContent('',0));Chunks=@($a.SplitContent('abcde',2));InvalidWidth=$(try{$a.SplitContent('abc',0)|Out-Null;'NO_THROW'}catch{$_.Exception.GetType().FullName})}}
}
if($Case-eq'Queue'){
 foreach($activity in @('ReadBatch','PeekBatch')){RunCase $activity $activity ([pscustomobject]@{PeekDepth=2}) ([pscustomobject]@{}) $queue {$global:W4Fixture.RestResponse='<QueueMessagesList><QueueMessage><MessageId>one</MessageId><PopReceipt>p+/=</PopReceipt><MessageText>YQ==</MessageText></QueueMessage></QueueMessagesList>'}}
 RunCase 'ReadEmpty' 'ReadBatch' ([pscustomobject]@{}) ([pscustomobject]@{}) $queue {$global:W4Fixture.RestResponse='<QueueMessagesList />'}
 RunCase 'ReadMalformed' 'ReadBatch' ([pscustomobject]@{}) ([pscustomobject]@{}) $queue {$global:W4Fixture.RestResponse='not xml'}
 RunCase 'WriteItem' 'WriteItem' ([pscustomobject]@{MessageText='hello'}) ([pscustomobject]@{}) $queue {$global:W4Fixture.RestResponse='<QueueMessagesList><QueueMessage><MessageId>one</MessageId><PopReceipt>p</PopReceipt></QueueMessage></QueueMessagesList>'}
 RunCase 'AckItem' 'AckItem' ([pscustomobject]@{MessageId='one';PopReceipt='p+/='}) ([pscustomobject]@{}) $queue
 RunCase 'DeferItem' 'DeferItem' ([pscustomobject]@{}) ([pscustomobject]@{MessageId='one';PopReceipt='p'}) $queue
 foreach($route in @('','direction','question','unknown')){$message=[pscustomobject]@{channel=[pscustomobject]@{id='channel';type=0};id='interaction';data=[pscustomobject]@{options=@([pscustomobject]@{name=$route;value='a.b'})};member=[pscustomobject]@{user=[pscustomobject]@{id='user';global_name='Owned';username='owned'}}};RunCase "Handle.$($route ?? 'none')" 'HandleMessage' ([pscustomobject]@{MessageText=($message|ConvertTo-Json -Depth 10 -Compress)}) ([pscustomobject]@{}) $queue}
 Observe 'PathParser' {$a=Adapter;[ordered]@{Bracket=(Snap($a.ParsePathWithOptionalFilter('Enroll[Name="A B",Type=Json]')));Dash=(Snap($a.ParsePathWithOptionalFilter('Enroll -Name "A B" -Type Json')));Invalid=$(try{$a.ConvertKvpBlockToObject('Name=')|Out-Null;'NO_THROW'}catch{$_.Exception.GetType().FullName})}}
}
if($Case-eq'Satellite'){
 RunCase 'EmitSignalFull' 'EmitSignalFull' ([pscustomobject]@{}) ([pscustomobject]@{}) $satellite {param($a,$i)$i.LogInformation('Owned entry')|Out-Null}
 foreach($activity in @('EmitEntries','EmitSignal')){RunCase $activity $activity ([pscustomobject]@{}) ([pscustomobject]@{}) $satellite}
 RunCase 'EmitMissingHandled' 'EmitSignal' ([pscustomobject]@{}) ([pscustomobject]@{}) $satellite {$global:W4Fixture.OmitHandled=$true}
 foreach($body in @('{"name":"x"}','[{"name":"x"},{"name":"y"}]','[]','false','[1]','bad')){RunCase ('Send.'+[string]$script:observations.Count) 'SendMessage' ([pscustomobject]@{CountKey='OwnedCount'}) ([pscustomobject]@{}) $satellite {$global:W4Fixture.Body=$body}}
 RunCase 'HandleResponse' 'HandleResponse' ([pscustomobject]@{RawResponse='{"itemsReceived":2,"itemsAccepted":2,"errors":[]}';ItemsSent=2;HandledResultKey='OwnedHandled'}) ([pscustomobject]@{}) $satellite
 RunCase 'HandlePartial' 'HandleResponse' ([pscustomobject]@{RawResponse=[pscustomobject]@{itemsReceived=2L;itemsAccepted=1L;errors=@([pscustomobject]@{index=1;statusCode=400;message='Synthetic rejection'})};ItemsSent=2L;HandledResultKey='OwnedHandled'}) ([pscustomobject]@{}) $satellite
 RunCase 'HandleBadCount' 'HandleResponse' ([pscustomobject]@{RawResponse=[pscustomobject]@{itemsReceived='2';itemsAccepted=1L};ItemsSent=2L;HandledResultKey='OwnedHandled'}) ([pscustomobject]@{}) $satellite
}
if($Case-eq'Discord'){
 RunCase 'Handle.ExplicitResultPath' 'HandleMessage' ([pscustomobject]@{}) ([pscustomobject]@{Body=[pscustomobject]@{Name='owned'}}) $discord {$global:W4Fixture.Path='@.Body'}
 RunCase 'Handle.BarePathCounterfactual' 'HandleMessage' ([pscustomobject]@{}) ([pscustomobject]@{Body=[pscustomobject]@{Name='owned'}}) $discord {$global:W4Fixture.Path='Body'}
}
if($Case-eq'Queue'){
 $message=[pscustomobject]@{channel=[pscustomobject]@{id='channel';type=0};id='interaction';data=[pscustomobject]@{options=@([pscustomobject]@{name='path';value='owned.plan.Enroll[Name="A B"]'})};member=[pscustomobject]@{user=[pscustomobject]@{id='user';global_name='Owned';username='owned'}}}
 RunCase 'Handle.PathDetail' 'HandleMessage' ([pscustomobject]@{MessageText=($message|ConvertTo-Json -Depth 10 -Compress);ResultDetail=$true}) ([pscustomobject]@{}) $queue
 RunCase 'Handle.PathWrongSession' 'HandleMessage' ([pscustomobject]@{MessageText=($message|ConvertTo-Json -Depth 10 -Compress);ResultDetail=$true}) ([pscustomobject]@{}) $queue {$global:W4Fixture.SessionId='wrong'}
 RunCase 'Ack.JacketFallback' 'AckItem' ([pscustomobject]@{}) ([pscustomobject]@{MessageId='one';PopReceipt='p+/='}) $queue
}
if($Case-eq'Satellite'){
 RunCase 'Emit.ClearPriorHandled' 'EmitSignal' ([pscustomobject]@{}) ([pscustomobject]@{}) $satellite {param($a,$i)$i.GetPointer().RegisterResultAsSignal('TelemetryHandled_EmitSignal',[pscustomobject]@{Result=$false})|Out-Null}
}
$result=[ordered]@{Family=$Case;Mode=$Mode;Pass=$script:observations.Count-$script:failed;Fail=$script:failed;Total=$script:observations.Count;Observations=@($script:observations);SourceBodyNativeCompatibility=($Lane-eq'Source');Lane=$Lane;OriginalFoundationBackendParity=$false;ProviderCalls=0;NetworkCalls=0;AuthCalls=0;SourceHash=(Get-FileHash -LiteralPath $modulePath).Hash;NativeSignalAssembly=[SignalGraph.Signal].Assembly.FullName}
$result|ConvertTo-Json -Depth 45|Set-Content -LiteralPath (Join-Path $OutputRoot 'result.json') -Encoding utf8;Write-Host "$Case $($result.Pass)/$($result.Fail)/$($result.Total)";if($script:failed){exit 1}
