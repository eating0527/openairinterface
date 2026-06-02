# ACAR / NVIDIA Aerial Readiness Check

Date: `2026-04-22`

## Summary

This host should not proceed directly to NVIDIA Aerial CUDA-Accelerated RAN
cuBB / ACAR gNB runtime installation.

The current OAI CU/DU RFsim baseline is valid, but this machine does not match
the current NVIDIA Aerial CUDA-Accelerated RAN 26-1 tested gNB runtime platform,
and the local NVIDIA GPU runtime should be used through the explicit
`--runtime=nvidia` Docker path.

Important nuance: NVIDIA documentation does include x86 support, but the role is
different. In the 26-1 Aerial CUDA-Accelerated RAN manifest, x86 Dell R750 is
listed for RU emulator use, not as the main gNB/cuBB runtime host. Separately,
the Aerial Framework development environment is a lighter GPU-only path that
can be attempted on a broader Ubuntu + NVIDIA GPU system.

## Official Requirement Baseline

Current NVIDIA Aerial CUDA-Accelerated RAN 26-1 documentation lists the tested
gNB runtime platforms as:

```text
Grace Hopper MGX
NVIDIA DGX Spark
```

The same software manifest also lists an x86 Dell R750 platform, but its role is
RU emulator only:

```text
Dell PowerEdge R750: RU emulator
```

Runtime/fronthaul use also expects the appropriate NVIDIA NIC platform and
real-time setup, such as:

```text
BF3 / CX7 class NIC
NVIDIA optimized kernel
DOCA OFED
Linux PTP
Hugepages
PTP / PHC synchronization
NVIDIA container runtime
Working NVIDIA GPU driver
```

For Aerial Framework only, NVIDIA documents a lighter development environment:

```text
Ubuntu 22.04 or later
NVIDIA GPU with compute capability >= 8.0
Docker
NVIDIA Container Toolkit
```

That is a GPU-only development/simulation path. It is not the same as a
complete cuBB/ACAR gNB runtime with fronthaul, but it is the most realistic
Aerial entry point for this host once the NVIDIA GPU runtime is repaired.

## Local Host Findings

Host:

```text
Hostname: 5090
OS: Ubuntu 25.04
Kernel: 6.14.0-37-generic
Architecture: x86_64
CPU: Intel Core Ultra 7 265KF
Memory: 91 GiB
```

GPU:

```text
PCI device: NVIDIA GB202 [GeForce RTX 5090]
Driver package: nvidia-driver-580-open 580.82.07
CUDA toolkit: 13.0
```

NIC:

```text
No Mellanox / BlueField / ConnectX NIC was detected by lspci.
```

Hugepages:

```text
HugePages_Total: 0
HugePages_Free:  0
Hugepagesize:    2048 kB
```

NVIDIA runtime status:

```text
nvidia-smi: PASS
/dev/nvidia*: present
nvidia-container-cli info: PASS
docker run --runtime=nvidia ... nvidia-smi: PASS
docker run --gpus all ... nvidia-smi: WARN/FAIL on snap Docker
docker run --device nvidia.com/gpu=all ... nvidia-smi: WARN/FAIL on snap Docker
```

The usable Docker GPU command on this host is:

```bash
docker run --rm --runtime=nvidia \
  -e NVIDIA_VISIBLE_DEVICES=all \
  -e NVIDIA_DRIVER_CAPABILITIES=utility,compute \
  nvidia/cuda:13.0.1-base-ubuntu24.04 nvidia-smi
```

The `--gpus all` and CDI device paths currently fail under this snap Docker
setup. The failures appear to be Docker/NVIDIA runtime integration issues, not
a failed host GPU driver.

## Decision

Do not install Aerial CUDA-Accelerated RAN cuBB / ACAR gNB runtime on this host
now.

Do consider Aerial Framework GPU-only development/tutorials using the explicit
`--runtime=nvidia` Docker invocation.

Reasons:

```text
1. Host is not an officially listed Aerial cuBB gNB runtime platform.
2. No BF3/CX7/Mellanox NIC is detected.
3. Kernel is generic Ubuntu 6.14, not the NVIDIA optimized kernel from the Aerial manifest.
4. Hugepages are not configured.
5. Docker is the snap-packaged daemon; `--gpus all` and CDI paths currently fail.
```

This does not mean "x86 is unsupported" in general. It means this specific
x86 + RTX 5090 host is not ready for cuBB/ACAR gNB runtime, and the currently
documented x86 server role in the 26-1 Aerial cuBB manifest is RU emulator.

## What Can Be Done Next

Recommended next actions:

```text
1. Keep using this host for the OAI CU/DU RFsim baseline.
2. Use `validate_nvidia_runtime.sh` to verify the explicit NVIDIA runtime path.
3. Consider Aerial Framework GPU-only tutorials with `--runtime=nvidia`.
4. Use a supported Grace Hopper MGX or DGX Spark class system for Aerial cuBB/ACAR gNB runtime.
5. Use BF3/CX7 NIC hardware before attempting fronthaul/RU or RU emulator tests.
```

Minimum GPU-runtime target for this host:

```text
nvidia-smi works.
/dev/nvidia0, /dev/nvidiactl, and /dev/nvidia-uvm exist.
docker run --rm --runtime=nvidia ... nvidia-smi works.
```

This target is now passing via:

```bash
./validate_nvidia_runtime.sh
```

The host may be suitable for Aerial Framework development environment
experiments, but it still should not be treated as an ACAR/cuBB runtime gNB
platform.

## Current OAI Baseline Status

The OAI baseline remains valid:

```text
OAI 5GC <-> OAI CU <-> OAI DU <-> OAI RFsim UE
```

Use:

```bash
./validate_oai_f1_rfsim.sh
```

Expected:

```text
PASS=28 WARN=0 FAIL=0
OAI F1 RFsim baseline: PASS
```
