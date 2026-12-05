using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using SignalGraph;
using V = SovereignTrust.Foundation.Utilities.Values.NativeValues;

namespace SovereignTrust.Adapters.Storage;

public delegate Signal MappedStorageInvocation(string adapter, string activity, Signal conduction, object plan, Signal item);

internal static class StorageValues
{
    public static object Get(object value, string name, bool exact = false) => V.Members(value).FirstOrDefault(p => string.Equals(p.Key, name, exact ? StringComparison.Ordinal : StringComparison.OrdinalIgnoreCase)).Value;
    public static bool Has(object value, string name, bool exact = false) => V.Members(value).Any(p => string.Equals(p.Key, name, exact ? StringComparison.Ordinal : StringComparison.OrdinalIgnoreCase));
    public static string Text(object value) => value is bool b ? b ? "True" : "False" : V.Text(value);
    public static string S(object value, string name, string fallback = "") => Get(value, name) is { } result ? Text(result) : fallback;
    public static Dictionary<string, object> D(params object[] pairs)
    {
        var result = new Dictionary<string, object>(StringComparer.Ordinal);
        for (var i = 0; i < pairs.Length; i += 2) result.Add((string)pairs[i], pairs[i + 1]);
        return result;
    }
    public static bool Structured(object value) => value is IDictionary || value is object[] || V.IsMetadataObject(value);
    public static Signal Fail(Signal signal, string message) => signal.LogMessage("Critical", message);
    public static string Suffix(string path, string suffix) => !string.IsNullOrEmpty(suffix) && !path.EndsWith(suffix, StringComparison.OrdinalIgnoreCase) ? path + suffix : path;
    public static string EncodedPath(string path) => string.Join("/", path.Split('/').Select(Uri.EscapeDataString));
    public static object Plan(object config) => D("Config", config);
    public static Signal Send(MappedStorageInvocation dispatch, string method, Signal conduction, object config, Signal item)
        => dispatch == null ? throw new InvalidOperationException("Mapped REST invocation is unavailable.") : dispatch("Condenser.Rest", method, conduction, Plan(config), item);
    public static object[] Array(object value) => value is Array array ? array.Cast<object>().ToArray() : throw new ArgumentException("Array required.");

    // PowerShell wildcard grammar used by the characterized List helpers, without a shell dependency.
    static Regex Wildcard(string pattern)
    {
        var regex = new StringBuilder("\\A");
        for (var i = 0; i < pattern.Length; i++)
        {
            var ch = pattern[i];
            if (ch == '`') { if (++i == pattern.Length) regex.Append(Regex.Escape("`")); else regex.Append(Regex.Escape(pattern[i].ToString())); }
            else if (ch == '*') regex.Append(".*");
            else if (ch == '?') regex.Append('.');
            else if (ch == '[')
            {
                var end = pattern.IndexOf(']', i + 1);
                if (end < 0 || end == i + 1) throw new ArgumentException("Invalid wildcard character class.");
                regex.Append('[');
                for (var j = i + 1; j < end; j++)
                {
                    var c = pattern[j];
                    if (c == '`' && j + 1 < end) regex.Append(Regex.Escape(pattern[++j].ToString()));
                    else if (c is '\\' or '^') regex.Append('\\').Append(c);
                    else regex.Append(c);
                }
                regex.Append(']'); i = end;
            }
            else regex.Append(Regex.Escape(ch.ToString()));
        }
        return new Regex(regex.Append("\\z").ToString(), RegexOptions.IgnoreCase | RegexOptions.Singleline, TimeSpan.FromSeconds(1));
    }
    internal static bool MatchesWildcard(string value, string pattern) => Wildcard(pattern).IsMatch(value);
    public static object ListResult(List<Dictionary<string, object>> items, object config)
    {
        var sort = S(config, "SortBy"); if (string.IsNullOrWhiteSpace(sort)) sort = "FileName";
        var direction = S(config, "SortDirection"); if (string.IsNullOrWhiteSpace(direction)) direction = "Descending";
        var canonicalSort = new[] { "FileName", "DateTime", "Size" }.FirstOrDefault(n => n.Equals(sort, StringComparison.OrdinalIgnoreCase)) ?? throw new ArgumentException("Invalid List SortBy.");
        if (!new[] { "Ascending", "Descending" }.Contains(direction, StringComparer.OrdinalIgnoreCase)) throw new ArgumentException("Invalid List SortDirection.");
        var filter = S(config, "Filter");
        if (!string.IsNullOrWhiteSpace(filter)) { var pattern = Wildcard(filter); items = items.Where(x => pattern.IsMatch(Text(x["FileName"]))).ToList(); }
        var multiplier = direction.Equals("Descending", StringComparison.OrdinalIgnoreCase) ? -1 : 1;
        items.Sort((a, b) =>
        {
            var av = a[canonicalSort]; var bv = b[canonicalSort];
            if (av == null && bv != null) return 1;
            if (av != null && bv == null) return -1;
            if (av != null && bv != null)
            {
                var c = canonicalSort == "Size" ? Convert.ToInt64(av).CompareTo(Convert.ToInt64(bv)) : canonicalSort == "DateTime" ? DateTime.Parse(Text(av), CultureInfo.InvariantCulture).CompareTo(DateTime.Parse(Text(bv), CultureInfo.InvariantCulture)) : StringComparer.OrdinalIgnoreCase.Compare(Text(av), Text(bv));
                if (c != 0) return multiplier * Math.Sign(c);
            }
            var tie = StringComparer.OrdinalIgnoreCase.Compare(Text(a["FileName"]), Text(b["FileName"]));
            if (tie != 0) return tie;
            tie = StringComparer.OrdinalIgnoreCase.Compare(Text(a["VirtualPath"]), Text(b["VirtualPath"]));
            return tie != 0 ? tie : StringComparer.Ordinal.Compare(Text(a["VirtualPath"]), Text(b["VirtualPath"]));
        });
        return D("Items", items.Cast<object>().ToArray(), "Count", items.Count);
    }
    public static string ListType(object config)
    {
        // Validate all options before the Directory early return, as in the original helper.
        var sort = S(config, "SortBy"); var direction = S(config, "SortDirection");
        if (!string.IsNullOrWhiteSpace(sort) && !new[] { "FileName", "DateTime", "Size" }.Contains(sort, StringComparer.OrdinalIgnoreCase)) throw new ArgumentException("Invalid List SortBy.");
        if (!string.IsNullOrWhiteSpace(direction) && !new[] { "Ascending", "Descending" }.Contains(direction, StringComparer.OrdinalIgnoreCase)) throw new ArgumentException("Invalid List SortDirection.");
        var type = S(config, "Type"); if (string.IsNullOrWhiteSpace(type)) type = "File";
        if (!new[] { "File", "Directory" }.Contains(type, StringComparer.OrdinalIgnoreCase)) throw new ArgumentException("Invalid List Type.");
        return type;
    }
}
