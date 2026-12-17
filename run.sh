#!/bin/bash
# Compile-level check for #1527. No Unity Editor launch, no licence: reference DLLs only. Needs docker, curl, python3.
set -uo pipefail
W=$PWD; VER=6000.0.75f1
LAYER=sha256:8e6414b734f26b8568863438930c4fde0e2c05836086991458894d85b9a2ec53   # editor layer of unityci/editor:ubuntu-6000.0.75f1-base-3 (amd64)
CACHE=$HOME/cache/unity-refs-$VER
mkdir -p $W/logs $W/refs
if [ ! -f $CACHE/.done ]; then
  rm -rf $CACHE; mkdir -p $CACHE
  echo "== streaming reference DLLs out of unityci/editor:ubuntu-$VER-base-3 (only Editor/Data refs are written to disk)"
  tok=$(curl -s "https://auth.docker.io/token?service=registry.docker.io&scope=repository:unityci/editor:pull" | python3 -c 'import sys,json;print(json.load(sys.stdin)["token"])')
  curl -sfL -H "Authorization: Bearer $tok" "https://registry-1.docker.io/v2/unityci/editor/blobs/$LAYER" \
   | tar -xz -C $CACHE --wildcards \
      '*Editor/Data/Managed/*' '*Editor/Data/NetStandard/*' '*Editor/Data/UnityReferenceAssemblies/*' \
      '*Editor/Data/DotNetSdkRoslyn/*' '*Editor/Data/PlaybackEngines/*.dll' \
      '*Editor/Data/Resources/PackageManager/ProjectTemplates/libcache/*' || { echo "extract failed"; exit 1; }
  touch $CACHE/.done
fi
DATA=$(dirname "$(find $CACHE -type d -path '*Editor/Data/Managed' | head -1)")
echo "Unity data: $DATA ($(du -sh $CACHE | cut -f1))"
fetch() { curl -fsSL "https://packages.unity.com/$1/-/$1-$2.tgz" | tar -xz -O "package/$3" > "$W/refs/$(basename $3)"; }
fetch com.unity.nuget.newtonsoft-json 3.2.1 Runtime/Newtonsoft.Json.dll
fetch com.unity.ext.nunit 1.0.6 net35/unity-custom/nunit.framework.dll
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -e DOTNET_CLI_TELEMETRY_OPTOUT=1 -e DOTNET_NOLOGO=1 \
  -v "$W":/w -v "$DATA":/u:ro mcr.microsoft.com/dotnet/sdk:10.0 bash /w/inner.sh
