using System;
using System.Collections;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;
using SignalGraph;
using V = SovereignTrust.Foundation.Utilities.Values.NativeValues;
namespace SovereignTrust.Adapters.Lifecycle;
internal static class LifecycleValues
{
    internal static Signal Read(object value,string path,string level="Critical") => Paths.ResolvePathFromDictionary(value,path,level,null);
    internal static object Get(object value,string key,object fallback=null) => V.Members(V.Unwrap(value)).FirstOrDefault(p=>p.Key.Equals(key,StringComparison.OrdinalIgnoreCase)) is var p && p.Key!=null ? V.Unwrap(p.Value):fallback;
    internal static string Text(object value)=>value is bool b ? b?"True":"False":V.Text(value);
    internal static string S(object value,string key,string fallback="")=>Text(Get(value,key,fallback));
    internal static Dictionary<string,object> D(params object[] pairs){var d=new Dictionary<string,object>(StringComparer.Ordinal);for(int i=0;i<pairs.Length;i+=2)d.Add((string)pairs[i],pairs[i+1]);return d;}
    internal static object[] Items(object value)=>V.Items(value);
    internal static object Normalize(object value)
    {
        if(value==null)throw new ArgumentException("Configuration required.");
        bool Has(string key)=>V.Members(value).Any(p=>p.Key.Equals(key,StringComparison.OrdinalIgnoreCase));
        object Exact(object host,string key)=>V.Members(host).FirstOrDefault(p=>p.Key==key).Value;
        if(!Has("SchemaVersion")&&!Has("Routes")&&Get(value,"Resource") is not Array)return value;
        foreach(var p in V.Members(value))foreach(var key in new[]{"SchemaVersion","Routes","Addresses","Address","Resource"})if(p.Key.Equals(key,StringComparison.OrdinalIgnoreCase)&&p.Key!=key)throw new ArgumentException("Wrong-case reserved field.");
        if(Exact(value,"SchemaVersion") is not int and not long||Text(Exact(value,"SchemaVersion"))!="2"||Has("Addresses")||Has("Address")||Has("Resource")||Exact(value,"Routes") is not Array)throw new ArgumentException("Invalid Conduction route schema.");
        var routes=Items(Exact(value,"Routes"));if(routes.Length!=2)throw new ArgumentException("Exactly source/modules routes required.");
        var keys=new[]{"source","modules"};var addresses=new object[2];
        for(int i=0;i<2;i++){var names=V.Members(routes[i]).Select(p=>p.Key).ToArray();if(names.Length!=2||!names.Contains("Key",StringComparer.Ordinal)||!names.Contains("Address",StringComparer.Ordinal)||Text(Exact(routes[i],"Key"))!=keys[i]||Exact(routes[i],"Address") is not string address||string.IsNullOrWhiteSpace(address)||Regex.IsMatch(address,@"\[[A-Za-z][A-Za-z0-9_.]*\."))throw new ArgumentException("Invalid Conduction route.");addresses[i]=address;}
        var clone=V.Members(V.Clone(value)).ToDictionary(p=>p.Key,p=>p.Value,StringComparer.Ordinal);clone.Remove("SchemaVersion");clone.Remove("Routes");clone["Addresses"]=addresses;return clone;
    }
}
