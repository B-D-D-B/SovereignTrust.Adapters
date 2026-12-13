using System;
using System.Collections.Generic;
using System.Linq;
using Microsoft.Extensions.Logging;
using SignalGraph;
using SovereignTrust.Adapters.Lifecycle;
using V = SignalGraph.ValueData;

partial class Program
{
    sealed class LevelAccessProbe { public int Reads; public object Value { get { Reads++; return true; } } }
    sealed class LevelLogger : ILogger
    {
        public readonly List<LogLevel> Events = new();
        public IDisposable BeginScope<TState>(TState state) => null;
        public bool IsEnabled(LogLevel level) => true;
        public void Log<TState>(LogLevel level, EventId id, TState state, Exception error, Func<TState, Exception, string> format) => Events.Add(level);
    }
    static Dictionary<string, object> RouteConfiguration(object version = null) => D("SchemaVersion", version ?? 2, "Routes", new object[] { D("Key", "source", "Address", "source-path"), D("Key", "modules", "Address", "module-path") });
    static Dictionary<string, object> Route(Dictionary<string, object> configuration, int index) => (Dictionary<string, object>)((object[])configuration["Routes"])[index];
    static void RejectRoute(object configuration, string message)
    {
        try { LifecycleValues.Normalize(configuration); }
        catch (ArgumentException error) { Need(error.Message == message, error.Message); return; }
        throw new InvalidOperationException("Expected rejection: " + message);
    }
    static void Values()
    {
        Check("Level.CanonicalMissingAndValidationBeforeEffects", () => {
            var previous = Signal.Logger; var logger = new LevelLogger(); Signal.Logger = logger;
            try {
                var owner = Signal.Start("level-owner");
                var missing = LifecycleValues.Read(D(), "Missing", SignalLevel.Unspecified);
                owner.MergeSignal(missing); owner.MergeSignal(missing);
                Need(missing.Failure() && owner.Entries.Count == 1 && ReferenceEquals(owner.Entries[0], missing.Entries[0]) && logger.Events.SequenceEqual(new[] { LogLevel.Critical }), "Original Critical entry/event once without carrier");
                var concrete = Signal.Start("concrete").LogMessage(SignalLevel.Unspecified, "concrete");
                Need(concrete.Entries.Single().LevelValue == 0 && !concrete.Failure(), "Concrete Unspecified remains rank zero");
                foreach (var invalid in new[] { (SignalLevel)(-1), (SignalLevel)999 }) {
                    var probe = new LevelAccessProbe(); var before = logger.Events.Count;
                    try { LifecycleValues.Read(probe, "Value", invalid); throw new Exception("Undefined helper severity accepted"); } catch (ArgumentException) { }
                    Need(probe.Reads == 0 && logger.Events.Count == before, "Undefined rejects before access/logging");
                }
            } finally { Signal.Logger = previous; }
        });
        Check("Values.FirstIgnoreCaseMemberAndNullFallback", () => {
            var marker = new object(); var fallback = new object(); var dictionary = D("Value", marker, "value", "second", "Null", null);
            Need(ReferenceEquals(LifecycleValues.Get(dictionary, "VALUE"), marker), "First match identity");
            Need(LifecycleValues.Get(dictionary, "NULL", fallback) == null && ReferenceEquals(LifecycleValues.Get(dictionary, "missing", fallback), fallback), "Null versus missing fallback");
            Need(ReferenceEquals(LifecycleValues.Get(null, "missing", fallback), fallback), "Null host fallback");
        });
        Check("Values.TextDictionaryAndItemBoundaries", () => {
            Need(LifecycleValues.Text(false) == "False" && LifecycleValues.Text(true) == "True" && LifecycleValues.S(D(), "missing", "fallback") == "fallback", "Boolean/string defaults");
            var marker = new object(); var dictionary = LifecycleValues.D("Key", marker, "key", null);
            Need(dictionary.Count == 2 && ReferenceEquals(dictionary["Key"], marker) && dictionary.Keys.SequenceEqual(new[] { "Key", "key" }), "Ordinal ownership/order");
            var items = LifecycleValues.Items(new object[] { marker, null }); Need(items.Length == 2 && ReferenceEquals(items[0], marker) && items[1] == null && LifecycleValues.Items(null).Length == 0, "Items identity/null");
        });
        Check("Values.ReadResultAndMissingSeverity", () => {
            var marker = new object(); var dictionary = D("Value", marker);
            var result = LifecycleValues.Read(dictionary, "Value"); Need(!result.Failure() && ReferenceEquals(result.GetResult(), marker), "Read identity");
            var missing = LifecycleValues.Read(dictionary, "missing", SignalLevel.Information); Need(!missing.Failure() && !missing.HasResult(), "Optional missing path");
        });
        foreach (SignalLevel level in new[] { SignalLevel.Unspecified, SignalLevel.Information, SignalLevel.Warning, SignalLevel.Critical }) Check("Path.ReadOwnerSeverity." + level, () => {
            var owner = Signal.Start("owner"); Signal result = null;
            result = LifecycleValues.Read(D(), "Missing", level);
            owner.MergeSignal(result); owner.MergeSignal(result);
            var effective = level == SignalLevel.Unspecified ? SignalLevel.Critical : level;
            Need(owner.Entries.Count == 1 && owner.Entries[0].Level == effective && owner.Failure() == (effective == SignalLevel.Critical), "Selected absence retained once");
            if (result != null) Need(ReferenceEquals(owner.Entries[0], result.Entries[0]), "Original diagnostic entry identity");
        });
        Check("Values.LegacyReferenceAndNullConfiguration", () => {
            var legacy = D("addresses", new object[] { "source", "modules" }); Need(ReferenceEquals(LifecycleValues.Normalize(legacy), legacy), "Legacy early return/reference");
            RejectRoute(null, "Configuration required.");
        });
        Check("Values.NormalizedCloneAndOrderedAddresses", () => {
            var configuration = RouteConfiguration(); var nested = D("Value", 7); configuration["Extra"] = nested; var before = V.Json(configuration);
            var result = (Dictionary<string, object>)LifecycleValues.Normalize(configuration);
            Need(!ReferenceEquals(result, configuration) && V.Json(configuration) == before && !ReferenceEquals(result["Extra"], nested), "Clone/source immutability");
            Need(!result.ContainsKey("SchemaVersion") && !result.ContainsKey("Routes") && result.Comparer.Equals(StringComparer.Ordinal), "Removed schema and ordinal output");
            Need(((object[])result["Addresses"]).Cast<string>().SequenceEqual(new[] { "source-path", "module-path" }), "source/modules address order");
        });
        Check("Values.NativeVersionTypesOnly", () => {
            foreach (object version in new object[] { 2, 2L }) Need(LifecycleValues.Normalize(RouteConfiguration(version)) != null, "Native version2");
            foreach (object version in new object[] { "2", 2d, 2m, true, 1, 3L }) RejectRoute(RouteConfiguration(version), "Invalid Conduction route schema.");
            var nullVersion = RouteConfiguration(); nullVersion["SchemaVersion"] = null; RejectRoute(nullVersion, "Invalid Conduction route schema.");
        });
        Check("Values.ReservedCaseIsExact", () => {
            foreach (string key in new[] { "SchemaVersion", "Routes", "Addresses", "Address", "Resource" }) {
                var configuration = RouteConfiguration(); var value = configuration.TryGetValue(key, out var existing) ? existing : null;
                configuration.Remove(key); configuration[key.ToLowerInvariant()] = value; RejectRoute(configuration, "Wrong-case reserved field.");
            }
        });
        Check("Values.ForbiddenLegacyFieldsInSchema", () => {
            foreach (string key in new[] { "Addresses", "Address", "Resource" }) { var configuration = RouteConfiguration(); configuration[key] = null; RejectRoute(configuration, "Invalid Conduction route schema."); }
        });
        Check("Values.RoutesRequireArrayAndExactlyTwo", () => {
            foreach (object value in new object[] { null, "text", new List<object>() }) { var configuration = RouteConfiguration(); configuration["Routes"] = value; RejectRoute(configuration, "Invalid Conduction route schema."); }
            foreach (int count in new[] { 0, 1, 3 }) { var configuration = RouteConfiguration(); configuration["Routes"] = new object[count]; RejectRoute(configuration, "Exactly source/modules routes required."); }
        });
        Check("Values.RouteFieldNamesAndOrder", () => {
            foreach (string mutation in new[] { "extra", "missing", "case", "order" }) {
                var configuration = RouteConfiguration(); var route = Route(configuration, 0);
                if (mutation == "extra") route["Extra"] = "value";
                else if (mutation == "missing") route.Remove("Key");
                else if (mutation == "case") { route["key"] = route["Key"]; route.Remove("Key"); }
                else { route["Key"] = "modules"; Route(configuration, 1)["Key"] = "source"; }
                RejectRoute(configuration, "Invalid Conduction route.");
            }
        });
        Check("Values.RouteAddressTypeLiteralAndWhitespace", () => {
            foreach (int index in new[] { 0, 1 })
                foreach (object value in new object[] { null, 7, "", " ", "[Config.Value]" }) { var configuration = RouteConfiguration(); Route(configuration, index)["Address"] = value; RejectRoute(configuration, "Invalid Conduction route."); }
        });
        Check("Values.RejectionPreservesSource", () => {
            var configuration = RouteConfiguration(); Route(configuration, 1)["Key"] = "Modules"; var before = V.Json(configuration);
            RejectRoute(configuration, "Invalid Conduction route."); Need(V.Json(configuration) == before, "No mutation on reject");
        });
    }
}
