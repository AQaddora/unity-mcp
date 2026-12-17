# Review notes for #1527: ExecuteCode on .NET 10 (Unity 7000)

PR: `fix/execute-code-codedom-on-dotnet` into `beta`, one commit (8f8c05a9), +68/-1 in two files. The logs and screenshots say 75048593: that is the same commit before I fixed its author line. The tree is identical.

## The problem

Unity 7000 compiles Editor scripts against .NET 10. On .NET 10, `ExecuteCode.cs` doesn't compile:

```
Editor/Tools/ExecuteCode.cs(336,43): error CS1069: The type name 'CSharpCodeProvider' could not be found in the namespace 'Microsoft.CSharp'. This type has been forwarded to assembly 'System.CodeDom ...'
Editor/Tools/ExecuteCode.cs(338,42): error CS1069: ... 'CompilerParameters' ...
Editor/Tools/ExecuteCode.cs(352,34): error CS1069: ... 'CompilerError' ...
```

All three errors are in one file, but they fail the whole `MCPForUnity.Editor` assembly. The MCP window and every tool are gone, including for people who never call `execute_code`.

## Root cause

On .NET (Core / 5+) the CodeDom compiler types were moved out to the `System.CodeDom` package, and the Editor assembly doesn't reference it. Adding that reference wouldn't help. On .NET, `CSharpCodeProvider.CompileAssemblyFromSource` throws `PlatformNotSupportedException` (see the third screenshot below). The CodeDom backend can't work there. Roslyn can.

## The fix

`MCPForUnity/Editor/Tools/ExecuteCode.cs`:

- The two CodeDom `using`s and the body of `CodeDomCompile` are behind `#if !NET5_0_OR_GREATER`, which is the guard the issue suggests and the reporter already uses locally on 7000.0.0a22.
- A new `internal static readonly bool CodeDomAvailable` is `false` on .NET and `true` on Mono.
- When CodeDom isn't available:
  - `compiler='codedom'` returns an error that says to install Roslyn (Deps tab of Window > MCP for Unity, or add `Microsoft.CodeAnalysis.CSharp`) and use `auto` or `roslyn`. The response data keeps `compiler = "codedom"`.
  - `compiler='auto'` without Roslyn returns the same message instead of falling back to CodeDom.
  - `compiler='roslyn'` without Roslyn gives the same message, because the old one told people to try `codedom`.
- On Mono, every one of these paths runs the same code as before.

`TestProjects/UnityMCPTests/Assets/Tests/EditMode/Tools/ExecuteCodeTests.cs`:

- The test file had the same problem: its helpers call `CSharpCodeProvider` directly, so on .NET the EditMode test assembly wouldn't compile either. The CodeDom `using`s, the CodeDom-only tests and their helpers are behind the same guard. They still run on Mono.
- Two new tests:
  - `CodeDomAvailable_FollowsRuntime` runs everywhere and checks the flag against `Environment.Version.Major`.
  - `Execute_CodedomBackend_OnDotNet_PointsToRoslyn` checks the new error on .NET and is ignored on Mono.

### Why `#if` and not a `Unity*Compat` shim

CONTRIBUTING asks for `Unity*Compat.cs` shims over `#if UNITY_*_OR_NEWER`. That rule is about Unity API versions. This split is by runtime (Mono vs .NET), the types don't exist at compile time on one side, and there is one call site. The repo already guards by runtime the same way in `StdioBridgeHost.cs` (`NETSTANDARD2_1 || NET6_0_OR_GREATER`).

## How it was tested

### What was run

A script (`run.sh` + `inner.sh`, attached next to this file) does four things on Linux x64:

