#!/usr/bin/env bash
set -euo pipefail

case "${1:---dry-run}" in
  --dry-run) build_mode=(--dry-run) ;;
  --build) build_mode=(--out-link result-macbook-suspend-test) ;;
  *) printf 'Usage: %s [--dry-run | --build]\n' "$0" >&2; exit 2 ;;
esac

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
profile="path:$PWD#nixosConfigurations.macbook-suspend-test.config"
substituters=$(nix eval --no-update-lock-file --raw "$profile.nix.settings.extra-substituters" \
  --apply 'builtins.concatStringsSep " "')
keys=$(nix eval --no-update-lock-file --raw "$profile.nix.settings.extra-trusted-public-keys" \
  --apply 'builtins.concatStringsSep " "')
cache_options=(
  --no-update-lock-file
  --option extra-substituters "$substituters"
  --option extra-trusted-public-keys "$keys"
  --option require-sigs true
)

paths=$(nix eval --no-update-lock-file --raw "$profile.system.build.kait2enBinaries" \
  --apply 'packages: builtins.concatStringsSep "\n" (map (package: package.outPath) packages)')

# Keep the signed outputs rooted while planning or building the system.
roots=$(mktemp -d "${TMPDIR:-/tmp}/macbook-kait2en.XXXXXXXX")
trap 'rm -rf -- "$roots"' EXIT
while IFS= read -r path; do
  if ! nix-store --realise "$path" --indirect --add-root "$roots/${path##*/}" \
    --option extra-substituters "$substituters" --option extra-trusted-public-keys "$keys" \
    --option require-sigs true --option max-jobs 0 --option builders "" --option fallback false; then
    printf 'Missing signed KaiT2en binary %s. Stopping before the system build.\n' "$path" >&2
    exit 1
  fi
done <<< "$paths"

nix build "${cache_options[@]}" "${build_mode[@]}" "$profile.system.build.toplevel"
