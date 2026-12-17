#!/bin/bash
# Inside mcr.microsoft.com/dotnet/sdk:10.0.  /u = Unity 6000.0.75f1 Editor/Data (refs only), /w = work dir.
set -uo pipefail
U=/u; L=/w/logs
SDKCSC=$(ls -d /usr/share/dotnet/sdk/*/Roslyn/bincore/csc.dll | tail -1)
NETREF=$(ls -d /usr/share/dotnet/packs/Microsoft.NETCore.App.Ref/10.*/ref/net10.0 | tail -1)
echo "dotnet $(dotnet --version); .NET ref pack: $NETREF"
LIBCACHE=$U/Resources/PackageManager/ProjectTemplates/libcache
resolve(){ case "$1" in DATA/*) echo "$U/${1#DATA/}";; EXTRA/*) echo "/w/refs/${1#EXTRA/}";; LIBCACHE/*) find "$LIBCACHE" -path '*/ScriptAssemblies/*' -name "${1#LIBCACHE/}" | head -1;; esac; }
VERDEFS="UNITY_5_3_OR_NEWER UNITY_5_4_OR_NEWER UNITY_5_5_OR_NEWER UNITY_5_6_OR_NEWER UNITY_2017_1_OR_NEWER UNITY_2017_2_OR_NEWER UNITY_2017_3_OR_NEWER UNITY_2017_4_OR_NEWER UNITY_2018_1_OR_NEWER UNITY_2018_2_OR_NEWER UNITY_2018_3_OR_NEWER UNITY_2018_4_OR_NEWER UNITY_2019_1_OR_NEWER UNITY_2019_2_OR_NEWER UNITY_2019_3_OR_NEWER UNITY_2019_4_OR_NEWER UNITY_2020_1_OR_NEWER UNITY_2020_2_OR_NEWER UNITY_2020_3_OR_NEWER UNITY_2021_1_OR_NEWER UNITY_2021_2_OR_NEWER UNITY_2021_3_OR_NEWER UNITY_2022_1_OR_NEWER UNITY_2022_2_OR_NEWER UNITY_2022_3_OR_NEWER UNITY_6000_0_OR_NEWER UNITY_6000 UNITY_6000_0 UNITY_6000_0_75 UNITY_EDITOR_LINUX UNITY_STANDALONE_LINUX PLATFORM_STANDALONE_LINUX"
NETDEFS="NET10_0 NET NETCOREAPP ENABLE_CORECLR NETCOREAPP1_0_OR_GREATER NETCOREAPP1_1_OR_GREATER NETCOREAPP2_0_OR_GREATER NETCOREAPP2_1_OR_GREATER NETCOREAPP2_2_OR_GREATER NETCOREAPP3_0_OR_GREATER NETCOREAPP3_1_OR_GREATER NET5_0_OR_GREATER NET6_0_OR_GREATER NET7_0_OR_GREATER NET8_0_OR_GREATER NET9_0_OR_GREATER NET10_0_OR_GREATER"
# compile <mode mono|net10> <side> <name> <srcdir> <manifest> [extra refs...]
compile(){
  local mode=$1 side=$2 name=$3 src=$4 man=$5; shift 5
  local out=/tmp/out/$mode-$side; mkdir -p $out; local rsp=$out/$name.rsp
  {
    echo -target:library; echo -langversion:9.0; echo -nostdlib+; echo -nowarn:CS1701,CS1702,CS0618,CS0612; echo -warn:0; echo "-out:$out/$name.dll"
    for d in $(cat /w/$side/tools/compile-defines.txt | tr -d '\r') $VERDEFS; do
      if [ $mode = net10 ]; then case $d in NET_4_6|NET_UNITY_4_8|ENABLE_MONO) continue;; esac; fi; echo "-define:$d"; done
    [ $mode = net10 ] && for d in $NETDEFS; do echo "-define:$d"; done
    while read -r e; do e=${e%$'\r'}; [ -n "$e" ] || continue
      if [ $mode = net10 ]; then case $e in DATA/NetStandard/*|DATA/UnityReferenceAssemblies/*) continue;; esac; fi
      p=$(resolve "$e"); [ -n "$p" ] && [ -f "$p" ] && echo "-r:$p"; done < "$man"
    [ $mode = net10 ] && for f in $NETREF/*.dll; do echo "-r:$f"; done
    for r in "$@"; do echo "-r:$out/$r.dll"; done
    find "$src" -name '*.cs' | sort
  } > $rsp
  local csc=$SDKCSC; [ $mode = mono ] && csc=$U/DotNetSdkRoslyn/csc.dll
  dotnet $csc -nologo @$rsp > $out/$name.log 2>&1; local rc=$?
  local nerr=$(grep -c ': error ' $out/$name.log)
  printf '%-6s %-5s %-24s %s  (%s errors)\n' $mode $side $name "$([ $rc = 0 ] && echo PASS || echo FAIL)" $nerr
  grep ': error ' $out/$name.log | sed "s|/w/$side/||" | sort -u | head -40 | sed 's/^/        /'
  return $rc
}
for mode in mono net10; do for side in base fix; do
  R=/w/$side; T=$R/TestProjects/UnityMCPTests/Assets
  {
  echo "### $mode / $side ($([ $side = base ] && echo 'beta e73e87fe' || echo 'fix 75048593'))"
  compile $mode $side MCPForUnity.Runtime $R/MCPForUnity/Runtime $R/tools/compile-refs/Runtime.txt &&
  compile $mode $side MCPForUnity.Editor $R/MCPForUnity/Editor $R/tools/compile-refs/Editor.txt MCPForUnity.Runtime &&
  compile $mode $side TestAsmdef $T/Scripts/TestAsmdef $R/tools/compile-refs/Runtime.txt &&
  compile $mode $side MCPForUnityTests.EditMode $T/Tests/EditMode $R/tools/compile-refs/Editor.txt MCPForUnity.Runtime MCPForUnity.Editor TestAsmdef
  echo
  } 2>&1 | tee $L/compile-$mode-$side.log
done; done
echo "### repo's own CI script (tools/compile-check.sh, Mono, win/osx/linux), fix branch"
UNITY_DATA=$U UNITY_VERSION=6000.0.75f1 EXTRA_REFS=/w/refs OUT=/tmp/cc PLATFORMS="win osx linux" bash /w/fix/tools/compile-check.sh 2>&1 | grep -vE 'warning|^\s*$' | tail -12 | tee $L/compile-check-fix.log
echo; echo "### .NET 10 runtime demo"
cd /w/demo && dotnet run -c Release 2>&1 | grep -v '^\s*$' | tee $L/net10-demo.log
