param([Parameter(Mandatory)][string]$FoundationSelectionPacket,[Parameter(Mandatory)][string]$AdapterRepositoryRoot,[Parameter(Mandatory)][string]$OutputRoot,[Parameter(Mandatory)][string]$ExpectedAdapterHash,[string]$OriginalRepositoryRoot)
$Receipt=Join-Path $OutputRoot 'receipts/loader.json'
. "$PSScriptRoot/fixtures/Fixture.Bootstrap.ps1"
$env:ST_FOUNDATION_SELECTION_PACKET=$null;$env:ST_FOUNDATION_SELECTION_SHA256=$null;$env:ST_FOUNDATION_MANIFEST=$null
$path=Join-Path $script:AdapterRepoRoot 'Src/Storage/AzureKeyVault/PowerShell.CSharp/Storage_AzureKeyVault.psd1'
$script:Default=$null
Import-Module $path -ErrorAction Stop
. "$PSScriptRoot/fixtures/SignalTypeProbe.ps1"
$probeVaultType=&(Get-Module Storage_AzureKeyVault) {[Storage_AzureKeyVault]}
Assert-StorageSignalTypes -Role loader -Vault $probeVaultType
Case 'Normal.no-testpacket-and-reimport' {
 Import-Module $path -ErrorAction Stop
 $first=Resolve-Storage_AzureKeyVault
 Need ($first.Native.GetType().Assembly.GetName().Name-ceq'SovereignTrust.Adapters') 'Normal native type'
 Import-Module $path -Force -ErrorAction Stop
 $second=Resolve-Storage_AzureKeyVault
 Need ([object]::ReferenceEquals($first.Native.GetType(),$second.Native.GetType())) 'Same native assembly reimport identity'
 Need ($null-eq$env:ST_FOUNDATION_SELECTION_PACKET-and$null-eq$env:ST_FOUNDATION_MANIFEST) 'Normal import added selection prerequisite'
 $script:Default=$second
}
Case 'Normal.zero-onearg-and-explicit-twoarg' {
 $module=Get-Module Storage_AzureKeyVault;$marker=[object]::new()
 $one=&$module {param($v) [Storage_AzureKeyVault]::new($v)} $marker
 Need ([object]::ReferenceEquals($one.MappedAdapter,$marker)-and$one.Native.GetType()-eq$script:Default.Native.GetType()) 'Old oneobject constructor semantics'
 $oneDelegate=&$module {param($v) [Storage_AzureKeyVault]::new([object]$v)} $script:Mapped
 Need ([object]::ReferenceEquals($oneDelegate.MappedAdapter,$script:Mapped)) 'Existing oneobject delegate not reinterpreted'
 $wrong=[Func[object,object]]{param($x)return $x};$rejected=$false
 try{&$module {param($v) [Storage_AzureKeyVault]::new($null,$v)} $wrong|Out-Null}catch{$rejected=$_.Exception.ToString()-like'*MappedStorageInvocation*'}
 Need $rejected 'Wrong explicit delegate type rejected'
}
Case 'Deliberate.hash-origin-selection-negatives-only' {
 function Assert-FixtureArtifact([string]$File,[string]$Hash,[string]$Origin){if(-not(Test-Path -LiteralPath $File)-or(Get-FileHash -LiteralPath $File).Hash-cne$Hash-or[IO.Path]::GetFullPath($File)-cne[IO.Path]::GetFullPath($Origin)){throw 'Deliberate fixture artifact mismatch'}}
 $dll=$script:Default.Native.GetType().Assembly.Location;$hash=(Get-FileHash -LiteralPath $dll).Hash
 $wrongHash=$false;try{Assert-FixtureArtifact $dll ('0'*64) $dll}catch{$wrongHash=$true};Need $wrongHash 'Explicit wronghash diagnostic'
 $wrongOrigin=$false;try{Assert-FixtureArtifact $dll $hash (Join-Path $script:RunRoot 'different.dll')}catch{$wrongOrigin=$true};Need $wrongOrigin 'Explicit wrongorigin diagnostic'
 $missing=$false;try{Assert-STFoundationSelection -Selection $null -RequireLoaded|Out-Null}catch{$missing=$true};Need $missing 'Explicitly called missingselection diagnostic'
 Need ($script:Default.Native.GetType().FullName-ceq'SovereignTrust.Adapters.Storage.AzureKeyVaultAdapter') 'Deliberate diagnostics affected normal instance'
}
Case 'Deliberate.duplicate-SG-type-family' {
 $context=[Runtime.Loader.AssemblyLoadContext]::new('OwnedDuplicateTypeFixture',$true)
 try{$duplicate=$context.LoadFromAssemblyPath((Join-Path $script:AdapterRepoRoot 'Dependencies/AdapterLayout/Foundation.Native/SignalGraph.dll'));$canonical=[SignalGraph.Signal];Need (-not$canonical.IsAssignableFrom($duplicate.GetType('SignalGraph.Signal'))) 'Duplicate type family must not be interchangeable'}finally{$context.Unload()}
}
Finish $Receipt 'Normal loader positives; hash/origin/selection/type negatives only explicit fixture assertions, never startup gates'
