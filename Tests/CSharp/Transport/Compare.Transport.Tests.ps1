param([string]$ReceiptRoot,[string]$OutputRoot)
$ErrorActionPreference='Stop';[void][IO.Directory]::CreateDirectory($OutputRoot);$rows=[Collections.Generic.List[object]]::new()
function Need([bool]$value,[string]$message){if(-not$value){throw $message}}
function Check([string]$id,[scriptblock]$body){try{&$body|Out-Null;$rows.Add(@{Id=$id;Pass=$true})}catch{$rows.Add(@{Id=$id;Pass=$false;Error=$_.Exception.ToString()});Write-Host "FAIL $id $($_.Exception.Message)"}}
function ElementsEqual([Text.Json.JsonElement]$a,[Text.Json.JsonElement]$b){
 if($a.ValueKind-ne$b.ValueKind){return $false}
 switch([string]$a.ValueKind){
  Object {$left=[Collections.Generic.Dictionary[string,Text.Json.JsonElement]]::new([StringComparer]::Ordinal);$right=[Collections.Generic.Dictionary[string,Text.Json.JsonElement]]::new([StringComparer]::Ordinal);foreach($p in $a.EnumerateObject()){$left.Add($p.Name,$p.Value)};foreach($p in $b.EnumerateObject()){$right.Add($p.Name,$p.Value)};if($left.get_Count()-ne$right.get_Count()){return $false};foreach($key in $left.get_Keys()){if(-not$right.ContainsKey($key)-or-not(ElementsEqual $left[$key] $right[$key])){return $false}};return $true}
  Array {if($a.GetArrayLength()-ne$b.GetArrayLength()){return $false};$left=@($a.EnumerateArray());$right=@($b.EnumerateArray());for($i=0;$i-lt$left.Count;$i++){if(-not(ElementsEqual $left[$i] $right[$i])){return $false}};return $true}
  String {return [string]::Equals($a.GetString(),$b.GetString(),[StringComparison]::Ordinal)}
  Number {return [string]::Equals($a.GetRawText(),$b.GetRawText(),[StringComparison]::Ordinal)}
  default {return $a.GetRawText()-ceq$b.GetRawText()}
 }
}
function EqualJson([string]$a,[string]$b){$left=[Text.Json.JsonDocument]::Parse($a);$right=[Text.Json.JsonDocument]::Parse($b);try{return ElementsEqual $left.RootElement $right.RootElement}finally{$left.Dispose();$right.Dispose()}}
Check 'Control.ObjectOrder' {Need (EqualJson '{"a":1,"b":[false,null]}' '{"b":[false,null],"a":1}') 'Object order only'}
Check 'Control.KeyCase' {Need (-not(EqualJson '{"a":1}' '{"A":1}')) 'Key case preserved'}
Check 'Control.MissingNull' {Need (-not(EqualJson '{"a":null}' '{}')) 'Missing differs from null'}
Check 'Control.ArrayOrder' {Need (-not(EqualJson '[1,2]' '[2,1]')) 'Array order preserved'}
Check 'Control.ScalarType' {Need (-not(EqualJson '1' '"1"')) 'Scalar type preserved'}
Check 'Control.LexicalNumber' {Need (-not(EqualJson '1' '1.0')) 'Lexical numeric distinction preserved'}
Check 'Control.DictionaryCollision' {Need (EqualJson '{"Count":2,"Keys":["a"],"Values":false}' '{"Values":false,"Keys":["a"],"Count":2}') 'Collision keys retained';Need (-not(EqualJson '{"Count":2}' '{"Count":3}')) 'Changed collision rejected'}
foreach($pair in @(@('Discord','Source.Discord','Thin.Discord'),@('Queue','Source.Queue','Thin.Queue'),@('Satellite','Source.Satellite','Thin.Satellite'))){Check ($pair[0]+'.RequiredSourceThin'){
 $sourcePath=Join-Path $ReceiptRoot "$($pair[1])/cases/result.json";$thinPath=Join-Path $ReceiptRoot "$($pair[2])/cases/result.json";Need ((Test-Path -LiteralPath $sourcePath)-and(Test-Path -LiteralPath $thinPath)) 'Required current lane missing';$source=Get-Content -LiteralPath $sourcePath -Raw|ConvertFrom-Json -AsHashtable -Depth 70;$thin=Get-Content -LiteralPath $thinPath -Raw|ConvertFrom-Json -AsHashtable -Depth 70;Need ($source.Fail-eq0-and$thin.Fail-eq0) 'Required lane has failed observations';Need ($source.Observations.Count-eq$thin.Observations.Count) 'Observation cardinality'
 for($i=0;$i-lt$source.Observations.Count;$i++){$a=$source.Observations[$i];$b=$thin.Observations[$i];Need ($a.Id-ceq$b.Id) 'Case identity/order';$left=$a.Observation;$right=$b.Observation
  if($pair[0]-ceq'Discord'-and$a.Id-ceq'SendFile'){
   Need (@($left.Calls).Count-eq1-and@($right.Calls).Count-eq1) 'Exact attachment single-call roles required'
   $lc=$left.Calls[0];$rc=$right.Calls[0]
   foreach($c in @($lc,$rc)){Need ($c.Kind-ceq'Mapped'-and$c.Adapter-ceq'Condenser.Rest'-and$c.Activity-ceq'Post'-and$c.ConductionSame-eq$true-and$c.ItemSame-eq$true) 'Exact owned SendFile callback/context role'}
   $sp=[IO.Path]::GetFullPath((Join-Path $ReceiptRoot 'Source.Discord/cases/attachment.txt'));$tp=[IO.Path]::GetFullPath((Join-Path $ReceiptRoot 'Thin.Discord/cases/attachment.txt'))
   foreach($spec in @(@($lc,$sp),@($rc,$tp))){$c=$spec[0];$path=$spec[1];Need ($c.Plan.Config.Contains('AttachmentPath')-and$c.Plan.Config.Form.Contains('files[0]')) 'Named attachment fields required';Need ([string]::Equals($c.Plan.Config['AttachmentPath'],$path,[StringComparison]::Ordinal)-and[string]::Equals($c.Plan.Config.Form['files[0]'],$path,[StringComparison]::Ordinal)) 'Exact per-lane owned attachment fields required';$file=Get-Item -LiteralPath $path -Force;Need (-not($file.Attributes-band[IO.FileAttributes]::ReparsePoint)) 'Ordinary owned attachment only'}
   $sf=Get-Item -LiteralPath $sp -Force;$tf=Get-Item -LiteralPath $tp -Force
   Need ($sf.Length-eq$tf.Length-and(Get-FileHash -LiteralPath $sp).Hash-ceq(Get-FileHash -LiteralPath $tp).Hash) 'Source/thin attachment byte identity required'
   # Only these two already-proven role fields are rebound in this parsed comparison copy; raw lane receipts remain unchanged.
   $rc.Plan.Config['AttachmentPath']=$sp;$rc.Plan.Config.Form['files[0]']=$sp
  }
  if($left.Contains('Outcome')){foreach($key in @('Failure','Success','HasResult','Result')){Need (EqualJson (ConvertTo-Json -InputObject $left.Outcome[$key] -Depth 60 -Compress) (ConvertTo-Json -InputObject $right.Outcome[$key] -Depth 60 -Compress)) ('Output mismatch '+$a.Id+'/'+$key)};Need (EqualJson (ConvertTo-Json -InputObject @($left.Outcome.Entries|ForEach-Object{$_.Level}) -Compress) (ConvertTo-Json -InputObject @($right.Outcome.Entries|ForEach-Object{$_.Level}) -Compress)) ('Failure levels mismatch '+$a.Id);Need (EqualJson (ConvertTo-Json -InputObject $left.Calls -Depth 60 -Compress) (ConvertTo-Json -InputObject $right.Calls -Depth 60 -Compress)) ('Request/context mismatch '+$a.Id)}
 }
}}
Check 'Queue.WrappedRequiredSourceThin' {
 $left=Get-Content -LiteralPath "$ReceiptRoot/02-Queue.SourceEnvelope/cases/result.json" -Raw|ConvertFrom-Json -AsHashtable -Depth 70
 $right=Get-Content -LiteralPath "$ReceiptRoot/Thin.QueueEnvelope/cases/result.json" -Raw|ConvertFrom-Json -AsHashtable -Depth 70
 Need ($left.Fail-eq0-and$right.Fail-eq0-and$left.Total-eq12-and$right.Total-eq12) 'Both complete current envelope lanes required'
 for($i=0;$i-lt12;$i++){$a=$left.Cases[$i];$b=$right.Cases[$i];foreach($key in @('Id','Pass','Failure','HasResult','Result','Calls','SessionRegistrationSame','FilterReferenceSame','SelectedPlanReferenceSame')){Need (EqualJson (ConvertTo-Json -InputObject $a[$key] -Depth 60 -Compress) (ConvertTo-Json -InputObject $b[$key] -Depth 60 -Compress)) ('Wrapped Queue mismatch '+$a.Id+'/'+$key)}}
}
$bad=@($rows|Where-Object{-not$_.Pass}).Count;@{Pass=$rows.Count-$bad;Fail=$bad;Total=$rows.Count;Checks=@($rows);Oracle='Ordinal keys, JSON object order only; strict scalar/null/array/cardinality and lexical number; result/failure/request/context fields selected explicitly';Limits='Raw CLR container/PowerShell exception wrapper types and full diagnostic messages retained per lane, not asserted identical by JSON comparison; pure native typed cases separately assert type/ref semantics';NoBusinessExecution=$true}|ConvertTo-Json -Depth 12|Set-Content -LiteralPath "$OutputRoot/result.json" -Encoding utf8;Write-Host "Compare $($rows.Count-$bad)/$bad/$($rows.Count)";if($bad){exit 1}
