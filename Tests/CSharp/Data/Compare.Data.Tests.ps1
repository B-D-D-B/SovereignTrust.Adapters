param([string]$Case,[string]$OutputRoot,[string]$FoundationSelectionPacket,[string]$ReceiptRoot,[string]$GuardManifest,[string]$AdapterPackageManifest)
$ErrorActionPreference='Stop'
[void][IO.Directory]::CreateDirectory($OutputRoot)
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'));$run=[IO.Path]::GetFullPath($ReceiptRoot)
$rows=[Collections.Generic.List[object]]::new()
function Need([bool]$v,[string]$m){if(-not$v){throw $m}}
function Check([string]$id,[scriptblock]$b){try{&$b|Out-Null;$rows.Add(@{Id=$id;Pass=$true})}catch{Write-Host "FAIL $id $($_.Exception.Message)";$rows.Add(@{Id=$id;Pass=$false;Error=$_.Exception.ToString()})}}
function Equal($a,$b){
 if($null-eq$a-or$null-eq$b){return $null-eq$a-and$null-eq$b}
 if($a-is[Collections.IDictionary]-and$b-is[Collections.IDictionary]){
  if($a.get_Count()-ne$b.get_Count()){return $false}
  $keys=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);foreach($k in $b.get_Keys()){$null=$keys.Add([string]$k)}
  foreach($key in $a.get_Keys()){if(-not$keys.Contains([string]$key)-or-not(Equal $a[$key] $b[$key])){return $false}}
  return $true
 }
 if($a-is[Collections.IList]-and$b-is[Collections.IList]){if($a.Count-ne$b.Count){return $false};for($i=0;$i-lt$a.Count;$i++){if(-not(Equal $a[$i] $b[$i])){return $false}};return $true}
 if($a.GetType()-ne$b.GetType()){return $false}
 if($a-is[string]){return [string]::Equals($a,$b,[StringComparison]::Ordinal)}
 return $a.Equals($b)
}
function Json($s){ConvertFrom-Json -InputObject $s -AsHashtable -Depth 100 -NoEnumerate}
function Observed($path){Need (Test-Path -LiteralPath $path) ('Required result absent: '+$path);Get-Content -LiteralPath $path -Raw|ConvertFrom-Json -AsHashtable -Depth 100}
Check 'Control.object-order-only' {Need (Equal (Json '{"a":1,"b":[false,null]}') (Json '{"b":[false,null],"a":1}')) 'Object order equivalent'}
Check 'Control.case-sensitive-keys' {Need (-not(Equal (Json '{"a":1}') (Json '{"A":1}'))) 'Case changed'}
Check 'Control.missing-extra' {Need (-not(Equal (Json '{"a":null}') (Json '{}'))) 'Missing differs from null'}
Check 'Control.array-order' {Need (-not(Equal (Json '[1,2]') (Json '[2,1]'))) 'Array order retained'}
Check 'Control.scalar-type' {Need (-not(Equal (Json '{"a":1}') (Json '{"a":"1"}'))) 'Scalar type retained'}
Check 'Control.null-false-zero-empty' {Need (-not(Equal (Json 'null') (Json 'false'))-and-not(Equal (Json '0') (Json '""'))) 'False/zero/empty/null distinct'}
Check 'Control.dictionary-collision-keys' {Need (Equal (Json '{"Count":2,"Keys":["a"],"Values":false}') (Json '{"Values":false,"Keys":["a"],"Count":2}')) 'Literal collision keys retained';Need (-not(Equal (Json '{"Count":2}') (Json '{"Count":3}'))) 'Collision value change rejected'}
Check 'SQL.required-current-paired-lanes' {
 $a=Observed "$run/roles/10-Source.Sql/result.json"
 Need ($a.Fail-eq0) ('Source SQL remains unmet: '+$a.Pass+'/'+$a.Fail+'/'+$a.Total)
 $b=Observed "$run/roles/12-Thin.Sql/result.json"
 Need ($b.Fail-eq0) 'Thin SQL remains unmet'
 Need ($a.Observed.get_Count()-eq$b.Observed.get_Count()) 'SQL observation cardinality'
 foreach($key in $a.Observed.get_Keys()){
  $left=$a.Observed[$key];$right=$b.Observed[$key]
  if($left.Signal.HasResult){$left.Signal.Result=Json $left.Signal.Result;$right.Signal.Result=Json $right.Signal.Result}
  Need (Equal $left $right) ('SQL source/thin observations differ: '+$key)
 }
}
Check 'ADX.current-source-thin-pair' {
 $a=Observed "$run/roles/11-Source.Adx/result.json";$b=Observed "$run/roles/13-Thin.Adx/result.json"
 Need ($a.Fail-eq0-and$b.Fail-eq0) 'ADX input lanes not successful'
 Need ($a.Observed.get_Count()-eq$b.Observed.get_Count()) 'Observation count mismatch'
 foreach($key in $a.Observed.get_Keys()){
  $left=$a.Observed[$key];$right=$b.Observed[$key]
  if($left.Signal.HasResult){$left.Signal.Result=Json $left.Signal.Result;$right.Signal.Result=Json $right.Signal.Result}
  Need (Equal $left $right) ('ADX source/thin mismatch: '+$key)
 }
}
Check 'Legacy.current-full-request-pair' {
 $r=Observed "$run/roles/14-Legacy.Adx/result.json";Need ($r.Fail-eq0) 'Legacy input lane failed'
 foreach($key in $r.Observed.get_Keys()){$v=$r.Observed[$key];Need (Equal (Json $v.SourcePlan) (Json $v.NativePlan)) ('Full legacy request differs: '+$key);Need (Equal $v.Source $v.Native) ('Legacy result differs: '+$key)}
}
$bad=@($rows|Where-Object{-not$_.Pass}).Count
@{Pass=$rows.Count-$bad;Fail=$bad;Total=$rows.Count;Checks=@($rows);Oracle='Ordinal exact keys; only JSON object-member order ignored; arrays/cardinality/types/null/missing strict';NumberLimitation='PowerShell parser value/type comparison, not lexical-number or original CLR-type proof';MissingRequiredLaneIsFailure=$true;NoBusinessExecution=$true}|ConvertTo-Json -Depth 10|Set-Content -LiteralPath (Join-Path $OutputRoot 'result.json') -Encoding utf8NoBOM
Write-Output ("DataCompare {0}/{1}/{2}"-f($rows.Count-$bad),$bad,$rows.Count)
if($bad){exit 1}
