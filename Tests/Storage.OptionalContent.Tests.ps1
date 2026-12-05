using module ../../SovereignTrust.Foundation/Src/PowerShell/SovereignTrust.Foundation.psd1

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../Src/Storage/AzureStorageAccount/PowerShell/Storage_AzureStorageAccount.psd1') -Force -ErrorAction Stop
$azure = Get-Module Storage_AzureStorageAccount
if ($null -eq $azure) { throw 'Azure storage module did not import.' }

# Only this uniquely named fixture is written; provider calls are intercepted below.
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('st-storage-content-' + [guid]::NewGuid().ToString('N') + '.bin')
[IO.File]::WriteAllBytes($fixture, [byte[]]@(0, 255, 17))
try {
    & $azure {
        param($fixture)
        $script:assertions = 0
        $script:httpCalls = 0
        function Assert-StorageContent([bool]$condition, [string]$message) {
            if (-not $condition) { throw $message }
            $script:assertions++
        }
        function Invoke-RestMethod { $script:httpCalls++; throw 'Unexpected HTTP boundary.' }
        function Invoke-WebRequest { $script:httpCalls++; throw 'Unexpected HTTP boundary.' }
        function Invoke-MappedAdapter {
            param($Adapter, $Activity, $Signal, $Plan, $ItemSignal)
            $script:requests += [pscustomobject]@{ Adapter = $Adapter; Activity = $Activity; Plan = $Plan }
            $result = [Signal]::Start('MockStoragePut', $ItemSignal) | Select-Object -Last 1
            $result.SetResult('mock-put')
            return $result
        }
        function Invoke-AzureStorageAccount_WriteObject {
            param($ConductionSignal, $Signal, $ItemSignal, $Plan, $Content, $VirtualPath, $Resource, $Addresses)
            $script:helperCalls += [pscustomobject]@{ Content = $Content; Bound = $PSBoundParameters.ContainsKey('Content') }
            $result = [Signal]::Start('MockWriteHelper', $ItemSignal) | Select-Object -Last 1
            $result.SetResult('mock-helper')
            return $result
        }
        $adapter = [Storage_AzureStorageAccount]::new()
        Assert-StorageContent ($adapter.Construct([pscustomobject]@{
            Resource = 'test'; Addresses = @('https://storage.invalid')
        }).Success()) 'Azure storage construction failed.'

        $cases = @(
            @{ Name = 'omitted'; Include = $false; Value = $null },
            @{ Name = 'null'; Include = $true; Value = $null },
            @{ Name = 'empty'; Include = $true; Value = '' },
            @{ Name = 'false'; Include = $true; Value = $false },
            @{ Name = 'zero'; Include = $true; Value = 0 },
            @{ Name = 'text'; Include = $true; Value = 'provided' },
            @{ Name = 'object'; Include = $true; Value = [pscustomobject]@{ value = 7 } },
            @{ Name = 'bytes'; Include = $true; Value = [byte[]]@(0, 255, 17) }
        )
        foreach ($case in $cases) {
            $config = [pscustomobject]@{ VirtualPath = 'folder/blob'; SourcePath = $fixture }
            if ($case.Include) { $config | Add-Member Content $case.Value }
            $script:helperCalls = @()
            $signal = [Signal]::Start("Wrapper-$($case.Name)") | Select-Object -Last 1
            $result = $adapter.Invoke('Test', 'Write', $signal, [pscustomobject]@{ Config = $config }, $signal)
            Assert-StorageContent ($result.Success() -and $result.GetResult() -ceq 'mock-helper') "Wrapper $($case.Name) Content did not reach helper successfully."
            Assert-StorageContent ($script:helperCalls.Count -eq 1 -and $script:helperCalls[0].Bound) "Wrapper $($case.Name) Content helper argument count/binding differs."
            $actual = $script:helperCalls[0].Content
            if ($null -eq $case.Value) {
                Assert-StorageContent ($null -eq $actual) "Wrapper $($case.Name) Content must pass null."
            }
            else {
                Assert-StorageContent ($actual.GetType() -eq $case.Value.GetType()) "Wrapper $($case.Name) Content type changed."
                if ($case.Name -in @('object', 'bytes')) {
                    Assert-StorageContent ([object]::ReferenceEquals($actual, $case.Value)) "Wrapper $($case.Name) Content identity changed."
                }
                else {
                    Assert-StorageContent ($actual -ceq $case.Value) "Wrapper $($case.Name) Content value changed."
                }
            }
        }

        # Restore the actual helper; keep only its external adapter boundary mocked.
        . (Join-Path (Get-Module Storage_AzureStorageAccount).ModuleBase 'Invoke-AzureStorageAccount_WriteObject.ps1')
        foreach ($case in $cases) {
            $source = if ($null -eq $case.Value) { $fixture } else { "$fixture.missing" }
            $config = [pscustomobject]@{ VirtualPath = 'folder/blob'; SourcePath = $source }
            if ($case.Include) { $config | Add-Member Content $case.Value }
            $script:requests = @()
            $signal = [Signal]::Start("Helper-$($case.Name)") | Select-Object -Last 1
            $result = $adapter.Invoke('Test', 'Write', $signal, [pscustomobject]@{ Config = $config }, $signal)
            Assert-StorageContent ($result.Success()) "Actual helper $($case.Name) write failed: $($result.Entries.Message -join '; ')"
            Assert-StorageContent ($script:requests.Count -eq 1) "Actual helper $($case.Name) provider count differs."
            $request = $script:requests[0]
            Assert-StorageContent ($request.Adapter -ceq 'Condenser.Rest' -and $request.Activity -ceq 'Put' -and $request.Plan.Config.Method -ceq 'Put' -and $request.Plan.Config.Uri -ceq 'https://storage.invalid/test/folder/blob') "Actual helper $($case.Name) route differs."
            if ($null -eq $case.Value) {
                Assert-StorageContent ($request.Plan.Config.SourcePath -ceq (Resolve-Path -LiteralPath $fixture).ProviderPath -and $request.Plan.Config.ContentType -ceq 'application/octet-stream') "Actual helper $($case.Name) SourcePath fallback differs."
            }
            else {
                # Existing helper logs its selection even for empty/binary bodies.
                Assert-StorageContent (($result.Entries.Message -join '; ') -like "*provided content*") "Actual helper $($case.Name) did not select provided content."
                switch ($case.Name) {
                    'text' { Assert-StorageContent ($request.Plan.Config.Body -ceq 'provided') 'Text body differs.' }
                    'false' { Assert-StorageContent ($request.Plan.Config.Body -ceq 'False') 'False body differs.' }
                    'zero' { Assert-StorageContent ($request.Plan.Config.Body -ceq '0') 'Zero body differs.' }
                    'object' { Assert-StorageContent (($request.Plan.Config.Body | ConvertFrom-Json).value -eq 7) 'Object body differs.' }
                    'bytes' { Assert-StorageContent (($request.Plan.Config.Body -join ',') -ceq '0,255,17') 'Binary body differs.' }
                }
            }
        }
        foreach ($includeNull in @($false, $true)) {
            $config = [pscustomobject]@{ VirtualPath = 'folder/blob' }
            if ($includeNull) { $config | Add-Member Content $null }
            $script:requests = @()
            $signal = [Signal]::Start('MissingWriteInput') | Select-Object -Last 1
            $result = $adapter.Invoke('Test', 'Write', $signal, [pscustomobject]@{ Config = $config }, $signal)
            Assert-StorageContent ($result.Failure()) 'Missing both write inputs did not fail.'
            Assert-StorageContent ('Azure blob write requires either Config.Content or Config.SourcePath.' -cin @($result.Entries.Message)) 'Existing missing-input helper error differs.'
            Assert-StorageContent ($script:requests.Count -eq 0) 'Missing both write inputs reached provider.'
        }
        Assert-StorageContent ($script:httpCalls -eq 0) 'An HTTP guard was reached.'
        "PASS $script:assertions/$script:assertions storage optional Content assertions (actual wrapper/helper; mocked provider; HTTP=0)"
    } $fixture
}
finally {
    if (Test-Path -LiteralPath $fixture -PathType Leaf) { Remove-Item -LiteralPath $fixture -Force }
}
