
# Ordinary module mechanics: reuse a loaded Foundation and the same loaded native adapter assembly.
if(-not('SovereignTrust.Adapters.Transport.MappedTransportInvocation'-as[type])){Add-Type -Path (Join-Path $PSScriptRoot 'lib/SovereignTrust.Adapters.Shared.dll') -ErrorAction Stop}
if(-not(Get-Module SovereignTrust.Foundation)){Import-Module SovereignTrust.Foundation -ErrorAction Stop}
if(-not('SovereignTrust.Adapters.Storage.AzureKeyVaultAdapter' -as [type])){Add-Type -Path (Join-Path $PSScriptRoot 'lib/SovereignTrust.Adapters.Storage.AzureKeyVault.dll')}
function New-NativeStorageInvocation {
 $body={param($adapter,$activity,$conduction,$plan,$item)
  $result=SovereignTrust.Foundation\Invoke-MappedAdapter -Adapter $adapter -Activity $activity -Signal $conduction -Plan $plan -ItemSignal $item
  return ,$result
 }
 $type='SovereignTrust.Adapters.Storage.MappedStorageInvocation' -as [type]
 return ($body -as $type)
}
class Storage_AzureKeyVault {
 [object]$MappedAdapter
 [object]$Native
 [SignalGraph.Signal]$Signal
 Storage_AzureKeyVault(){ $this.Initialize($null) }
 Storage_AzureKeyVault([object]$mappedAdapter){$this.MappedAdapter=$mappedAdapter;$this.Initialize($null)}
 Storage_AzureKeyVault([object]$mappedAdapter,[System.Delegate]$mappedInvocation){$this.MappedAdapter=$mappedAdapter;$this.Initialize($mappedInvocation)}
 hidden [void] Initialize([System.Delegate]$mappedInvocation){
  if($null-eq$mappedInvocation){$mappedInvocation=New-NativeStorageInvocation}
  if($null-eq$mappedInvocation-or$mappedInvocation.GetType().FullName-cne'SovereignTrust.Adapters.Storage.MappedStorageInvocation'){throw 'MappedStorageInvocation delegate type required'}
  $type='SovereignTrust.Adapters.Storage.AzureKeyVaultAdapter' -as [type]
  $this.Native=[Activator]::CreateInstance($type,[object[]]@($mappedInvocation));$this.Signal=$this.Native.Signal
 }
 [SignalGraph.Signal] Construct([object]$configuration){return $this.Native.Construct($configuration)}
 [SignalGraph.Signal] Invoke([string]$slot,[string]$activity,[SignalGraph.Signal]$conduction,[object]$plan,[SignalGraph.Signal]$item){return $this.Native.Invoke($slot,$activity,$conduction,$plan,$item)}
}
function Resolve-Storage_AzureKeyVault {return [Storage_AzureKeyVault]::new()}
Export-ModuleMember -Function Resolve-Storage_AzureKeyVault