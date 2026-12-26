#!/usr/bin/env bash
# Rebuilds the committed Java agent from tool/extension_server_agent.
# Needs a JDK 21 or newer on PATH.
set -euo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
source_dir="$repo_dir/tool/extension_server_agent"
output="$repo_dir/assets/extension_server/mangatan-interface-call-agent.jar"
work_dir=$(mktemp -d)
trap 'rm -rf "$work_dir"' EXIT

printf 'Premain-Class: com.selxo.mangatan.agent.InterfaceCallAgent\n' \
  > "$work_dir/manifest"
javac --release 21 -d "$work_dir/classes" \
  "$source_dir/com/selxo/mangatan/agent/InterfaceCallAgent.java"
mkdir -p "$(dirname "$output")"
# A fixed date keeps the JAR identical when the source has not changed.
jar --create --file "$output" --date 2026-01-01T00:00:00Z \
  --manifest "$work_dir/manifest" -C "$work_dir/classes" .
