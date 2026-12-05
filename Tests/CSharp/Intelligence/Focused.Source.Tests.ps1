param([string]$RepositoryRoot,[string]$SelectionPacket,[string]$FixtureCliPath,[string]$ResourceRoot,[string]$OutputRoot)
. "$PSScriptRoot/Initialize-IntelligenceTestFoundation.ps1" -SelectionPacket $SelectionPacket -OutputRoot $OutputRoot -ResourceRoot $ResourceRoot
$checks=[Collections.Generic.List[object]]::new();$facts=[Collections.Generic.List[object]]::new()
function Need($v,$m){if(!$v){throw $m}}
function Check($id,[scriptblock]$body){try{& $body|Out-Null;$checks.Add(@{Id=$id;Pass=$true})}catch{$checks.Add(@{Id=$id;Pass=$false;Error=$_.Exception.ToString();Stack=$_.ScriptStackTrace})};$checks|ConvertTo-Json -Depth 20|Set-Content -LiteralPath "$OutputRoot/checks.json"}
function Fact($id,$s){$facts.Add(@{Id=$id;Failure=$s.Failure();HasResult=$s.HasResult();ResultType=$(if($s.HasResult() -and $null -ne $s.GetResult()){$s.GetResult().GetType().FullName}else{$null});Errors=@($s.Entries|Where-Object {$_.Level -eq 'Critical'}|ForEach-Object Message)});$facts|ConvertTo-Json -Depth 15|Set-Content -LiteralPath "$OutputRoot/observations.json"}
$openPath="$PSScriptRoot/SourceOracle/OpenAI/Intelligence_OpenAI.psm1";$codexPath="$PSScriptRoot/SourceOracle/CodexCLI/Intelligence_CodexCLI.psm1"
$om=Import-Module -Name $openPath -PassThru -Force;$cm=Import-Module -Name $codexPath -PassThru -Force
function O {return [pscustomobject]@{SchemaVersion=2;Resource=@([pscustomobject]@{Key='key';Credentials='synthetic'});Routes=@([pscustomobject]@{Key='text';ApiKind='OpenAIResponses';Address='https://api.openai.com/v1/responses';ResourceKey='key';AuthMode='ApiKey'});Profiles=@([pscustomobject]@{Key='default';RouteKey='text';Model='fixture';IsDefault=$true})}}
foreach($kind in 'Resource','Route','Profile','CaseDistinct','WrongCaseReference','OrdinalLowerField','InsensitiveLowerField'){
 Check "OpenAI.$kind" {
  $o=O;$fail=$true
  switch($kind){
   Resource{$o.Resource+=([pscustomobject]@{Key='key';Credentials='other'})}
   Route{$o.Routes+=([pscustomobject]@{Key='text';ApiKind='OpenAIResponses';Address='https://api.openai.com/v1/responses';ResourceKey='key';AuthMode='ApiKey'})}
   Profile{$o.Profiles+=([pscustomobject]@{Key='default';RouteKey='text';Model='fixture';IsDefault=$false})}
   CaseDistinct{$o.Resource+=([pscustomobject]@{Key='KEY';Credentials='other'});$o.Routes+=([pscustomobject]@{Key='TEXT';ApiKind='OpenAIResponses';Address='https://api.openai.com/v1/responses';ResourceKey='KEY';AuthMode='ApiKey'});$o.Profiles+=([pscustomobject]@{Key='DEFAULT';RouteKey='TEXT';Model='fixture';IsDefault=$false});$fail=$false}
   WrongCaseReference{$o.Profiles[0].RouteKey='TEXT'}
   OrdinalLowerField{$d=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal);$d.Add('key','key');$d.Add('Credentials','synthetic');$o.Resource=[object[]]@($d)}
   InsensitiveLowerField{$o.Resource=[object[]]@(@{key='key';Credentials='synthetic'});$fail=$false}
  }
  $before=ConvertTo-Json -InputObject $o -Depth 30 -Compress;$s=& $om {param($o)Resolve-OpenAIV2Settings $o|Select-Object -Last 1} $o;Fact "OpenAI.$kind" $s
  Need ($s.Failure() -eq $fail) 'Source OpenAI contract';Need ($before -ceq (ConvertTo-Json -InputObject $o -Depth 30 -Compress)) 'No mutation'
 }
}
$workspace=Join-Path $ResourceRoot 'workspace';[void][IO.Directory]::CreateDirectory($workspace)
function J($caseHome){return [pscustomobject]@{DefaultModelKey='fixture';Profiles=@([pscustomobject]@{ModelKey='fixture';Model='fixture';ReasoningEffort='medium'});CodexCLI=[pscustomobject]@{ExecutablePath=$FixtureCliPath;Workspace=$workspace;AuthenticationMode='Saved';CodexHome=$caseHome;TimeoutSeconds=2;MaxFinalBytes=4096}}}
foreach($kind in 'Empty','Hooks','EmptyPlugins','PluginFile','AllowedExtensions','WrongExtensionType','NullExtension'){
 Check "Saved.$kind" {
  $caseHome=Join-Path $ResourceRoot "home-$kind";[void][IO.Directory]::CreateDirectory($caseHome);$j=J $caseHome;$fail=$false
  if($kind -in @('Hooks','AllowedExtensions')){[IO.File]::WriteAllText((Join-Path $caseHome 'hooks.json'),'{}')}
  if($kind -in @('EmptyPlugins','PluginFile','AllowedExtensions')){[void][IO.Directory]::CreateDirectory((Join-Path $caseHome 'plugins/nested'));if($kind -ne 'EmptyPlugins'){[IO.File]::WriteAllText((Join-Path $caseHome 'plugins/nested/marker.txt'),'inert-owned')}}
  if($kind -in @('Hooks','PluginFile')){$fail=$true}
  if($kind -eq 'AllowedExtensions'){$j.CodexCLI|Add-Member AllowSavedHomeExtensions $true}
  if($kind -eq 'WrongExtensionType'){$j.CodexCLI|Add-Member AllowSavedHomeExtensions 'true';$fail=$true}
  if($kind -eq 'NullExtension'){$j.CodexCLI|Add-Member AllowSavedHomeExtensions $null;$fail=$true}
  $before=ConvertTo-Json $j -Depth 20 -Compress;$s=& $cm {param($j)Resolve-CodexCLIRuntime $j|Select-Object -Last 1} $j;Fact "Saved.$kind" $s
  Need ($s.Failure() -eq $fail) 'Source Saved-home policy';Need ($before -ceq (ConvertTo-Json $j -Depth 20 -Compress)) 'No mutation';if(!$fail){Need ($s.GetResult().CodexHome -ceq $caseHome) 'Exact owned Saved home'}
 }
}
foreach($name in @('a.b','x[0]','literal*',"quote'name",'@','$value')){
 foreach($mode in 'Valid','WrongKey','WrongType','Missing','Extra'){
  Check "Schema.$name.$mode" {
   $properties=@{};$properties[$name]=@{type='string'};$schema=@{type='object';properties=$properties;required=[string[]]@($name);additionalProperties=$false}
   $s=& $cm {param($schema)Resolve-CodexCLISchema $schema|Select-Object -Last 1} $schema;Fact "Schema.$name.$mode" $s;Need (!$s.Failure() -and $s.HasResult()) 'Literal source schema'
   $data=@{};switch($mode){Valid{$data[$name]='ok'}WrongKey{$data[$name+'x']='ok'}WrongType{$data[$name]=3}Missing{}Extra{$data[$name]='ok';$data['extra']='bad'}}
   $json=ConvertTo-Json -InputObject $data -Compress;$valid=Test-Json -Json $json -Schema $s.GetResult() -ErrorAction SilentlyContinue
   $facts.Add(@{Id="Evaluator.$name.$mode";Valid=[bool]$valid;Schema=$s.GetResult();Json=$json});$facts|ConvertTo-Json -Depth 20|Set-Content -LiteralPath "$OutputRoot/observations.json"
   Need ([bool]$valid -eq ($mode -eq 'Valid')) 'Actual source evaluator literal key/type/closure'
  }
 }
}
Check 'Schema.DuplicateRequired' {$schema=@{type='object';properties=@{literal=@{type='string'}};required=@('literal','literal');additionalProperties=$false};$s=& $cm {param($x)Resolve-CodexCLISchema $x|Select-Object -Last 1} $schema;Fact 'Schema.DuplicateRequired' $s;Need $s.Failure() 'Duplicate required refusal'}
Check 'Schema.NestedUnsupported' {$schema=@{type='object';properties=@{literal=@{type='object'}};required=@('literal');additionalProperties=$false};$s=& $cm {param($x)Resolve-CodexCLISchema $x|Select-Object -Last 1} $schema;Fact 'Schema.NestedUnsupported' $s;Need $s.Failure() 'Nested unsupported refusal'}
$bad=@($checks|Where-Object {!$_.Pass}).Count;@{Pass=$checks.Count-$bad;Fail=$bad;Total=$checks.Count;Checks=$checks;RealProviderCalls=0;FixtureCli=$FixtureCliPath;Claim='SourceBodyNativeCompat only'}|ConvertTo-Json -Depth 25|Set-Content -LiteralPath "$OutputRoot/result.json";exit ([int]($bad -gt 0))