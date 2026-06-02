#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1

PING_COUNT="${PING_COUNT:-5}"
PING_TIMEOUT="${PING_TIMEOUT:-3}"
LOG_SINCE="${LOG_SINCE:-24h}"

UE_IP="${UE_IP:-12.1.1.2}"
EXT_DN_IP="${EXT_DN_IP:-192.168.72.135}"
IMSI="${IMSI:-208990100001100}"

CU_CONTAINER="${CU_CONTAINER:-rfsim5g-oai-cu}"
DU_CONTAINER="${DU_CONTAINER:-rfsim5g-oai-du-pci0}"
UE_CONTAINER="${UE_CONTAINER:-rfsim5g-oai-nr-ue}"
AMF_CONTAINER="${AMF_CONTAINER:-rfsim5g-oai-amf}"
EXT_DN_CONTAINER="${EXT_DN_CONTAINER:-rfsim5g-oai-ext-dn}"

PASS_COUNT=0
FAIL_COUNT=0
WARN_COUNT=0
FAILURES=()

required_containers=(
  "mysql:rfsim5g-mysql"
  "oai-amf:$AMF_CONTAINER"
  "oai-smf:rfsim5g-oai-smf"
  "oai-upf:rfsim5g-oai-upf"
  "oai-ext-dn:$EXT_DN_CONTAINER"
  "oai-cu:$CU_CONTAINER"
  "oai-du-pci0:$DU_CONTAINER"
  "oai-nr-ue:$UE_CONTAINER"
)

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

need_command() {
  if command -v "$1" >/dev/null 2>&1; then
    pass "command available: $1"
  else
    fail "command missing: $1"
  fi
}

container_status() {
  docker inspect -f '{{.State.Status}}' "$1" 2>/dev/null
}

container_health() {
  docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$1" 2>/dev/null
}

check_container() {
  local label="$1"
  local container="$2"
  local status health

  status="$(container_status "$container")"
  if [[ -z "$status" ]]; then
    fail "$label container not found: $container"
    return
  fi

  health="$(container_health "$container")"

  if [[ "$status" != "running" ]]; then
    fail "$label container is not running: status=$status health=$health"
    return
  fi

  if [[ "$health" != "healthy" && "$health" != "none" ]]; then
    fail "$label container is running but not healthy: health=$health"
    return
  fi

  pass "$label container running: $container status=$status health=$health"
}

logs_since() {
  local container="$1"
  docker logs --since "$LOG_SINCE" "$container" 2>&1
}

contains() {
  local haystack="$1"
  local needle="$2"
  grep -Fq "$needle" <<<"$haystack"
}

check_log_contains() {
  local log_text="$1"
  local label="$2"
  local needle="$3"

  if contains "$log_text" "$needle"; then
    pass "$label: found '$needle'"
  else
    fail "$label: missing '$needle'"
  fi
}

check_ping() {
  local label="$1"
  shift
  local output summary

  output="$("$@" 2>&1)"
  if [[ $? -eq 0 ]] && grep -Fq "0% packet loss" <<<"$output"; then
    summary="$(grep -E 'packets transmitted|rtt min/avg/max' <<<"$output" | sed ':a;N;$!ba;s/\n/; /g')"
    pass "$label: $summary"
  else
    fail "$label failed"
    printf '%s\n' "$output" | sed 's/^/       /'
  fi
}

printf 'OAI F1 RFsim validation\n'
printf 'Directory: %s\n' "$SCRIPT_DIR"
printf 'LOG_SINCE=%s PING_COUNT=%s PING_TIMEOUT=%s\n' "$LOG_SINCE" "$PING_COUNT" "$PING_TIMEOUT"

section "Prerequisites"
need_command docker

if ! docker compose version >/dev/null 2>&1; then
  fail "docker compose is not available"
else
  pass "docker compose available"
fi

if ! docker ps >/dev/null 2>&1; then
  fail "Docker daemon is not accessible. Check Docker permissions or run from a user in the docker group."
  section "Summary"
  printf 'PASS=%d WARN=%d FAIL=%d\n' "$PASS_COUNT" "$WARN_COUNT" "$FAIL_COUNT"
  exit 1
fi
pass "Docker daemon accessible"

section "Container Health"
for entry in "${required_containers[@]}"; do
  label="${entry%%:*}"
  container="${entry#*:}"
  check_container "$label" "$container"
done

section "CU / DU / Core Logs"
cu_logs="$(logs_since "$CU_CONTAINER")"
ue_logs="$(logs_since "$UE_CONTAINER")"
amf_logs="$(logs_since "$AMF_CONTAINER")"

if grep -Fq "permission denied" <<<"$cu_logs$ue_logs$amf_logs"; then
  warn "docker logs output contains permission denied; Docker daemon access may be restricted"
fi

check_log_contains "$cu_logs" "CU NGAP setup" "Received NGSetupResponse from AMF"
check_log_contains "$cu_logs" "F1 setup request" "Received F1 Setup Request"
check_log_contains "$cu_logs" "F1 setup response" "sending F1 Setup Response"
check_log_contains "$cu_logs" "CU RRC connected" "RRC_CONNECTED reached"
check_log_contains "$cu_logs" "CU PDU setup request" "PDUSESSIONSetup initiating message"
check_log_contains "$cu_logs" "CU RRC reconfiguration complete" "Received RRCReconfigurationComplete"
check_log_contains "$cu_logs" "CU PDU setup response" "NGAP_PDUSESSION_SETUP_RESP"

section "UE Attach"
check_log_contains "$ue_logs" "UE initial sync" "Initial sync successful"
check_log_contains "$ue_logs" "UE RRC connected" "State = NR_RRC_CONNECTED"
check_log_contains "$ue_logs" "UE registration" "Received Registration Accept"
check_log_contains "$ue_logs" "UE PDU session" "Received PDU Session Establishment Accept"
check_log_contains "$ue_logs" "UE tunnel configured" "TUN Interface oaitun_ue1 successfully configured"

section "AMF State"
check_log_contains "$amf_logs" "AMF IMSI" "$IMSI"
check_log_contains "$amf_logs" "AMF registered state" "5GMM-REGISTERED"

section "UE Tunnel"
if ue_addr="$(docker exec "$UE_CONTAINER" ip addr show oaitun_ue1 2>&1)"; then
  if grep -Fq "inet $UE_IP/24" <<<"$ue_addr"; then
    pass "UE tunnel oaitun_ue1 has $UE_IP/24"
  else
    fail "UE tunnel exists but expected IP $UE_IP/24 was not found"
    printf '%s\n' "$ue_addr" | sed 's/^/       /'
  fi
else
  fail "UE tunnel oaitun_ue1 is not available"
  printf '%s\n' "$ue_addr" | sed 's/^/       /'
fi

section "User Plane"
check_ping \
  "UE to external DN ping" \
  docker exec "$UE_CONTAINER" ping -I oaitun_ue1 -c "$PING_COUNT" -W "$PING_TIMEOUT" "$EXT_DN_IP"

check_ping \
  "external DN to UE ping" \
  docker exec "$EXT_DN_CONTAINER" ping -c "$PING_COUNT" -W "$PING_TIMEOUT" "$UE_IP"

section "Summary"
printf 'PASS=%d WARN=%d FAIL=%d\n' "$PASS_COUNT" "$WARN_COUNT" "$FAIL_COUNT"

if (( FAIL_COUNT > 0 )); then
  printf '\nFailed checks:\n'
  for item in "${FAILURES[@]}"; do
    printf '%s\n' "- $item"
  done
  exit 1
fi

printf 'OAI F1 RFsim baseline: PASS\n'
