# 🧩 SovereignTrust.Adapters

**Adapters for SovereignTrust Attachment System**  
_Repository of modular PowerShell adapters for runtime memory, file systems, and external services._

---

## 📦 Purpose

This repository provides **pluggable adapters** for the SovereignTrust protocol. Each adapter defines a specific interaction layer (e.g. local storage, Azure queues) and includes all necessary modules, manifests, and runtime trainers for integration into SovereignTrust’s signal-driven, memory-sovereign runtime.

Adapters are hosted under:
```
/Src/{Kind}/{Subkind}/PowerShell/
```

Each folder contains:
- `.psd1` — Module definition
- `.psm1` — PowerShell implementation
- `.Manifest.ps1` — Sovereign manifest structure
- `.Trainer.ps1` — Setup/configuration automation
- `.Manifest.json` — Serialized identity and wire binding
- `*.ps1` — Optional test harnesses or examples

---

## 📂 Current Adapters

### 📮 Azure Storage Queue
```
Src/Queue/AzureStorageQueue/PowerShell/
```
Enables SovereignTrust to relay and receive messages via Azure Storage Queues.

Files:
- `Queue_AzureStorageQueue.psm1`
- `Queue_AzureStorageQueue.psd1`

### 🗂 Local File System
```
Src/Storage/LocalFileSystem/PowerShell/
```
Provides read/write access to local disk storage as a memory attachment.

Files:
- `SovereignTrust.Adapters.Storage.LocalFileSystem.psm1`
- `SovereignTrust.Adapters.Storage.LocalFileSystem.Manifest.json`
- `SovereignTrust.Adapters.Storage.LocalFileSystem.Trainer.ps1`

---

## 🛠 How to Use

1. Add to your local or remote SovereignTrust runtime with `Import-Module`.
2. Run the `Trainer.ps1` script to configure paths and test functionality.
3. Register the adapter in your Graph using:
```powershell
$graph.RegisterResultAsSignal("Storage", $adapterInstance)
```

4. Reference with a VirtualPath like:
```
@@@Storage[Path='Logs/Summary.json']
```

---

## Ownership and collaboration

BDDB LLC is the current copyright holder for the rights it owns in this project. Silicon Dream Artists SPC collaborates on the project. Licensed under MIT.

## 📜 License

MIT License • © 2025 Silicon Dream Artists (SDA)

See `LICENSE` for full terms.

---

## ✨ Maintained by Neural Alchemist + Shadow PhanTom


> SignalPath source migration (2026-12-09): current native source uses named `SignalPath.Resolve(source: item, path: "Config.Enabled", defaultValue: PathDefault.Supplied(false))` calls and explicitly merges diagnostics into the owning Signal with `GetValue(owner: operation)`, or carries them through `GetValueOrThrow()` and a `PathOperationException` catch. `Status` distinguishes missing/defaulted values from a found null; defaults preserve false, zero and empty values and do not hide malformed paths or access errors. Literal-member access uses `PathMembers`; configuration writes use `SignalPath.Set(source: plan, path: "Config.Method", value: "Post")` and check the returned mutation. Set upserts by default; `noReplace: true` rejects an existing member, including null. Supported existing `Mutations` operations retain their symbolic/live-identity behavior. Build and run against one coherent four-DLL `NativeValuesDependencyRoot` with recorded source/artifact provenance. The existing Harness developer lifecycle creates and selects immutable local source packages; production selection and remote publication are separate. Historical packages/acceptance records remain unchanged; PowerShell runtime compatibility remains retired in the new Foundation closure.

> Breaking configuration syntax (2026-12-09): quote literal member names containing dots or brackets, such as `%.@.'Rows[1]'` and `%.@.'Rows[-1]'`. These select the exact literal keys, including a present null, even when a separate `Rows` array exists. Unquoted `%.@.Rows[0]` selects an actual array element; an absent array or out-of-range nonnegative index is Missing, and an unquoted negative index is InvalidPath. Use `PathMembers.TryGet` for direct literal-member access. Unknown external configuration is not automatically rewritten; migrate known literal paths explicitly. SignalGraph .3 has no numeric-bracket literal fallback.

> Canonical path operations return `Signal` with raw payload in `Result`. Merge each returned operation into the actual owner, check `Failure()` before dependent work, then consume the payload. Presence and mutation facts remain on the child's immutable runtime-only `PathOutcome`; Found-null is distinct from absence and parent merge does not copy outcome metadata. Resolve's optional `object defaultValue = null` treats omitted and explicit-null as no default; nonnull false, zero and empty values are valid defaults. Retired wrapper/accessor/carrier APIs and `PathDefault` are not supported. Four concrete levels remain `Unspecified=0`, `Information=1`, `Warning=2`, `Critical=3`; only Resolve/Remove missing policy normalizes omitted/Unspecified to Critical. Preserve deliberate source-backed Information/Warning continuation, original entry references and one originating logger event; merging never replays diagnostics. This is a source/ABI break requiring one coherent rebuilt SignalGraph/Foundation/Shared/consumer closure. Azure blob Config.SignalLevel remains a textual boundary with Critical default; external Microsoft/Azure transport fields and quoted-literal syntax are unchanged.
