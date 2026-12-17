## Description

On Unity 7000 (.NET 10), `ExecuteCode.cs` fails with CS1069 on `CSharpCodeProvider`, `CompilerParameters` and `CompilerError`. That fails the whole `MCPForUnity.Editor` assembly, so every MCP tool goes down. CodeDom can't compile on .NET at all (`PlatformNotSupportedException`), so this puts the CodeDom code behind `#if !NET5_0_OR_GREATER`. On .NET, `codedom` (and `auto` without Roslyn) now returns an error that points to installing Roslyn. Mono doesn't change.

Full review notes (root cause, test matrix, screenshots, risk): [REVIEW-1527.md](https://github.com/AQaddora/unity-mcp/blob/pr-assets/1527/REVIEW-1527.md)

## Type of Change
- [x] Bug fix (non-breaking change that fixes an issue)
- [x] Test update

## Changes Made
- `ExecuteCode.cs`: CodeDom usings and `CodeDomCompile` body guarded; new `CodeDomAvailable` flag and a Roslyn pointer message for the .NET paths.
- `ExecuteCodeTests.cs`: CodeDom-only tests and helpers guarded the same way, so the EditMode test assembly compiles on .NET; two new tests.

## Compatibility / Package Source
- Unity version(s) tested: compile only, against Unity 6000.0.75f1 reference DLLs, on Mono and on .NET 10. No Unity Editor run (no Unity 7000 image exists).
- Package source used: this branch, `file:` checkout.

## Testing/Screenshots/Recordings
- [x] Package import/compile check: on .NET 10, beta fails with the issue's 3 errors at the same lines, and the fix compiles the Editor and the EditMode test assemblies. Mono passes before and after, and `tools/compile-check.sh` passes on win/osx/linux.
- [ ] Unity EditMode tests: not run in an Editor. The test assembly compiles on both runtimes. Left to CI and maintainers.

![compile matrix](https://github.com/AQaddora/unity-mcp/raw/pr-assets/1527/1527-compile-matrix.png)

## Related Issues
Fixes #1527

🤖 Generated with [Claude Code](https://claude.com/claude-code)