1. Takes the Editor reference DLLs out of the public `unityci/editor:ubuntu-6000.0.75f1-base-3` image (the repo's `defaultVersion`). It doesn't start the Editor, so it needs no licence.
2. Compiles four assemblies the way Unity would: `MCPForUnity.Runtime`, `MCPForUnity.Editor`, `TestAsmdef` and the EditMode test assembly `MCPForUnityTests.EditMode`. It does this for `beta` (e73e87fe) and for the fix (75048593), and for two targets:
   - Mono: Unity's own reference set, defines and Roslyn, the same inputs as `tools/compile-check.sh`.
   - .NET 10: the same Unity DLLs and defines, with Unity's .NET Framework and netstandard references swapped for the .NET 10 reference pack (SDK 10.0.405). `NET_4_6`, `NET_UNITY_4_8` and `ENABLE_MONO` are dropped, and `NET10_0` plus `NET5_0_OR_GREATER` through `NET10_0_OR_GREATER` are added.
3. Runs the repo's `tools/compile-check.sh` on the fix (Mono, win/osx/linux).
4. Runs a small .NET 10 console program (`demo/`) that feeds an `execute_code`-style snippet to CodeDom and to Roslyn.

### Results

| | Runtime | Editor | TestAsmdef | EditMode tests |
|---|---|---|---|---|
| Mono, beta | pass | pass | pass | pass |
| Mono, fix | pass | pass | pass | pass |
| .NET 10, beta | pass | **fail: the 3 CS1069 errors from the issue, same lines** | not reached | not reached |
| .NET 10, fix | pass | pass | pass | pass |

On .NET 10 the beta run gives the issue's errors at the same lines and columns. Those three errors are the only ones. With the fix, the Editor and the EditMode test assembly compile with zero errors.

![compile matrix](1527-compile-matrix.png)

The repo's own compile check passes on the fix for win, osx and linux:

![tools/compile-check.sh](1527-ci-compile-check.png)

On .NET 10, CodeDom throws `PlatformNotSupportedException`, `NET5_0_OR_GREATER` is defined, and Roslyn compiles and runs the same snippet (result 2):

![.NET 10: CodeDom vs Roslyn](1527-net10-codedom-vs-roslyn.png)

Raw logs are in `logs/`.

### What was not run

- **The EditMode suite was not run inside a Unity Editor.** There is no headless Unity 7000 image (GameCI has none), and I don't have a 7000 Editor. The test assemblies compile on both runtimes, but the tests themselves haven't executed. The Mono run is left to the repo's Unity test workflow and to maintainers.
- The .NET 10 check uses Unity 6000.0's API with .NET 10's base library. A real 7000 Editor may differ in its own Unity API, but those differences are outside this change. The CodeDom errors come from the .NET 10 BCL, and the compile reproduces them exactly.
- No Python changes, so the Python tests weren't run.

A run on 7000.0.0a22 by someone who has it would close the gap. The quick checks: the package compiles, `execute_code` with `compiler='codedom'` returns the Roslyn message, and with Roslyn installed `compiler='auto'` runs `return 1 + 1;`.

## Risk

Low.

- Mono (every Unity version the package supports today): the compiled output doesn't change, apart from the new flag and the message for `compiler='roslyn'` without Roslyn. That message used to suggest `codedom`, and it still does on Mono. Mono builds of the Editor and the test assembly pass above, and `tools/compile-check.sh` passes on all three platforms.
- .NET: `codedom` was never going to work there, so the behaviour change is "doesn't compile" to "compiles, and returns a clear error for the one backend that can't run".
- One assumption: Unity 7000 defines `NET5_0_OR_GREATER`. The reporter says `NET10_0` is defined and their local patch uses this guard. If a future Unity defined only `NET10_0`, the symptom would be the same CS1069 errors, not a silent misbehaviour.
- Overlap with other open PRs that touch `ExecuteCode.cs` (checked with `git merge-tree` against beta on 17 Dec): #1455 and #1499 merge cleanly with this one. #1522 conflicts in `CodeDomCompile` and the CodeDom tests, because it edits the same block this PR puts behind the guard. Whichever lands second needs a small rebase. I'm happy to do it if this one goes second.
