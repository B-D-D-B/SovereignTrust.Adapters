class Data_AzureSql {
 [object]$MappedAdapter
 [object]$Native
 [SignalGraph.Signal]$Signal
 Data_AzureSql(){ $this.Initialize($null) }
 Data_AzureSql([object]$mappedAdapter){$this.MappedAdapter=$mappedAdapter;$this.Initialize($null)}
 Data_AzureSql([object]$mappedAdapter,[System.Delegate]$connectionFactory){$this.MappedAdapter=$mappedAdapter;$this.Initialize($connectionFactory)}
 hidden [void] Initialize([System.Delegate]$connectionFactory){
  $type='SovereignTrust.Adapters.Data.AzureSqlAdapter' -as [type]
  $this.Native=if($null-eq$connectionFactory){[Activator]::CreateInstance($type)}else{[Activator]::CreateInstance($type,[object[]]@($connectionFactory))}
  $this.Signal=$this.Native.Signal
 }
 [SignalGraph.Signal] Construct([object]$configuration){return $this.Native.Construct($configuration)}
 [SignalGraph.Signal] Invoke([string]$slot,[string]$activity,[SignalGraph.Signal]$conduction,[object]$plan,[SignalGraph.Signal]$item){return $this.Native.Invoke($slot,$activity,$conduction,$plan,$item)}
}
function Resolve-Data_AzureSql {return [Data_AzureSql]::new()}
function ConvertTo-AzureSqlJsonResult {
 [CmdletBinding()]
 param(
  [Parameter(Mandatory)][ValidateSet('Write','Query','Delete','Admin')][string]$Operation,
  [object]$Value,
  [AllowNull()][Nullable[int]]$DefaultRowsAffected=$null,
  [object]$OutputParameters=$null
 )
 return [SovereignTrust.Adapters.Data.AzureSqlJsonResult]::Convert($Operation,$Value,$DefaultRowsAffected,$OutputParameters)
}
Export-ModuleMember -Function Resolve-Data_AzureSql,ConvertTo-AzureSqlJsonResult