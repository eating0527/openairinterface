#!/usr/bin/env bash

set -uo pipefail

CUDA_IMAGE="${CUDA_IMAGE:-nvidia/cuda:13.0.1-base-ubuntu24.04}"

PASS_COUNT=0
FAIL_COUNT=0
WARN_COUNT=0
FAILURES=()

pass() {
  PASS_COUNT=$((PASS_COUNT + 1))
  printf '[PASS] %s\n' "$1"
}

fail() {
  FAIL_COUNT=$((FAIL_COUNT + 1))
  FAILURES+=("$1")
  printf '[FAIL] %s\n' "$1"
}

warn() {
  WARN_COUNT=$((WARN_COUNT + 1))
  printf '[WARN] %s\n' "$1"
}

section() {
  printf '\n== %s ==\n' "$1"
}

check_command() {
  if command -v "$1" >/dev/null 2>&1; then
    pass "command available: $1"
  else
    fail "command missing: $1"
  fi
}

run_capture() {
  "$@" 2>&1
}

printf 'NVIDIA runtime validation\n'
printf 'CUDA_IMAGE=%s\n' "$CUDA_IMAGE"

section "Host GPU"
check_command nvidia-smi
check_command nvidia-container-cli
check_command nvidia-ctk
check_command docker

if host_smi="$(run_capture nvidia-smi)"; then
  pass "host nvidia-smi works"
  printf '%s\n' "$host_smi" | grep -E 'NVIDIA-SMI|Driver Version|NVIDIA GeForce|RTX|CUDA Version' | sed 's/^/       /'
else
  fail "host nvidia-smi failed"
  printf '%s\n' "$host_smi" | sed 's/^/       /'
fi

if ls /dev/nvidia0 /dev/nvidiactl /dev/nvidia-uvm >/dev/null 2>&1; then
  pass "NVIDIA device nodes exist"
else
  fail "NVIDIA device nodes missing"
  ls -l /dev/nvidia* 2>&1 | sed 's/^/       /'
fi

if nvc_info="$(run_capture nvidia-container-cli info)"; then
  pass "nvidia-container-cli info works"
  printf '%s\n' "$nvc_info" | grep -E 'NVRM version|CUDA version|Model|GPU UUID|Architecture' | sed 's/^/       /'
else
  fail "nvidia-container-cli info failed"
  printf '%s\n' "$nvc_info" | sed 's/^/       /'
fi

section "Docker GPU Runtime"
if docker info >/dev/null 2>&1; then
  pass "Docker daemon accessible"
else
  fail "Docker daemon not accessible"
fi

runtime_cmd=(
  docker run --rm --runtime=nvidia
  -e NVIDIA_VISIBLE_DEVICES=all
  -e NVIDIA_DRIVER_CAPABILITIES=utility,compute
  "$CUDA_IMAGE"
  nvidia-smi
)

if runtime_out="$(run_capture "${runtime_cmd[@]}")"; then
  pass "Docker GPU works with --runtime=nvidia"
  printf '%s\n' "$runtime_out" | grep -E 'NVIDIA-SMI|Driver Version|NVIDIA GeForce|RTX|CUDA Version' | sed 's/^/       /'
else
  fail "Docker GPU failed with --runtime=nvidia"
  printf '%s\n' "$runtime_out" | sed 's/^/       /'
fi

gpus_cmd=(docker run --rm --gpus all "$CUDA_IMAGE" nvidia-smi)
if gpus_out="$(run_capture "${gpus_cmd[@]}")"; then
  pass "Docker GPU works with --gpus all"
else
  warn "Docker --gpus all failed; use --runtime=nvidia on this snap Docker setup"
  printf '%s\n' "$gpus_out" | sed 's/^/       /'
fi

cdi_cmd=(docker run --rm --device nvidia.com/gpu=all "$CUDA_IMAGE" nvidia-smi)
if cdi_out="$(run_capture "${cdi_cmd[@]}")"; then
  pass "Docker GPU works with CDI --device nvidia.com/gpu=all"
else
  warn "Docker CDI GPU device failed; use --runtime=nvidia on this snap Docker setup"
  printf '%s\n' "$cdi_out" | sed 's/^/       /'
fi

section "Summary"
printf 'PASS=%d WARN=%d FAIL=%d\n' "$PASS_COUNT" "$WARN_COUNT" "$FAIL_COUNT"

if (( FAIL_COUNT > 0 )); then
  printf '\nFailed checks:\n'
  for item in "${FAILURES[@]}"; do
    printf '%s\n' "- $item"
  done
  exit 1
fi

printf 'NVIDIA runtime usable with --runtime=nvidia\n'
