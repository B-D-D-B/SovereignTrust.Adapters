using System;
using System.Linq;
using SignalGraph;
using SovereignTrust.Adapters.Transport;
using SovereignTrust.Foundation.Wrappers.Adapters;
using static SovereignTrust.Adapters.Lifecycle.LifecycleValues;
using V = SignalGraph.ValueData;
namespace SovereignTrust.Adapters.Lifecycle;

public sealed partial class ConductionSTAdapter : IAdapterInvoker
{
    readonly MappedTransportInvocation mapped; readonly CondenserTransportInvocation condenser;
    public object MappedAdapter
    {
        get;
    }
    public Signal Signal
    {
        get; set;
    }
    public ConductionSTAdapter(MappedTransportInvocation mapped, CondenserTransportInvocation condenser) : this(null, mapped, condenser) { }
    public ConductionSTAdapter(object mappedAdapter, MappedTransportInvocation mapped, CondenserTransportInvocation condenser)
    {
        MappedAdapter = mappedAdapter;
        this.mapped = mapped;
        this.condenser = condenser;
    }
    public Signal Construct(object dictionary)
    {
        var operation = SignalGraph.Signal.Start("Conduction_ST");
        try
        {
            if (dictionary == null)
            {
                return operation.LogMessage(SignalLevel.Critical, "Cannot construct Conduction_ST — provided dictionary is null.");
            }
            dictionary = Normalize(dictionary);
            Signal = SignalGraph.Signal.Start("Conduction_ST");
            Signal.SetJacketResult(dictionary);
            operation.LogMessage(SignalLevel.Information, "Conduction_ST constructed successfully with provided jacket.");
        }
        catch (Exception error) { operation.LogMessage(SignalLevel.Critical, "Conduction jacket is invalid. " + error.Message, null, error); }
        return operation;
    }
    Signal Condense(string slot, string activity, Signal conduction, object plan, Signal item) => condenser?.Invoke(slot, activity, conduction, plan, item) ?? throw new InvalidOperationException("Condenser invocation unavailable.");
    void Telemetry(Signal conduction, Signal item)
    {
        if (mapped == null)
        {
            throw new InvalidOperationException("Mapped invocation unavailable.");
        }
        mapped("Satellite.Telemetry", "EmitSignalFull", conduction, D(), item);
    }
    public Signal Invoke(string slot, string activity, Signal conduction, object plan, Signal item)
    {
        var outer = SignalGraph.Signal.Start("Token_Environment.Invoke");
        try
        {
            var result = Run(conduction, plan, item);
            outer.MergeSignal(result);
            if (result.Success())
            {
                outer.SetResult(result.GetResult());
                outer.LogMessage(SignalLevel.Information, "✅ Ran successfully.");
            }
        }
        catch (Exception error) { outer.LogMessage(SignalLevel.Critical, "🔥 Exception in Token_Environment.Invoke: " + error.Message, null, error); }
        return outer;
    }
    Signal Run(Signal conduction, object plan, Signal item)
    {
        var operation = SignalGraph.Signal.Start("Conduction_ST:" + S(plan, "Name"));
        var control = conduction.GetControl(true);
        bool excludeFromTelemetry = V.Truth(Get(plan, "ExcludeFromTelemetry", false));
        var signal = SignalGraph.Signal.Start("Conduction_ST:" + S(plan, "Name"));
        signal.SetControl(control);
        if (!excludeFromTelemetry)
        {
            signal.AddTag("Conduction");
            signal.AddProperty("SignalType", "Conduction");
            signal.AddProperty("ConductionId", signal.Id);
            signal.AddProperty("OperationId", signal.Id);
            signal.AddProperty("State", "Started");
            signal.AddProperty("StartedAt", DateTime.UtcNow);
            signal.AddProperty("PlanId", Get(plan, "Id"));
            signal.AddProperty("PlanName", Get(plan, "Name"));
            Telemetry(conduction, signal);
        }
        try
        {
            var gridPlan = D("Name", "GridPhases", "Description", "Places the phases in the Grid (of the ItemSignal)", "SourceAdapter", "Condenser.Conduit", "SourceActivity", "Graph", "Path", "%.@.Phases", "Key", "Adapters");
            var planSignal = SignalGraph.Signal.Start("Conduction Plan Signal");
            planSignal.SetJacketResult(plan);
            var grid = Condense("Conduit", "Graph", signal, gridPlan, planSignal);
            if (operation.MergeSignalAndVerifyFailure(grid))
            {
                return operation;
            }
            var phases = Read(plan, "Phases");
            if (operation.MergeSignalAndVerifyFailure(phases))
            {
                return operation;
            }
            void Process(string depends)
            {
                var selected = NextPhaseSet(depends, phases, grid);
                if (operation.MergeSignalAndVerifyFailure(selected))
                {
                    return;
                }
                var set = Items(selected.GetResult());
                if (set.Length == 0)
                {
                    return;
                }
                var phaseGraph = SignalGraph.Signal.Start("Conduction Plan Signal");
                phaseGraph.SetJacket(selected);
                phaseGraph.SetResult(item);
                var invoked = RunPhaseSet(signal, phaseGraph, plan);
                operation.MergeSignal(invoked);
                if (invoked.Success())
                {
                    foreach (var value in Items(((Signal)phaseGraph.GetJacket()).GetResult()))
                    {
                        var name = Read(value, "%.@.Name");
                        operation.MergeSignal(name);
                        if (name.Failure()) return;
                        operation.MergeSignal(Mutations.AddPathToDictionary(dictionary: value, path: "@.Plan", value: plan));
                        if (operation.Failure()) return;
                        Process(Text(name.GetResult()));
                        if (operation.Failure()) return;
                    }
                }
            }
            Process("");
            if (operation.Failure()) return operation;
            if (!excludeFromTelemetry)
            {
                signal.MergeSignal(new[] { operation }, null, "Skip");
                signal.AddProperty("State", "Completed");
                signal.ModifiedDate = DateTime.UtcNow;
                signal.AddProperty("EndedAt", DateTime.UtcNow);
                Telemetry(conduction, signal);
            }
        }
        catch (Exception error) { operation.LogMessage(SignalLevel.Critical, "🔥 Exception during Invoke-Conduction_ST: " + error.Message, null, error); }
        return operation;
    }
    public Signal NextPhaseSet(string dependsOn, Signal phaseArray, Signal grid)
    {
        var operation = SignalGraph.Signal.Start("Invoke-Conduction_ST_GetNextPhaseSet");
        try
        {
            var phases = phaseArray.GetResult();
            if (phases == null)
            {
                operation.SetResult(Array.Empty<object>());
                return operation;
            }
            var name = (dependsOn ?? "").Trim();
            var candidates = new System.Collections.Generic.List<(object Phase, string Name, int Order, string[] Deps)>();
            foreach (var value in Items(phases).Where(p => p != null))
            {
                var phase = value;
                if (phase is System.Collections.IDictionary dictionary && dictionary.Count == 1) phase = dictionary[dictionary.Keys.Cast<object>().First()];
                var phaseName = Read(phase, "Name", SignalLevel.Warning);
                operation.MergeSignal(phaseName);
                if (phaseName.Failure()) return operation;
                var phaseOrder = Read(phase, "Order", SignalLevel.Warning);
                operation.MergeSignal(phaseOrder);
                if (phaseOrder.Failure()) return operation;
                var dependencies = Read(phase, "DependsOn", SignalLevel.Warning);
                operation.MergeSignal(dependencies);
                if (dependencies.Failure()) return operation;
                var deps = dependencies.Result is string text ? text.Split(',').Select(v => v.Trim()).Where(v => v != "").ToArray()
                    : dependencies.Result is System.Collections.IEnumerable ? Items(dependencies.Result).Select(Text).Select(v => v.Trim()).Where(v => v != "").ToArray() : Array.Empty<string>();
                candidates.Add((phase, Text(phaseName.Result).Trim(), int.TryParse(Text(phaseOrder.Result), out int order) ? order : 999999, deps));
            }
            var selected = candidates.Where(p => p.Name != "" && (name == "" ? p.Deps.Length == 0 || p.Deps.Contains("*") : p.Deps.Contains(name, StringComparer.OrdinalIgnoreCase) || p.Deps.Contains("*")))
                .OrderBy(p => p.Order).ThenBy(p => p.Name, StringComparer.CurrentCultureIgnoreCase);
            var results = new System.Collections.Generic.List<object>();
            foreach (var phase in selected)
            {
                var resolved = Read(grid, "@.#." + phase.Name);
                operation.MergeSignal(resolved);
                if (resolved.Failure()) return operation;
                results.Add(resolved.Result);
            }
            operation.SetResult(results.ToArray());
        }
        catch (Exception error) { operation.LogMessage(SignalLevel.Critical, "Exception in Invoke-Conduction_ST_GetNextPhaseSet: " + error.Message, null, error); }
        return operation;
    }
}
