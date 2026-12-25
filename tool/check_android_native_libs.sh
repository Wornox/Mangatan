#!/usr/bin/env bash
# Fails when the APK's Rust library could not be loaded on a device: a library
# it needs is neither part of Android nor in the APK, or a symbol it imports is
# defined by none of them.
#
# Usage: tool/check_android_native_libs.sh <apk> <ndk-dir> [min-api]
set -euo pipefail

apk=$1
ndk=$2
api=${3:-24}
toolchain=$(echo "$ndk"/toolchains/llvm/prebuilt/*)
nm="$toolchain/bin/llvm-nm"
readelf="$toolchain/bin/llvm-readelf"
system="$toolchain/sysroot/usr/lib/aarch64-linux-android/$api"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
unzip -q "$apk" 'lib/arm64-v8a/*' -d "$work"
packaged="$work/lib/arm64-v8a"
library="$packaged/librust_lib_mangayomi.so"
[[ -f $library ]] || { echo "Missing from the APK: ${library##*/}" >&2; exit 1; }

: > "$work/defined"
failed=0
for needed in $("$readelf" -d "$library" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p'); do
  echo "NEEDED $needed"
  if [[ -f "$packaged/$needed" ]]; then
    from="$packaged/$needed"
  elif [[ $needed != libstdc++.so && -f "$system/$needed" ]]; then
    from="$system/$needed"
  else
    # libstdc++.so is on the device, but holds almost none of the C++ library.
    echo "Not usable on a device: $needed" >&2
    failed=1
    continue
  fi
  "$nm" -D --defined-only "$from" | awk '{print $NF}' | sed 's/@.*//' >> "$work/defined"
done

# Weak imports ("w") may stay unresolved; strong ones ("U") may not.
"$nm" -D --undefined-only "$library" | awk '$1 == "U" {print $2}' | sed 's/@.*//' |
  sort -u > "$work/imported"
sort -u "$work/defined" -o "$work/defined"
unresolved=$(comm -23 "$work/imported" "$work/defined")
if [[ -n $unresolved ]]; then
  echo "Unresolved symbols in ${library##*/}:" >&2
  echo "$unresolved" | head -40 >&2
  failed=1
fi
[[ $failed == 0 ]] && echo "${library##*/}: every import resolves."
exit $failed
