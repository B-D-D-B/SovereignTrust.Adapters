param([ValidateSet('Discord','Queue','Satellite')][string]$Case,[string]$FoundationSelectionPacket,[string]$ExpectedAdapterHash,[string]$OutputRoot,[string]$GuardManifest,[string]$AdapterPackageManifest)
$AdapterLayoutRepositoryRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../'))
$AdapterLayoutBuildRoot=if($env:ST_ADAPTER_LAYOUT_BUILD_ROOT){[IO.Path]::GetFullPath($env:ST_ADAPTER_LAYOUT_BUILD_ROOT)}else{Join-Path $AdapterLayoutRepositoryRoot '.artifacts/adapter-layout/Release'}
. ($AdapterLayoutRepositoryRoot+'/Tests/CSharp/Layout/AdapterSelection.ps1') -AdapterPackageManifest $AdapterPackageManifest
$ErrorActionPreference='Stop'
& "$PSScriptRoot/Source.Transport.Tests.ps1" -Case $Case -Mode Parity -Lane Thin -FoundationSelectionPacket $FoundationSelectionPacket -ExpectedAdapterHash $ExpectedAdapterHash -OutputRoot $OutputRoot -GuardManifest $GuardManifest -AdapterPackageManifest $AdapterPackageManifest
$entry=Get-LayoutEntry (@{Discord='Network';Queue='Queue';Satellite='Satellite'}[$Case]) (@{Discord='DiscordBot';Queue='AzureStorageQueue';Satellite='AzureApplicationInsights'}[$Case]);$ExpectedAdapterHash=$entry.Sha256;$native=$entry.ClrType-as[type]
if($null-eq$native-or(Get-FileHash -LiteralPath $native.Assembly.Location).Hash-cne$ExpectedAdapterHash){throw 'Current thin native hash must match actual tested artifact'}
@{AdapterIdentity=$native.Assembly.FullName;Path=$native.Assembly.Location;Sha256=(Get-FileHash -LiteralPath $native.Assembly.Location).Hash;ALC=[Runtime.Loader.AssemblyLoadContext]::GetLoadContext($native.Assembly).Name}|ConvertTo-Json|Set-Content -LiteralPath "$OutputRoot/native-provenance.json" -Encoding utf8
$result=Get-Content -LiteralPath "$OutputRoot/result.json" -Raw|ConvertFrom-Json;if($result.Fail){exit 1};exit 0
