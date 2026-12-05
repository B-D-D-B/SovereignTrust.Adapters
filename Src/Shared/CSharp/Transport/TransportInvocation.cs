using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using SignalGraph;
using V = SovereignTrust.Foundation.Utilities.Values.NativeValues;

namespace SovereignTrust.Adapters.Transport;

public delegate Signal MappedTransportInvocation(string adapter, string activity, Signal conduction, object plan, Signal item);
public delegate Signal CondenserTransportInvocation(string slot, string activity, Signal conduction, object plan, Signal item);

internal static class TransportValues
{
    internal static object Get(object value, string name, object fallback = null)
        => V.Members(V.Unwrap(value)).FirstOrDefault(p => string.Equals(p.Key, name, StringComparison.OrdinalIgnoreCase)) is var p && p.Key != null ? V.Unwrap(p.Value) : fallback;
    internal static bool Has(object value, string name) => V.Members(V.Unwrap(value)).Any(p => p.Key.Equals(name, StringComparison.OrdinalIgnoreCase));
    internal static string Text(object value) => value is bool b ? b ? "True" : "False" : V.Text(value);
    internal static string S(object value, string name, string fallback = "") => Text(Get(value, name, fallback));
    internal static Dictionary<string, object> D(params object[] pairs) { var result = new Dictionary<string, object>(StringComparer.Ordinal); for (int n = 0; n < pairs.Length; n += 2) result.Add((string)pairs[n], pairs[n + 1]); return result; }
    internal static Signal Fail(Signal op, string message) => op.LogMessage("Critical", message);
    internal static Signal Warn(Signal op, string message) => op.LogMessage("Warning", message);
    internal static Signal Send(MappedTransportInvocation callback, string adapter, string activity, Signal conduction, object plan, Signal item)
        => callback?.Invoke(adapter, activity, conduction, plan, item) ?? throw new InvalidOperationException("Mapped invocation is unavailable.");
    internal static bool Merge(Signal op, Signal result) { if (result == null) throw new InvalidOperationException("Callback returned no Signal."); op.MergeSignal(result); return result.Failure(); }
    internal static object Read(object value, string path, object fallback = null) => V.Read(value, path, fallback);
    internal static object[] Items(object value) => V.Items(value);
    internal static void Append(List<object> values, object value) { if (value is Array array) foreach (var item in array) values.Add(item); else values.Add(value); }
    internal static object Clone(object value) => V.Clone(value);
    internal static object Plan(object config) => D("Config", config);
    internal static string Json(object value) => V.Json(value, true);
    internal static int Int(object value) => Convert.ToInt32(V.Unwrap(value), CultureInfo.InvariantCulture);
    internal static void Attach(Signal signal, object jacket) { var child = SignalGraph.Signal.Start(signal.Name + ".Jacket"); child.SetResult(jacket); signal.SetJacket(child); }
}
