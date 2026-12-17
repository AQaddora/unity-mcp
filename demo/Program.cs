using System;
using System.CodeDom.Compiler;
using System.IO;
using System.Linq;
using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CSharp;

// Shows on .NET 10 (the runtime Unity 7000 Editors use): CodeDom can't compile, Roslyn can.
Console.WriteLine($"Runtime: {System.Runtime.InteropServices.RuntimeInformation.FrameworkDescription}, Environment.Version.Major = {Environment.Version.Major}");
#if NET5_0_OR_GREATER
Console.WriteLine("NET5_0_OR_GREATER is defined, so the fix compiles the CodeDom code out here.");
#endif
const string src = "public static class Snippet { public static object Run() { return 1 + 1; } }";
try
{
    using var provider = new CSharpCodeProvider();
    var r = provider.CompileAssemblyFromSource(new CompilerParameters { GenerateInMemory = true }, src);
    Console.WriteLine("CodeDom: compiled (unexpected)");
}
catch (Exception e) { Console.WriteLine($"CodeDom: CompileAssemblyFromSource threw {e.GetType().FullName}: {e.Message}"); }

var refs = ((string)AppContext.GetData("TRUSTED_PLATFORM_ASSEMBLIES")).Split(Path.PathSeparator).Select(p => MetadataReference.CreateFromFile(p));
var comp = CSharpCompilation.Create("Snippet", new[] { CSharpSyntaxTree.ParseText(src) }, refs, new CSharpCompilationOptions(OutputKind.DynamicallyLinkedLibrary));
using var ms = new MemoryStream();
var emit = comp.Emit(ms);
if (emit.Success)
{
    var asm = System.Reflection.Assembly.Load(ms.ToArray());
    Console.WriteLine($"Roslyn: compiled and ran the snippet, result = {asm.GetType("Snippet").GetMethod("Run").Invoke(null, null)}");
}
else Console.WriteLine("Roslyn: failed: " + string.Join("; ", emit.Diagnostics));
