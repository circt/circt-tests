#!/bin/bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
BUILD=build/sim/snitch
SOURCES=(cores/snitch/snitch.sv cores/snitch/snitch_tb.sv)
mkdir -p $BUILD

check() {
  set +e
  (
    set -e
    "$@"
  )
  local status=$?
  set -e
  if ((status != 0)); then
    echo "$SIMULATOR FAIL: $1 exited with status $status" >&2
  fi
  return "$status"
}

verify() {
  local log=$1
  sed -i.bak '/\$finish/d' "$log"
  diff -u sim/snitch/expected.txt "$log"
  echo "$SIMULATOR PASS"
}

set +e

(
  set -e
  SIMULATOR=verilator
  check verilator --binary --timing --top-module snitch_tb --timescale 1ns/1ps --Mdir $BUILD/obj_dir -Wno-fatal "${SOURCES[@]}"
  check $BUILD/obj_dir/Vsnitch_tb +verilator+quiet 2>&1 | tee $BUILD/verilator.log
  check verify $BUILD/verilator.log
)
verilator_status=$?

(
  set -e
  SIMULATOR=arcilator
  check circt-verilog --top snitch_tb --timescale 1ns/1ps -o $BUILD/snitch.mlir "${SOURCES[@]}"
  check arcilator $BUILD/snitch.mlir --run --jit-entry=snitch_tb_main 2>&1 | tee $BUILD/arcilator.log
  check verify $BUILD/arcilator.log
)
arcilator_status=$?

set -e

((verilator_status == 0 && arcilator_status == 0))
