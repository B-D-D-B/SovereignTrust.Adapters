using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.Loader;
using System.Security.Cryptography;
using System.Text.Json;
using SignalGraph;
using SovereignTrust.Adapters.Storage;
using SovereignTrust.Foundation.Classes.Conduction;

public static class Program
{
    public static readonly List<object> Results = new();
    public static int Failed;
    public static void Need(bool value, string message) { if (!value) throw new InvalidOperationException(message); }
    public static void Check(string id, Action body)
    {
        try { body(); Results.Add(new { Id = id, Pass = true }); }
        catch (Exception error) { Failed++; Results.Add(new { Id = id, Pass = false, Error = error.ToString() }); Console.WriteLine("FAIL " + id + " " + error); }
    }
    public static int Main(string[] args)
    {
        var receipt = args[Array.IndexOf(args, "--receipt") + 1];
        var rootIndex = Array.IndexOf(args, "--root"); if (rootIndex < 0 || rootIndex + 1 >= args.Length) throw new ArgumentException("--root owned output directory required"); var root = Path.GetFullPath(args[rootIndex + 1]); Directory.CreateDirectory(root);
        try { StorageCases.Run(root); AdditionalCases.Run(root); DeleteCases.Run(root); }
        catch (Exception error) { Failed++; Results.Add(new { Id = "Fixture.SetupUnhandled", Pass = false, Error = error.ToString() }); Console.WriteLine("FAIL Fixture.SetupUnhandled " + error); }
        var assemblies = new[] { typeof(AzureKeyVaultAdapter).Assembly, typeof(Conductor).Assembly, typeof(Signal).Assembly, typeof(Newtonsoft.Json.JsonConvert).Assembly, typeof(Microsoft.Extensions.Logging.ILogger).Assembly }.Select(a => new { Identity = a.FullName, Path = a.Location, Sha256 = Convert.ToHexString(SHA256.HashData(File.ReadAllBytes(a.Location))), ALC = AssemblyLoadContext.GetLoadContext(a)?.Name }).ToArray();
        File.WriteAllText(receipt, JsonSerializer.Serialize(new { Pass = Results.Count - Failed, Fail = Failed, Total = Results.Count, Cases = Results, Assemblies = assemblies, NetworkCalls = 0, Providers = "Recording transport through actual native Conductor only", OriginalBackendParity = false }, new JsonSerializerOptions { WriteIndented = true }));
        Console.WriteLine($"StorageDirect {Results.Count - Failed}/{Failed}/{Results.Count}");
        return Failed == 0 ? 0 : 1;
    }
}
