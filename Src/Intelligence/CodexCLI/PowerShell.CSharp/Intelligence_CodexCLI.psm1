# Validate exact origin even when a same-name Foundation module is loaded.
. (Join-Path $PSScriptRoot '../../../Bootstrap/Initialize-STFoundation.CSharp.ps1')
# Guarded manifest/bootstrap has already initialized the selected native dependency.
. "$PSScriptRoot/Resolve-CodexCLIRuntime.ps1"
. "$PSScriptRoot/Resolve-CodexCLIPrompt.ps1"
. "$PSScriptRoot/Resolve-CodexCLIMedia.ps1"
. "$PSScriptRoot/New-CodexCLIProcess.ps1"
. "$PSScriptRoot/Invoke-CodexCLIExecution.ps1"
. "$PSScriptRoot/ConvertTo-CodexCLIJsonResult.ps1"
. "$PSScriptRoot/Invoke-Intelligence_CodexCLI.ps1"
. "$PSScriptRoot/Intelligence_CodexCLI.ps1"

Export-ModuleMember -Function Resolve-Intelligence_CodexCLI
