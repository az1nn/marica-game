#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
DATA="$(mktemp -d)"
trap 'rm -rf "$DATA"' EXIT
export XDG_DATA_HOME="$DATA"
run() {
  local runner="$1"; shift
  local log="$DATA/runner.log"
  timeout 90s "$GODOT" --headless --path game --script "res://tests/${runner}_runner.gd" "$@" > "$log" 2>&1 || { cat "$log"; return 1; }
  if grep -Eq 'SCRIPT ERROR|MARICA_.*FAIL' "$log"; then cat "$log"; return 1; fi
  grep -E 'PASS|SMOKE_OK' "$log" || { cat "$log"; return 1; }
}
for runner in smoke pet_identity lineage_pedigree lifecycle simulation_time genetics care health soulbound affection pet_composite succession succession_pair succession_event succession_pedigree accelerated_lifecycle gauntlet_phase_d golden_fixture save_store atomic_save save_migration pet_persistence durable_succession farm_base farm_iso_camera g452_founder_probe arch_v201_import qa_tap_input v1_farm_e2e; do
  run "$runner"
done
for phase in bootstrap restart rollback verify recover final cleanup; do
  run process_restart -- "$phase"
done
for phase in bootstrap hours replay days rollback future invalid cleanup; do
  run offline_return -- "$phase"
done
echo MARICA_V1_REGRESSION_PASS
