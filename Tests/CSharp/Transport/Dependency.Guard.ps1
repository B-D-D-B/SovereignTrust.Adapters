param([Parameter(Mandatory)][string]$FoundationSelectionPacket,[Parameter(Mandatory)][string]$ExpectedEntryPath,[Parameter(Mandatory)][string]$ExpectedEntryHash,[Parameter(Mandatory)][string]$OutputRoot)
$ErrorActionPreference='Stop';[void][IO.Directory]::CreateDirectory($OutputRoot)
$checks=[Collections.Generic.List[object]]::new();$proof=@();$errorText=$null
try {
 $actual=[IO.Path]::GetFullPath($PSCommandPath);$expected=[IO.Path]::GetFullPath($ExpectedEntryPath)
 if(![string]::Equals($actual,$expected,[StringComparison]::OrdinalIgnoreCase)-or(Get-FileHash -LiteralPath $actual).Hash-cne$ExpectedEntryHash){throw 'Exact normalized executing entry/hash required'}
 $checks.Add(@{Id='ActualExecutingEntry';Pass=$true;Path=$actual;Sha256=$ExpectedEntryHash})
 $s=Get-Content -LiteralPath $FoundationSelectionPacket -Raw|ConvertFrom-Json -Depth 100
 . (Join-Path $s.Foundation.Root 'Bootstrap/STFoundationSelection.ps1')
 if(@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object {$_.GetName().Name-eq'SignalGraph'}).Count-ne0){throw 'WrongSG negative must precede correct import in this new guard actor'}
 $wrong=Get-Content -LiteralPath $FoundationSelectionPacket -Raw|ConvertFrom-Json -Depth 100
 $wrong.SignalGraph.Assembly.Sha256='85339B76A68132E56EB2649FACA825EB10F623938CF618E19507D5C5AFDFF713'
 $wrongFile=Join-Path $OutputRoot 'wrong-native-selection.json';$wrong|ConvertTo-Json -Depth 100|Set-Content -LiteralPath $wrongFile -Encoding utf8
 $denied=$false;$reason=$null
 try{$null=Read-STSelectionPacket ([IO.Path]::GetFullPath($wrongFile)) ((Get-FileHash -LiteralPath $wrongFile).Hash)}catch{$reason=$_.Exception.Message;if($reason-cne'ST_NATIVE_PACKET: canonical 3.0 pin required'){throw};$denied=$true}
 if(!$denied-or@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object {$_.GetName().Name-eq'SignalGraph'}).Count-ne0){throw 'WrongSG rejected before dependency load required'}
 $checks.Add(@{Id='Wrong85339PublicReadDenied';Pass=$true;Reason=$reason;BeforeCorrectImport=$true;WrongPacketHash=(Get-FileHash -LiteralPath $wrongFile).Hash})
 $selection=Read-STSelectionPacket ([IO.Path]::GetFullPath($FoundationSelectionPacket)) ((Get-FileHash -LiteralPath $FoundationSelectionPacket).Hash)
 $env:ST_FOUNDATION_MANIFEST=$selection.Foundation.Manifest;$env:ST_FOUNDATION_SELECTION_PACKET=[IO.Path]::GetFullPath($FoundationSelectionPacket);$env:ST_FOUNDATION_SELECTION_SHA256=(Get-FileHash -LiteralPath $FoundationSelectionPacket).Hash
 $env:PSModulePath=Get-STSelectedDiscoveryPath $selection
 Import-STSelectedFoundation $selection;Assert-STFoundationSelection $selection -RequireLoaded
 foreach($entry in @($selection.SignalGraph.Assembly)+@($selection.SignalGraph.Dependencies)+@($selection.Foundation.NativeCore)){
  $name=([Reflection.AssemblyName]::new($entry.Identity)).Name;$loaded=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object{$_.GetName().Name-ceq$name})
  if($loaded.Count-ne1){throw 'Exactly one selected assembly family required'};$a=$loaded[0];$alc=[Runtime.Loader.AssemblyLoadContext]::GetLoadContext($a);$hash=(Get-FileHash -LiteralPath $a.Location).Hash
  if($a.FullName-cne$entry.Identity-or$hash-cne$entry.Sha256-or![object]::ReferenceEquals($alc,[Runtime.Loader.AssemblyLoadContext]::Default)){throw 'Exact selected assembly/hash/DefaultALC required'}
  $proof+=@{Identity=$a.FullName;Path=$a.Location;Sha256=$hash;ALC=$alc.Name}
 }
 $checks.Add(@{Id='CorrectPublicImportAndSingleDefaultALC';Pass=$true;PacketSha256=(Get-FileHash -LiteralPath $FoundationSelectionPacket).Hash})
}catch{$errorText=$_.Exception.ToString();$checks.Add(@{Id='GuardFailure';Pass=$false;Error=$errorText});Write-Host $errorText}
$failed=@($checks|Where-Object{-not$_.Pass}).Count
@{Pass=$checks.Count-$failed;Fail=$failed;Total=$checks.Count;Checks=@($checks);Assemblies=$proof;MutationCalls=0;ProviderCalls=0;BusinessCases=0;Timing='New standalone guard actor AFTER prior business checks; no retroactive early-control claim';Error=$errorText}|ConvertTo-Json -Depth 20|Set-Content -LiteralPath (Join-Path $OutputRoot 'guard-result.json') -Encoding utf8
if($failed){exit 1}
