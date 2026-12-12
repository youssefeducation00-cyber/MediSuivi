#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 || ! -f "$1/build-xcframework.sh" ]]; then
  echo "Usage: bash ios/prepare-medgemma.sh /chemin/vers/llama.cpp" >&2
  exit 2
fi

ios_dir=$(cd "$(dirname "$0")" && pwd)
llama_dir=$(cd "$1" && pwd)
parts_dir="$ios_dir/../android/app/src/main/assets/medgemma_bundle"
output_dir="$ios_dir/LocalAI"
manifest="$parts_dir/model.properties"

if [[ ! -f "$manifest" ]]; then
  echo "Copiez le dossier medgemma_bundle de la version Android dans $parts_dir." >&2
  exit 1
fi

expected_hash=$(sed -n 's/^sha256=//p' "$manifest" | tr -d '\r')
part_count=$(sed -n 's/^parts=//p' "$manifest" | tr -d '\r')
if [[ ! "$expected_hash" =~ ^[a-f0-9]{64}$ || ! "$part_count" =~ ^[1-9][0-9]*$ ]]; then
  echo "Manifeste MedGemma invalide." >&2
  exit 1
fi

parts=()
for ((index = 0; index < part_count; index++)); do
  printf -v part '%s/part-%03d.mgpart' "$parts_dir" "$index"
  if [[ ! -f "$part" ]]; then
    echo "Fichier de modèle manquant : $part" >&2
    exit 1
  fi
  parts+=("$part")
done

mkdir -p "$output_dir"
staging=$(mktemp -d "$output_dir/.prepare.XXXXXX")
trap 'rm -rf -- "$staging"' EXIT

cat "${parts[@]}" > "$staging/medgemma.gguf"
actual_hash=$(shasum -a 256 "$staging/medgemma.gguf")
if [[ "${actual_hash%% *}" != "$expected_hash" ]]; then
  echo "Le SHA-256 du modèle MedGemma ne correspond pas au manifeste." >&2
  exit 1
fi

(
  cd "$llama_dir"
  bash ./build-xcframework.sh ios-device ios-sim
)
ditto "$llama_dir/build-apple/llama.xcframework" "$staging/llama.xcframework"
rm -rf -- "$output_dir/llama.xcframework"
mv "$staging/llama.xcframework" "$output_dir/llama.xcframework"
mv -f "$staging/medgemma.gguf" "$output_dir/medgemma.gguf"
