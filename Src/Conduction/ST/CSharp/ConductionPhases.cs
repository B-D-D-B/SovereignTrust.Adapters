using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using SignalGraph;
using static SovereignTrust.Adapters.Lifecycle.LifecycleValues;
using V = SignalGraph.ValueData;
namespace SovereignTrust.Adapters.Lifecycle;

public sealed partial class ConductionSTAdapter
{
    public Signal RunPhaseSet(Signal conduction, Signal item, object plan)
    {
        var operation = SignalGraph.Signal.Start("Invoke-ConductionPhaseSet " + S(plan, "Name"), conduction);
        var excludeFromTelemetry = V.Truth(Get(plan, "ExcludeFromTelemetry", false));
        Signal previous = null;
        foreach (var phaseSignal in Items(item.GetJacketResult()).Cast<Signal>())
        {
            int repeatCount, repeatDelayMilliseconds;
            try
            {
                var count = SignalPath.Resolve(source: phaseSignal, path: "%.@.RepeatCount", defaultValue: 0, missingSeverity: SignalLevel.Information);
                operation.MergeSignal(count);
                if (count.Failure()) return operation;
                repeatCount = Convert.ToInt32(count.Result);
                var delay = SignalPath.Resolve(source: phaseSignal, path: "%.@.RepeatDelayMS", defaultValue: 0, missingSeverity: SignalLevel.Information);
                operation.MergeSignal(delay);
                if (delay.Failure()) return operation;
                repeatDelayMilliseconds = Convert.ToInt32(delay.Result);
            }
            catch (Exception error) { return operation.LogMessage(SignalLevel.Critical, "Invalid repeat configuration.", null, error); }
            int iteration = 0;
            while (true)
            {
                iteration++;
                var phase = ((Signal)phaseSignal.GetJacket()).GetResult();
                var signal = SignalGraph.Signal.Start("Invoke-ConductionPhase: '" + S(phase, "Name") + "' for plan: '" + S(plan, "Name") + "'. Run: " + iteration, conduction);
                signal.SetJacket(conduction);
                signal.SetControl(conduction.GetControl(true));
                if (!excludeFromTelemetry)
                {
                    signal.AddTag("ConductionPhase");
                    foreach (var pair in D("SignalType", "ConductionPhase", "ConductionId", conduction.Id, "OperationId", conduction.Id, "SuboperationId", signal.Id, "ConductionPhaseId", signal.Id, "PlanId", conduction.GetProperty("PlanId"), "PlanName", conduction.GetProperty("PlanName"), "PhaseId", Get(phase, "Id"), "PhaseName", Get(phase, "Name"), "State", "Started", "StartedAt", DateTime.UtcNow))
                    {
                        signal.AddProperty(pair.Key, pair.Value);
                    }
                    signal.MergeSignal(previous);
                    Telemetry(conduction, signal);
                }
                phaseSignal.SetResult(item);
                previous = RunPhase(signal, phaseSignal, plan);
                if (!excludeFromTelemetry)
                {
                    signal.MergeSignal(previous);
                    signal.ModifiedDate = DateTime.UtcNow;
                    signal.AddProperty("State", "Completed");
                    signal.AddProperty("EndedAt", DateTime.UtcNow);
                    Telemetry(conduction, signal);
                }
                if (operation.MergeSignalAndVerifyFailure(previous))
                {
                    return operation;
                }
                if (iteration > repeatCount && repeatCount != -1)
                {
                    break;
                }
                Thread.Sleep(repeatDelayMilliseconds);
            }
        }
        return operation;
    }
    public Signal RunPhase(Signal conduction, Signal item, object plan)
    {
        var operation = SignalGraph.Signal.Start("Invoke-ConductionPhase  " + S(plan, "Name"), conduction);
        var errors = new List<string>();
        object phase = null;
        bool success = true;
        try
        {
            var description = Read(plan, "Description", SignalLevel.Information);
            operation.MergeSignal(description);
            if (description.Failure()) return operation;
            if (description.HasResult())
            {
                operation.LogMessage(SignalLevel.Information, Text(description.GetResult()), new[] { "Verbose" });
            }
            if (conduction == null)
            {
                return operation.LogMessage(SignalLevel.Critical, "Signal is null.");
            }
            if (item == null)
            {
                return operation.LogMessage(SignalLevel.Critical, "ItemSignal is null.");
            }
            var resolved = Read(item, "%.@", SignalLevel.Warning);
            operation.MergeSignal(resolved);
            if (resolved.Failure())
            {
                return operation;
            }
            phase = resolved.GetResult();
            var target = SignalGraph.Signal.Start("Resolve-ConductionPlanRoute.Target", operation);
            if (item.HasResult())
            {
                target = (Signal)item.GetResult();
                if (target.HasResult())
                {
                    target = (Signal)target.GetResult();
                }
            }
            var generated = Condense("Memory", "Generate", (Signal)conduction.GetControl(true), phase, target);
            if (operation.MergeSignalAndVerifyFailure(generated))
            {
                return operation;
            }
            var mappings = Read(phase, "Mappings", SignalLevel.Information);
            operation.MergeSignal(mappings);
            if (mappings.Failure()) return operation;
            if (mappings.HasResult())
            {
                foreach (var step in Items(mappings.GetResult()).OrderBy(v => int.TryParse(Text(Get(v, "Order")), out int n) ? n : 999999).ThenBy(v => S(v, "Name").Trim(), StringComparer.CurrentCultureIgnoreCase))
                {
                    var child = SignalGraph.Signal.Start("Invoke-ConductionPhase:Step", conduction);
                    var name = S(step, "Name").Trim();
                    if (name == "")
                    {
                        name = "UnnamedStep";
                    }
                    var activity = S(step, "Activity").Trim();
                    if (activity == "")
                    {
                        child.LogMessage(SignalLevel.Information, "Step '" + name + "' missing Activity.");
                    }
                    else
                    {
                        try
                        {
                            var action = S(step, "Action").Trim();
                            if (action != "" && !action.Equals("Invoke-MappedAdapter", StringComparison.OrdinalIgnoreCase))
                            {
                                throw new ArgumentException("A parameter cannot be found that matches parameter name 'FunctionName'.");
                            }
                            var result = mapped?.Invoke(S(step, "Adapter").Trim(), activity, conduction, step, item) ?? throw new InvalidOperationException("Mapped invocation unavailable.");
                            child.MergeSignal(result);
                            if (result.Failure()) { operation.MergeSignal(child); return operation; }
                            child.MergeSignal(Mutations.AddPathToDictionary(dictionary: step, path: "Status", value: result.Success() ? "Success" : "Failed"));
                            if (child.Failure()) { operation.MergeSignal(child); return operation; }
                        }
                        catch (Exception error) { child.LogMessage(SignalLevel.Critical, "Exception executing step '" + name + "': " + error.Message, null, error); child.MergeSignal(Mutations.AddPathToDictionary(dictionary: step, path: "Status", value: "Failed")); }
                    }
                    operation.MergeSignal(child);
                    if (!child.Success())
                    {
                        return operation;
                    }
                }
            }
            var post = Read(phase, "PostMappings", SignalLevel.Information);
            operation.MergeSignal(post);
            if (post.Failure()) return operation;
            if (post.Failure())
            {
                return operation.LogMessage(SignalLevel.Critical, "Memory.Generate failed while resolving PostMappings.");
            }
            if (post.HasResult())
            {
                var result = Condense("Memory", "Generate", (Signal)conduction.GetControl(true), D("Mappings", post.GetResult(), "ReturnItemSignal", true), target);
                if (operation.MergeSignalAndVerifyFailure(result))
                {
                    return operation;
                }
            }
            operation.MergeSignal(Mutations.AddPathToDictionary(dictionary: phase, path: "Status", value: success ? "Success" : "Failed"));
            if (operation.Failure()) return operation;
            if (errors.Count > 0)
            {
                operation.MergeSignal(Mutations.AddPathToDictionary(dictionary: phase, path: "ErrorLog", value: errors.ToArray()));
                if (operation.Failure()) return operation;
            }
            item.SetResult(phase);
        }
        catch (Exception error) { operation.LogMessage(SignalLevel.Critical, "🔥 Exception during Invoke-ConductionPhase: " + error.Message, null, error); }
        if (operation.Failure()) return operation;
        operation.SetResult(item);
        return operation;
    }
}
