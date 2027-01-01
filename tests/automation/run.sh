#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

for test_file in "$script_dir"/test-*.sh; do
  name="$(basename "$test_file")"
  bash "$test_file"
  echo "[PASS] ${name}"
done
