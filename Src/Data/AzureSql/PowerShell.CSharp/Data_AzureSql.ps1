class Data_AzureSql {
    [object]$MappedAdapter
    [SignalGraph.Signal]$Signal
    [object]$Configuration

    Data_AzureSql() {}
    Data_AzureSql([object]$mappedAdapter) { $this.MappedAdapter = $mappedAdapter }

    [SignalGraph.Signal] Construct([object]$dictionary) {
        $opSignal = [SignalGraph.Signal]::Start('Data_AzureSql.Construct') | Select-Object -Last 1
        try {
            if ($null -eq $dictionary) { throw 'AzureSql configuration is required.' }
            $resolved = Resolve-RemainingResourceRoutesJacket -Jacket $dictionary -Family AzureSql | Select-Object -Last 1
            if ($resolved.Failure() -or -not $resolved.HasResult()) {
                return $opSignal.MergeSignal($resolved).LogCritical('SQL jacket is invalid.')
            }
            $dictionary = $resolved.GetResult()
            $this.Configuration = $dictionary
            $this.Signal = [SignalGraph.Signal]::Start('Data_AzureSql') | Select-Object -Last 1
            $jacket = [SignalGraph.Signal]::Start('Data_AzureSql.Configuration') | Select-Object -Last 1
            $jacket.SetResult($dictionary) | Out-Null
            $this.Signal.SetJacket($jacket) | Out-Null
            $opSignal.SetResult($this)
        }
        catch {
            $null = $opSignal.LogCritical('Could not construct AzureSql adapter.')
        }
        return $opSignal
    }

    [SignalGraph.Signal] Invoke([string]$Slot, [string]$Activity, [SignalGraph.Signal]$ConductionSignal, [object]$Plan, [SignalGraph.Signal]$ItemSignal) {
        return Invoke-Data_AzureSql -Adapter $this -Slot $Slot -Activity $Activity -ConductionSignal $ConductionSignal -Plan $Plan -ItemSignal $ItemSignal | Select-Object -Last 1
    }
}

function Resolve-Data_AzureSql { return [Data_AzureSql]::new() }
