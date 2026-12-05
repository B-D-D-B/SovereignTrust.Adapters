param([string]$Lane)
$local=&$script:LocalModule {[Storage_LocalFileSystem]::new()}
$script:DeleteBranchSafe=$true
foreach($kind in @('empty-directory','regular-and-missing','readonly-file')){
 Case ('Delete.Class.SourcePaired.'+$kind) {
  Need $script:DeleteBranchSafe 'UNSTARTED after unsafe delete control'
  try{
   $parent=[IO.Path]::GetFullPath((Join-Path $script:RunRoot ('fixtures/delete-'+$Lane+'-'+[guid]::NewGuid().ToString('N'))))
   Need (-not(Test-Path -LiteralPath $parent)) 'Fresh GUID absent';[void][IO.Directory]::CreateDirectory($parent)
   $ancestor=Get-Item -LiteralPath $parent -Force
   while($null-ne$ancestor){Need (($ancestor.Attributes-band[IO.FileAttributes]::ReparsePoint)-eq0) 'No reparse ancestor';$ancestor=$ancestor.Parent}
   $sentinel=Join-Path $parent 'sibling.txt';[IO.File]::WriteAllText($sentinel,'PUBLIC sibling unchanged');$hash=(Get-FileHash -LiteralPath $sentinel).Hash
   $target=Join-Path $parent 'target';Need ($target.StartsWith($parent+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)-and$target.IndexOfAny([char[]]'*?[]`')-lt0) 'Exact owned literal child'
   if($kind-eq'empty-directory'){[void][IO.Directory]::CreateDirectory($target);Need (@([IO.Directory]::GetFileSystemEntries($target)).Count-eq0) 'Empty directory only'}else{[IO.File]::WriteAllText($target,'PUBLIC target');if($kind-eq'readonly-file'){[IO.File]::SetAttributes($target,[IO.FileAttributes]::ReadOnly)}}
   $config=[pscustomobject]@{Addresses=@($parent);Marker='PUBLIC'};$before=$config|ConvertTo-Json -Depth 20 -Compress;Good ($local.Construct($config));$jacket=$local.Jacket
   $s=$local.DeleteFile($parent,'target');Good $s
   Need (-not$s.HasResult()-and$null-eq$s.GetResult($true)-and$s.Level-ceq'Information') 'Actual source successful delete noresult/Information'
   Need (-not[IO.File]::Exists($target)-and-not[IO.Directory]::Exists($target)-and[IO.Directory]::Exists($parent)) 'Target actual absence/parent remains'
   Need ((Get-FileHash -LiteralPath $sentinel).Hash-ceq$hash) 'Sibling bytes unchanged'
   Need (($config|ConvertTo-Json -Depth 20 -Compress)-ceq$before-and[object]::ReferenceEquals($jacket,$local.Jacket)) 'Input and Jacket unchanged'
   if($kind-eq'regular-and-missing'){$missing=$local.DeleteFile($parent,'missing');Good $missing;Need (-not$missing.HasResult()-and$missing.Level-ceq'Warning'-and-not(Test-Path -LiteralPath (Join-Path $parent 'missing'))) 'Missing sourceWarning/success/noresult'}
   $script:Observed['Delete.Class.'+$kind]=@{HasResult=$s.HasResult();Level=$s.Level;Success=$s.Success();FileExists=[IO.File]::Exists($target);DirectoryExists=[IO.Directory]::Exists($target);ParentExists=[IO.Directory]::Exists($parent);SiblingUnchanged=$true;InputAndJacketUnchanged=$true}
  }catch{$script:DeleteBranchSafe=$false;throw}
 }
}
