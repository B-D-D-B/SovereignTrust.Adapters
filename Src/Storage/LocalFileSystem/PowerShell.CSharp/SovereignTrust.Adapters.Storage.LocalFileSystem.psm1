
# Ordinary module mechanics: reuse a loaded Foundation and the same loaded native adapter assembly.
if(-not('SovereignTrust.Adapters.Transport.MappedTransportInvocation'-as[type])){Add-Type -Path (Join-Path $PSScriptRoot 'lib/SovereignTrust.Adapters.Shared.dll') -ErrorAction Stop}
if(-not(Get-Module SovereignTrust.Foundation)){Import-Module SovereignTrust.Foundation -ErrorAction Stop}
if(-not('SovereignTrust.Adapters.Storage.LocalFileSystemAdapter' -as [type])){Add-Type -Path (Join-Path $PSScriptRoot 'lib/SovereignTrust.Adapters.Storage.LocalFileSystem.dll')}
. "$PSScriptRoot/Storage_LocalFileSystem.ps1"
function Get-VirtualFilePath {param([string]$Folder,[string]$FileName) $type='SovereignTrust.Adapters.Storage.LocalFileSystemAdapter' -as [type];return $type.GetMethod('GetVirtualFilePath').Invoke($null,[object[]]@($Folder,$FileName))}
function Get-JsonFromFile {param([string]$Folder,[string]$FileName) $native=New-Object 'SovereignTrust.Adapters.Storage.LocalFileSystemAdapter';return $native.ReadObjectAsJson($Folder,$FileName)}
function Get-XmlFromFile {param([string]$Folder,[string]$FileName) $native=New-Object 'SovereignTrust.Adapters.Storage.LocalFileSystemAdapter';return $native.ReadObjectAsXml($Folder,$FileName)}
function Remove-FileFromFileSystem {param([string]$Folder,[string]$FileName) $native=New-Object 'SovereignTrust.Adapters.Storage.LocalFileSystemAdapter';return $native.DeleteFile($Folder,$FileName)}
function Get-FileListFromDirectory {param([string]$Folder) $native=New-Object 'SovereignTrust.Adapters.Storage.LocalFileSystemAdapter';return $native.ListDirectoryObjects($Folder)}
Export-ModuleMember -Function Get-VirtualFilePath,Get-JsonFromFile,Get-XmlFromFile,Remove-FileFromFileSystem,Get-FileListFromDirectory