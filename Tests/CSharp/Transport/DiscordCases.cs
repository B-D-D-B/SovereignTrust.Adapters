using System;
using System.Linq;
using Microsoft.Extensions.Logging;
using SignalGraph;
using SovereignTrust.Adapters.Transport;
using SovereignTrust.Foundation.Classes.Conduction;
using V = SignalGraph.ValueData;
using static TransportCaseData;

public static class DiscordCases
{
    sealed class ThrowingPathValue { public object Value => throw new InvalidOperationException("fixture getter"); }
    internal sealed class PathLog : ILogger
    {
        public int Critical;
        public readonly System.Collections.Generic.List<LogLevel> Events = new();
        public IDisposable BeginScope<TState>(TState state) => null;
        public bool IsEnabled(LogLevel level) => true;
        public void Log<TState>(LogLevel level, EventId id, TState state, Exception error, Func<TState, Exception, string> format) { Events.Add(level); if (level == LogLevel.Critical) Critical++; }
    }
    public static void Run()
    {
        Program.Check("Path.CanonicalDefaultsPresenceAndMerge", () => {
            var previous = Signal.Logger; var logger = new PathLog(); Signal.Logger = logger;
            try {
                var source = D("Null", null, "False", false, "Zero", 0, "Empty", "");
                foreach (object fallback in new object[] { null, false, 0, "" }) {
                    foreach (var level in new[] { SignalLevel.Unspecified, SignalLevel.Critical, SignalLevel.Information, SignalLevel.Warning }) {
                        var before = logger.Events.Count; var owner = Signal.Start("owner");
                        var child = TransportValues.Read(source, "Missing", fallback, level: level);
                        owner.MergeSignal(child); owner.MergeSignal(child);
                        var effective = level == SignalLevel.Unspecified ? SignalLevel.Critical : level;
                        Program.Need(Equals(child.Result, fallback) && child.PathOutcome.ResolutionStatus == (fallback == null ? PathResolutionStatus.Missing : PathResolutionStatus.Defaulted));
                        Program.Need(owner.Failure() == (effective == SignalLevel.Critical) && ReferenceEquals(owner.Entries.Single(), child.Entries.Single()) && logger.Events.Count == before + 1);
                        Program.Need(owner.PathOutcome == null && owner.Result == null);
                    }
                }
                var required = TransportValues.Read(source, "Missing");
                Program.Need(required.Failure() && required.PathOutcome.ResolutionStatus == PathResolutionStatus.Missing);
                foreach (var key in new[] { "Null", "False", "Zero", "Empty" }) {
                    var before = logger.Events.Count; var child = TransportValues.Read(source, key, "fallback");
                    Program.Need(!child.Failure() && child.PathOutcome.ResolutionStatus == PathResolutionStatus.Found && Equals(child.Result, source[key]) && logger.Events.Count == before);
                }
            } finally { Signal.Logger = previous; }
        });
        foreach (string path in new[] { "@.Body[", "@.Body.Value" }) Program.Check("Path.HandleFailureOwnedOnce." + path, () => {
            int calls = 0; var adapter = new DiscordBotAdapter((_, _, _, _, _) => { calls++; return Signal.Start("unexpected"); }); adapter.Construct(Discord);
            var prior = Signal.Logger; var log = new PathLog(); Signal.Logger = log;
            try {
                var result = adapter.Invoke("Owned", "HandleMessage", Signal.Start("context"), D("Config", D(), "Path", path), Item(D("Id", "channel", "Body", new ThrowingPathValue())));
                Program.Need(result.Failure() && !result.HasResult() && calls == 0 && result.Entries.Count(entry => entry.Level == SignalLevel.Critical) == 1 && log.Critical == 1);
                Program.Need(result.Entries.Single(entry => entry.Level == SignalLevel.Critical).Exception != null);
            } finally { Signal.Logger = prior; }
        });
        Program.Check("Path.CallbackOriginalReturnedAndMergedOnce", () => {
            int calls = 0; Signal original = null;
            var adapter = new DiscordBotAdapter((_, _, _, _, _) => { calls++; return original = TransportValues.Read(D(), "broken["); }); adapter.Construct(Discord);
            var previous = Signal.Logger; var logger = new PathLog(); Signal.Logger = logger;
            try {
                var result = adapter.Invoke("Owned", "SendMessage", Signal.Start("context"), Plan(D("Content", new string('x', 2001))), Item(D("Id", "channel")));
                Program.Need(result.Failure() && !result.HasResult() && calls == 1 && result.Entries.Count == 1 && logger.Critical == 1 && ReferenceEquals(result.Entries.Single(), original.Entries.Single()));
            } finally { Signal.Logger = previous; }
        });
        foreach (int width in new[] { 0, 1, 2000, 2001, 4000 }) Program.Check("Send." + width, () => { var r = new RecordingTransport(); var a = new DiscordBotAdapter(r.Mapped); Good(a.Construct(Discord)); var item = Item(D("Id", "channel")); var op = new Conductor().InvokeBusiness(a, "Owned", "SendMessage", r.Conduction, Plan(D("Content", new string('a', width))), item); Good(op); Program.Need(op.HasResult() && Items(op.GetResult()).Length == Math.Max(1, (width + 1999) / 2000)); Program.Need(r.Calls.Count == Math.Max(1, (width + 1999) / 2000)); Program.Need(r.Calls.All(c => ReferenceEquals(c.Conduction, r.Conduction) && ReferenceEquals(c.Item, item) && c.Activity == "Post")); var combined = string.Concat(r.Calls.Select(c => V.Text(SignalPath.Resolve(source: V.Parse(SignalGraph.ValueData.Text(SignalPath.Resolve(source: c.Plan, path: "Config.Body").Result)), path: "content").Result))); Program.Need(combined == new string('a', width)); });
        Program.Check("Split.EmptyBeforeBadWidth", () => { var a = new DiscordBotAdapter(null); Program.Need(a.SplitContent(null, 0).SequenceEqual(new[] { "" })); Program.Need(a.SplitContent("abcde", 2).SequenceEqual(new[] { "ab", "cd", "e" })); bool thrown = false; try { a.SplitContent("x", 0); } catch (ArgumentException) { thrown = true; } Program.Need(thrown); });
        Program.Check("Split.Utf16", () => { var a = new DiscordBotAdapter(null); string text = "a\ud83d\ude00b"; var chunks = a.SplitContent(text, 2); Program.Need(chunks.Length == 2 && string.Concat(chunks) == text && chunks[0][1] == '\ud83d'); });
        foreach (string behavior in new[] { "Failure", "Throw" }) Program.Check("FailureNoSecondSend." + behavior, () => { var r = new RecordingTransport { Behavior = behavior }; var a = new DiscordBotAdapter(r.Mapped); a.Construct(Discord); var op = a.Invoke("Owned", "SendMessage", r.Conduction, Plan(D("Content", new string('a', 2001))), Item(D("Id", "channel"))); Bad(op); Program.Need(!op.HasResult() && r.Calls.Count == 1); });
        Program.Check("SendFile.CaseAndReference", () => { var r = new RecordingTransport(); var a = new DiscordBotAdapter(r.Mapped); a.Construct(Discord); string path = "owned-attachment-not-opened"; Good(a.Invoke("Owned", "SendFile", r.Conduction, Plan(D("Content", "caption", "FullPath", path)), Item(D("Id", "channel")))); var config = Get(r.Calls.Single().Plan, "Config"); Program.Need(ReferenceEquals(Get(config, "AttachmentPath"), path) && ReferenceEquals(SignalPath.Resolve(source: Get(config, "Form"), path: "'files[0]'").Result, path)); Program.Need(V.Members(V.Parse(V.Text(Get(Get(config, "Form"), "payload_json")))).Single().Key == "Content"); });
        Program.Check("Read.LiteralPostGet", () => { var r = new RecordingTransport { Response = new[] { D("id", "a"), D("id", "b") } }; var a = new DiscordBotAdapter(r.Mapped); a.Construct(Discord); var item = Item(D("Id", "channel")); var op = a.Invoke("Owned", "ReadBatch", r.Conduction, Plan(D("PollUntilResponse", false, "MessageLimit", 2, "PollingDelayMS", 1)), item); Good(op); Program.Need(ReferenceEquals(op.GetResult(), r.Response) && r.Calls.Single().Activity == "Post" && SignalGraph.ValueData.Text(SignalPath.Resolve(source: r.Calls[0].Plan, path: "Config.Method").Result) == "Get"); });
        Program.Check("Read.MissingReplyDataOwnedAndContinues", () => {
            var r = new RecordingTransport { Response = new[] { D("id", "new") } }; var a = new DiscordBotAdapter(r.Mapped); a.Construct(Discord);
            var prior = Signal.Logger; var log = new PathLog(); Signal.Logger = log;
            try {
                var op = a.Invoke("Owned", "ReadBatch", r.Conduction, D("Config", D("PollUntilResponse", false, "MessageLimit", 1, "PollingDelayMS", 1), "Path", "@.Prior"), Item(D("Id", "channel")));
                Good(op); Program.Need(ReferenceEquals(op.GetResult(), r.Response) && r.Calls.Count == 1);
                Program.Need(op.Entries.Count == 2 && op.Entries.All(e => e.Level == SignalLevel.Information) && log.Events.SequenceEqual(new[] { LogLevel.Information, LogLevel.Information }));
            } finally { Signal.Logger = prior; }
        });
        Program.Check("Handle.LiveValue", () => { var r = new RecordingTransport(); var a = new DiscordBotAdapter(r.Mapped); a.Construct(Discord); var value = D("Name", "owned"); var item = Item(D("Body", value)); var configuredPlan = D("Config", D(), "Path", "@.Body"); var op = a.Invoke("Owned", "HandleMessage", r.Conduction, configuredPlan, item); Good(op); Program.Need(ReferenceEquals(op.GetResult(), value) && r.Calls.Count == 0); });
        Program.Check("NullConstructAndConduction", () => { var a = new DiscordBotAdapter(null); Bad(a.Construct(null)); Bad(a.Invoke("x", "SendMessage", null, null, null)); });
        Program.Check("UnknownNoEffects", () => { var r = new RecordingTransport(); var a = new DiscordBotAdapter(r.Mapped); a.Construct(Discord); var op = a.Invoke("Owned", "Unknown", r.Conduction, Plan(D()), Item(D())); Good(op); Program.Need(!op.HasResult() && r.Calls.Count == 0); });
    }
    public static void CorrectedHandleOnly()
    {
        Program.Check("Handle.LiveValue.Corrected", () => { var r = new RecordingTransport(); var a = new DiscordBotAdapter(r.Mapped); a.Construct(Discord); var value = D("Name", "owned"); var item = Item(D("Body", value)); var op = a.Invoke("Owned", "HandleMessage", r.Conduction, D("Config", D(), "Path", "@.Body"), item); Good(op); Program.Need(ReferenceEquals(op.GetResult(), value) && r.Calls.Count == 0); });
        Program.Check("Handle.BarePath.Counterfactual", () => { var r = new RecordingTransport(); var a = new DiscordBotAdapter(r.Mapped); a.Construct(Discord); var item = Item(D("Body", D("Name", "owned"))); var op = a.Invoke("Owned", "HandleMessage", r.Conduction, Plan(D()), item); Good(op); Program.Need(!op.HasResult() && r.Calls.Count == 0); });
    }}
