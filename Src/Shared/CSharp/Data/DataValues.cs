using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using SignalGraph;
using V = SovereignTrust.Foundation.Utilities.Values.NativeValues;

namespace SovereignTrust.Adapters.Data;
internal static class DataValues
{
    public static object Get(object value, string name, object fallback = null) => V.Members(value).FirstOrDefault(p => string.Equals(p.Key, name, StringComparison.OrdinalIgnoreCase)) is var p && p.Key != null ? V.Unwrap(p.Value) : fallback;
    public static bool Has(object value, string name) => V.Members(value).Any(p => string.Equals(p.Key, name, StringComparison.OrdinalIgnoreCase));
    public static bool Exact(object value, string name) => V.Members(value).Any(p => p.Key == name);
    public static string Text(object value) => value is bool b ? b ? "True" : "False" : V.Text(value);
    public static string S(object value, string name, string fallback = "") => Text(Get(value, name, fallback));
    public static Dictionary<string, object> D(params object[] pairs) { var d = new Dictionary<string, object>(StringComparer.Ordinal); for (int i=0;i<pairs.Length;i+=2) d.Add((string)pairs[i],pairs[i+1]); return d; }
    public static object[] A(object value) => V.Items(V.Unwrap(value));
    public static bool Structured(object value) => V.Unwrap(value) is IDictionary || V.IsMetadataObject(value);
    public static bool Truth(object value) => value != null && (value is bool b ? b : value is string s ? s.Length != 0 : value is int n ? n != 0 : true);
    public static Signal Fail(Signal op,string message) => op.LogMessage("Critical",message);
    public static int Int(object value,int min,int max) { if(value==null || value is bool || !int.TryParse(Text(value),NumberStyles.Integer,CultureInfo.InvariantCulture,out int n) || n<min || n>max) throw new ArgumentException("Invalid integer."); return n; }
}
