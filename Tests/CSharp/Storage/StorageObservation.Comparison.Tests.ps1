param([Parameter(Mandatory)][string]$Original,[Parameter(Mandatory)][string]$Thin,[Parameter(Mandatory)][string]$Receipt)
$ErrorActionPreference='Stop'
$script:Cases=[Collections.Generic.List[object]]::new()
function Need([bool]$value,[string]$message){if(-not$value){throw [InvalidOperationException]::new($message)}}
function Case([string]$name,[scriptblock]$body){try{&$body|Out-Null;$script:Cases.Add(@{Id=$name;Pass=$true})}catch{$script:Cases.Add(@{Id=$name;Pass=$false;Error=$_.Exception.ToString();Stack=$_.ScriptStackTrace});Write-Host ('FAIL '+$name+' '+$_.Exception.Message)}}
function Assert-Observation([System.Text.Json.JsonElement]$Left,[System.Text.Json.JsonElement]$Right,[string]$Path='$'){
 Need ($Left.ValueKind-eq$Right.ValueKind) ($Path+': JSON kind differs')
 switch($Left.ValueKind.ToString()){
  Object {
   $a=[Collections.Generic.Dictionary[string,System.Text.Json.JsonElement]]::new([StringComparer]::Ordinal)
   $b=[Collections.Generic.Dictionary[string,System.Text.Json.JsonElement]]::new([StringComparer]::Ordinal)
   foreach($property in $Left.EnumerateObject()){Need ($a.TryAdd($property.Name,$property.Value)) ($Path+': duplicate object key')}
   foreach($property in $Right.EnumerateObject()){Need ($b.TryAdd($property.Name,$property.Value)) ($Path+': duplicate object key')}
   Need ($a.get_Count()-eq$b.get_Count()) ($Path+': member count differs')
   foreach($key in $a.get_Keys()){Need ($b.ContainsKey($key)) ($Path+': exact member missing '+$key);Assert-Observation $a[$key] $b[$key] ($Path+'.'+$key)}
  }
  Array {
   Need ($Left.GetArrayLength()-eq$Right.GetArrayLength()) ($Path+': array length differs')
   $a=@($Left.EnumerateArray());$b=@($Right.EnumerateArray())
   for($i=0;$i-lt$a.Count;$i++){Assert-Observation $a[$i] $b[$i] ($Path+'['+$i+']')}
  }
  String {Need ([string]::Equals($Left.GetString(),$Right.GetString(),[StringComparison]::Ordinal)) ($Path+': string differs')}
  Number {Need ([string]::Equals($Left.GetRawText(),$Right.GetRawText(),[StringComparison]::Ordinal)) ($Path+': numeric token differs')}
  True {}
  False {}
  Null {}
  default {throw [InvalidOperationException]::new($Path+': unsupported JSON kind')}
 }
}
function Pair([string]$A,[string]$B){
 $left=[System.Text.Json.JsonDocument]::Parse($A);$right=$null
 try{$right=[System.Text.Json.JsonDocument]::Parse($B);Assert-Observation $left.RootElement $right.RootElement}
 finally{if($null-ne$right){$right.Dispose()};$left.Dispose()}
}
function Different([string]$A,[string]$B){$rejected=$false;try{Pair $A $B}catch [InvalidOperationException]{$rejected=$true};Need $rejected 'Comparator accepted a material difference'}
Case 'Control.object-order-only-and-old-counterfactual' {
 $a='{"a":false,"b":{"x":0,"y":["PUBLIC",null]}}';$b='{"b":{"y":["PUBLIC",null],"x":0},"a":false}'
 Need ($a-cne$b) 'Old raw string oracle must reject reordered equivalent data'
 Pair $a $b
}
Case 'Control.key-case-and-missing-extra' {Different '{"a":1}' '{"A":1}';Different '{"a":null}' '{}';Different '{"a":1}' '{"a":1,"b":null}'}
Case 'Control.null-empty-bool-number' {Different 'null' '""';Different 'false' '0';Different 'true' '"true"';Different '0' '"0"'}
Case 'Control.array-order-length-singleton' {Different '[1,2]' '[2,1]';Different '[1]' '1';Different '[]' '[null]';Different '[1]' '[1,1]'}
Case 'Control.nested-value-and-string-case' {Different '{"x":{"v":"PUBLIC"}}' '{"x":{"v":"public"}}';Different '{"x":[{"v":1}]}' '{"x":[{"v":2}]}'}
Case 'Control.numeric-lexeme-no-rounding' {Different '1' '1.0';Different '9007199254740993' '9007199254740992'}
Case 'Control.duplicate-key-rejected' {Different '{"a":1,"a":1}' '{"a":1}'}
Case 'Control.dictionary-member-collisions' {
 Pair '{"Count":2,"Keys":["a","b"],"Values":{"x":false},"Other":null}' '{"Other":null,"Values":{"x":false},"Keys":["a","b"],"Count":2}'
 Different '{"Count":2,"Keys":["a","b"],"Values":false}' '{"Count":3,"Keys":["a","b"],"Values":false}'
 Different '{"Count":2,"Keys":["a","b"],"Values":false}' '{"Count":2,"Keys":["b","a"],"Values":false}'
 Different '{"Count":2,"Keys":[],"Values":false}' '{"Count":2,"Keys":[],"Values":null}'
 Different '{"Count":2,"Keys":[],"Values":false}' '{"Count":2,"Keys":[]}'
 Different '{"Count":2,"Keys":[],"Values":false}' '{"Count":2,"Keys":[],"Values":false,"Extra":null}'
}
Case 'Actual.exact-source-thin-observations' {
 $left=[System.Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText($Original));$right=$null
 try{
  $right=[System.Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText($Thin))
  Need ($left.RootElement.GetProperty('Fail').GetInt32()-eq0-and$right.RootElement.GetProperty('Fail').GetInt32()-eq0) 'Both actual lane suites must pass'
  $a=$left.RootElement.GetProperty('Observed');$b=$right.RootElement.GetProperty('Observed')
  Need (@($a.EnumerateObject()).Count-ge10) 'Required actual observation inventory absent'
  Assert-Observation $a $b '$.Observed'
 }finally{if($null-ne$right){$right.Dispose()};$left.Dispose()}
}
$bad=@($script:Cases|Where-Object{-not$_.Pass}).Count
@{Pass=$script:Cases.Count-$bad;Fail=$bad;Total=$script:Cases.Count;Cases=@($script:Cases);Original=@{Path=[IO.Path]::GetFullPath($Original);Sha256=(Get-FileHash -LiteralPath $Original).Hash};Thin=@{Path=[IO.Path]::GetFullPath($Thin);Sha256=(Get-FileHash -LiteralPath $Thin).Hash};Policy='Only object member order ignored; exact Ordinal key/string comparison, missing-extra/duplicate/kind/null/array order+length strict. Numeric GetRawText is lexical strictness, not CLR numeric-type proof or numeric equivalence normalization.';Effects='Read-only existing synthetic receipts; no product import/build/auth/network/provider/business rerun'}|ConvertTo-Json -Depth 25|Set-Content -LiteralPath $Receipt -Encoding utf8NoBOM
Write-Output ("StorageComparison {0}/{1}/{2}"-f($script:Cases.Count-$bad),$bad,$script:Cases.Count)
if($bad){exit 1}else{exit 0}
