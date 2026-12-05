@{
    RootModule = 'Intelligence_OpenAI.psm1'
    ScriptsToProcess = @('../../../Bootstrap/Initialize-STFoundation.CSharp.ps1','Initialize-IntelligenceNative.ps1')
    ModuleVersion = '1.0.0'
    GUID = 'bc371d9a-c19c-47d0-b3be-90cf2857e614'
    Author = 'Silicon Dream Artists'
    Description = 'Native OpenAI Responses mapped intelligence adapter.'
    CompatiblePSEditions = @('Core')
    PowerShellVersion = '7.6'
    RequiredModules = @() # dependency is validated/imported by ScriptsToProcess before root parsing
    FunctionsToExport = @('Resolve-Intelligence_OpenAI')
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
}
