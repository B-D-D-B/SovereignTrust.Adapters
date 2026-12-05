using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using Newtonsoft.Json.Linq;
using SignalGraph;
using V=SovereignTrust.Foundation.Utilities.Values.NativeValues;
using SovereignTrust.Foundation.Classes.Adapters.Condenser;
namespace SovereignTrust.Adapters.Intelligence;
internal static class Iv {
 internal static readonly string[] ReasoningEfforts={"none","minimal","low","medium","high","xhigh","max"};
 internal static object U(object x)=>V.Unwrap(x is JValue j?j.Value:x);
 internal static object G(object x,string key){x=U(x);if(x==null)return null;if(x is IDictionary d)return U(d[key]);if(x is JObject o)return U(o.GetValue(key,StringComparison.OrdinalIgnoreCase));return V.Member(x,key,out var value)?U(value):null;}
 internal static bool H(object x,string key){x=U(x);if(x is IDictionary d)return d.Contains(key);if(x is JObject o)return o.Properties().Any(p=>p.Name.Equals(key,StringComparison.OrdinalIgnoreCase));return V.Member(x,key,out _);}
 internal static string[] Keys(object x){x=U(x);if(x is IDictionary d)return d.Keys.Cast<object>().Select(k=>k as string??throw new ArgumentException("field")).ToArray();if(x is JObject o)return o.Properties().Select(p=>p.Name).ToArray();return V.Members(x).Select(p=>p.Key).ToArray();}
 internal static bool Object(object x)=>U(x) is IDictionary or JObject || V.IsMetadataObject(U(x));
 internal static object[] A(object x){x=U(x);if(x==null)return new object[]{null};if(x is string||x is IDictionary||x is JObject)return new[]{x};if(x is IEnumerable en)return en.Cast<object>().Select(U).ToArray();return new[]{x};}
 internal static string T(object x)=>V.Text(U(x));
 internal static string S(object x,string key)=>T(G(x,key));
 internal static bool Truth(object x){x=U(x);return x switch{null=>false,bool b=>b,string s=>s.Length>0,Array a=>a.Length>1||a.Length==1&&Truth(a.GetValue(0)),int n=>n!=0,long n=>n!=0,decimal n=>n!=0,double n=>n!=0,_=>true};}
 internal static Dictionary<string,object> D(params object[] p){var d=new Dictionary<string,object>(StringComparer.Ordinal);for(int i=0;i<p.Length;i+=2)d.Add((string)p[i],p[i+1]);return d;}
 internal static bool Int(object x)=>U(x) is int or long;
 internal static bool Nonempty(object x)=>U(x) is string s&&!string.IsNullOrWhiteSpace(s);
 internal static string Required(object x){if(!Nonempty(x))throw new ArgumentException("string");return (string)U(x);}
 internal static void Fields(object x,string[] allowed,string[] required){if(!Object(x))throw new ArgumentException("object");var keys=Keys(x);if(keys.Any(k=>!allowed.Contains(k,StringComparer.Ordinal))||required.Any(k=>!keys.Contains(k,StringComparer.Ordinal)))throw new ArgumentException("field");}
 internal static Signal Path(object x,string path,string level="Critical"){var s=SignalGraph.Signal.Start("Resolve-PathFromDictionary",x);try{if(V.TryRead(x,path,out var value)&&value!=null)s.SetResult(value);else s.LogMessage(level,"No supplied path resolved: "+path);}catch(Exception e){s.LogMessage("Critical",e.Message,null,e);}return s;}
 internal static object Read(object x,string path)=>V.Read(x,path);
 internal static void Attach(Signal s,object x){var j=SignalGraph.Signal.Start(s.Name+".Jacket");j.SetResult(x);s.SetJacket(j);}
 internal static object Clone(object p)=>MemoryCondenser.ClonePlan(p);
 internal static bool Put(Signal op,object host,string path,object value){var s=Mutations.AddPathToDictionary(host,path,value);op.MergeSignal(s);return !s.Failure();}
 internal static string Json(object x,bool pretty=false,int depth=100){Depth(x,0,depth);return V.Json(x,pretty);}
 static void Depth(object x,int at,int max){x=U(x);if(x==null||x is string||x.GetType().IsPrimitive||x is decimal)return;if(at>max)throw new ArgumentException("JSON depth exceeds source limit");if(x is IEnumerable en&&x is not IDictionary&&x is not JObject){foreach(var e in en)Depth(e,at+1,max);}else foreach(var key in Keys(x))Depth(G(x,key),at+1,max);}
 internal static object Parse(string text)=>JToken.Parse(text);
 internal static string Normalized(string text,object usage=null){var d=D("choices",new[]{D("message",D("role","assistant","content",text))});if(usage!=null)d["usage"]=usage;return Json(d);}
 internal static Signal Handle(Signal op,object plan,Signal item,Signal conduction, SovereignTrust.Adapters.Transport.CondenserTransportInvocation format,bool codex=false,bool openai=false){var p=G(plan,"Path");if(codex&&!Nonempty(p))throw new ArgumentException("HandleMessage requires Plan.Path.");var message=Path(item,T(p));op.MergeSignal(message);if(message.Failure()||codex&&!message.HasResult())return op;var f=Path(plan,"Format","Information");var value=f.HasResult()?f.GetResult():null;bool apply=codex?value!=null&&!string.IsNullOrWhiteSpace(T(value)):Truth(value);if(apply){var fs=SignalGraph.Signal.Start("Intelligence.Format",item);fs.SetJacket(message);if(item.GetPointer()!=null)fs.SetPointer((Graph)item.GetPointer());var result=format?.Invoke("Format",T(value),conduction,plan,fs)??throw new InvalidOperationException("Formatter unavailable.");op.MergeSignal(result);if(result.Failure()||!result.HasResult())return op;if(!codex)message.SetResult(result.GetResult());else{op.SetResult(result.GetResult());return op;}}if(message.HasResult())op.SetResult(message.GetResult());return op;}
}