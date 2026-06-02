# OAI F1 RFsim Baseline

This note records the working OAI CU/DU baseline validated on this host.

For a fresh installation on another machine, start with
[INSTALL_FROM_SCRATCH.md](./INSTALL_FROM_SCRATCH.md).

## Scope

Validated path:

```text
OAI 5GC <-> OAI CU <-> OAI DU <-> OAI RFsim UE
```

This does not include a physical RU, SDR, or NVIDIA Aerial/ACAR yet.

## Local Config Note

The CU config was changed for this baseline:

```text
ci-scripts/conf_files/gnb-cu.sa.band78.106prb.conf
```

Change:

```diff
- cu_sibs = ( 2, 3, 4 );
+ cu_sibs = ( 2 );
```

Reason: the current `oaisoftwarealliance/oai-gnb:develop` image asserted during
F1 setup with `SIB3 not handled yet` when SIB3/SIB4 were enabled.

## Start Procedure

Run from this directory:

```bash
cd ~/bobo/openairinterface5g/ci-scripts/yaml_files/5g_f1_rfsimulator
```

Clean previous containers:

```bash
docker compose down
```

Start MySQL first and wait until it is healthy:

```bash
docker compose up -d mysql
docker compose ps mysql
```

Start the rest of the core network:

```bash
docker compose up -d oai-amf oai-smf oai-upf oai-ext-dn
docker compose ps
```

Start CU, UE, and one DU:

```bash
docker compose up -d oai-cu oai-nr-ue oai-du-pci0
docker compose ps
```

If the UE exits or `oaitun_ue1` is missing, restart only the UE:

```bash
docker compose up -d oai-nr-ue
```

## Validation Commands

Run the one-command validator:

```bash
./validate_oai_f1_rfsim.sh
```

The script checks container health, CU/DU F1 setup logs, UE attach, PDU session,
the `oaitun_ue1` address, UE-to-external-DN ping, external-DN-to-UE ping, and
AMF registration state.

Expected final result:

```text
PASS=28 WARN=0 FAIL=0
OAI F1 RFsim baseline: PASS
```

Optional knobs:

```bash
PING_COUNT=20 ./validate_oai_f1_rfsim.sh
LOG_SINCE=1h ./validate_oai_f1_rfsim.sh
```

Check all containers:

```bash
docker compose ps
```

Check F1 CU/DU setup:

```bash
docker logs rfsim5g-oai-cu | grep -E "Received F1 Setup Request|sending F1 Setup Response"
```

Expected:

```text
Received F1 Setup Request
sending F1 Setup Response
```

Check UE attach and PDU session:

```bash
docker logs rfsim5g-oai-nr-ue | grep -E "Initial sync successful|RRC_CONNECTED|Registration Accept|PDU Session Establishment Accept|oaitun"
```

Expected:

```text
Initial sync successful
State = NR_RRC_CONNECTED
Received Registration Accept
Received PDU Session Establishment Accept
TUN Interface oaitun_ue1 successfully configured
```

Check UE tunnel:

```bash
docker exec rfsim5g-oai-nr-ue ip addr show oaitun_ue1
```

Expected:

```text
inet 12.1.1.2/24
```

Check user-plane traffic from UE to external DN:

```bash
docker exec rfsim5g-oai-nr-ue ping -I oaitun_ue1 -c 5 192.168.72.135
```

Expected:

```text
5 packets transmitted, 5 received, 0% packet loss
```

Check reverse traffic from external DN to UE:

```bash
docker exec rfsim5g-oai-ext-dn ping -c 5 12.1.1.2
```

Expected:

```text
0% packet loss
```

Check AMF UE state:

```bash
docker logs rfsim5g-oai-amf | grep -E "5GMM-REGISTERED|208990100001100|gNBs' Information|UEs' Information"
```

Expected:

```text
5GMM-REGISTERED
208990100001100
```

## Current PASS Criteria

The baseline is considered passing when all of these are true:

```text
All relevant containers are healthy.
F1 Setup Request/Response is present in CU logs.
UE reaches NR_RRC_CONNECTED.
UE receives Registration Accept.
UE receives PDU Session Establishment Accept.
UE tunnel oaitun_ue1 exists with IP 12.1.1.2/24.
UE can ping 192.168.72.135 through oaitun_ue1.
External DN can ping 12.1.1.2.
AMF shows UE 208990100001100 as 5GMM-REGISTERED.
```

## Validation Results

Date: `2026-04-22 07:24:02 UTC`

Environment:

```text
Host: Ubuntu 25.04, x86_64
CPU cores: 20
Memory: 91 GiB
RAN image: oaisoftwarealliance/oai-gnb:develop
UE image: oaisoftwarealliance/oai-nr-ue:develop
Core images: OAI CN5G v2.2.1
Scenario: single DU, RFsim UE
```

Container health:

```text
mysql: healthy
oai-amf: healthy
oai-smf: healthy
oai-upf: healthy
oai-ext-dn: healthy
oai-cu: healthy
oai-du-pci0: healthy
oai-nr-ue: healthy
```

UE tunnel:

```text
oaitun_ue1: UP
IPv4: 12.1.1.2/24
```

Ping, UE to external DN:

```bash
docker exec rfsim5g-oai-nr-ue ping -I oaitun_ue1 -c 100 192.168.72.135
```

Result:

```text
100 packets transmitted, 100 received, 0% packet loss
rtt min/avg/max/mdev = 21.075/24.727/31.719/2.084 ms
```

Ping, external DN to UE:

```bash
docker exec rfsim5g-oai-ext-dn ping -c 100 12.1.1.2
```

Result:

```text
100 packets transmitted, 100 received, 0% packet loss
rtt min/avg/max/mdev = 11.110/21.418/29.725/4.816 ms
```

TCP iperf3, external DN to UE:

```bash
docker exec -d rfsim5g-oai-nr-ue iperf3 -s -1
docker exec rfsim5g-oai-ext-dn iperf3 -c 12.1.1.2 -t 10
```

Result:

```text
sender:   131 MBytes, 110 Mbits/sec, 1455 retransmits
receiver: 130 MBytes, 107 Mbits/sec
```

TCP iperf3, UE to external DN:

```bash
docker exec -d rfsim5g-oai-ext-dn iperf3 -s -1
docker exec rfsim5g-oai-nr-ue iperf3 -c 192.168.72.135 -t 10 -B 12.1.1.2
```

Result:

```text
sender:   55.8 MBytes, 46.8 Mbits/sec, 0 retransmits
receiver: 55.8 MBytes, 44.8 Mbits/sec
```

## Packet Capture Evidence

Date: `2026-04-22 07:42:40 UTC`

Capture files:

```text
captures/public_f1_ngap_n3_20260422_072725.pcap
captures/public_userplane_20260422_073648.pcap
captures/traffic_n6_20260422_072725.pcap
captures/traffic_userplane_20260422_073903.pcap
```

Detailed analysis:

```text
PCAP_ANALYSIS.md
```

ACAR/Aerial readiness check:

```text
ACAR_READINESS.md
```

NVIDIA runtime validation:

```bash
./validate_nvidia_runtime.sh
```

Aerial Framework smoke test (requires NGC key + entitled image):

```bash
export NGC_API_KEY='<your_ngc_api_key>'
export AERIAL_IMAGE='nvcr.io/<org>/<repo>:<tag>'
./run_aerial_framework_smoke.sh
```

The host `tcpdump` binary could list interfaces but could not capture without
root/capture capability. The workaround was to run a temporary traffic-generator
container with host networking and packet capture capabilities:

```bash
docker run --rm --network host --cap-add NET_RAW --cap-add NET_ADMIN \
  -v "$PWD/captures:/captures" \
  oaisoftwarealliance/trf-gen-cn5g:latest tcpdump ...
```

Public bridge capture:

```text
Interface: rfsim5g-public
File: captures/public_f1_ngap_n3_20260422_072725.pcap
Packets captured: 123
Packets dropped by kernel: 0
```

Observed protocol paths:

```text
F1-C:  SCTP 192.168.71.171:*     <-> 192.168.71.150:38472
NGAP:  SCTP 192.168.71.150:*     <-> 192.168.71.132:38412
F1-U:  UDP  192.168.71.171:2153  <-> 192.168.71.150:2153
N3:    UDP  192.168.71.150:2152  <-> 192.168.71.134:2152
```

Clean user-plane public bridge capture:

```text
Interface: rfsim5g-public
File: captures/public_userplane_20260422_073648.pcap
Packets captured: 20
Packets dropped by kernel: 0
Trigger traffic: docker exec rfsim5g-oai-nr-ue ping -I oaitun_ue1 -c 5 192.168.72.135
```

This capture shows UE ping traffic crossing both F1-U and N3:

```text
F1-U uplink: DU 192.168.71.171:2153 -> CU 192.168.71.150:2153
N3 uplink:   CU 192.168.71.150:2152 -> UPF 192.168.71.134:2152
N3 downlink: UPF 192.168.71.134:2152 -> CU 192.168.71.150:2152
F1-U downlink: CU 192.168.71.150:2153 -> DU 192.168.71.171:2153
```

Traffic bridge capture:

```text
Interface: rfsim5g-traffic
File: captures/traffic_userplane_20260422_073903.pcap
Packets captured: 20
Packets dropped by kernel: 0
```

The N6 side shows ICMP between the UPF traffic-network IP and external DN:

```text
UPF traffic IP: 192.168.72.134
External DN:    192.168.72.135
```

The UE-side source is confirmed by the ping command bound to `oaitun_ue1` and by
the matching F1-U/N3 GTP-U packets in the public bridge capture.

Post-capture validation:

```text
All containers: healthy
oaitun_ue1: 12.1.1.2/24
UE -> external DN ping: 5 transmitted, 5 received, 0% packet loss
external DN -> UE ping: 5 transmitted, 5 received, 0% packet loss
```

## Useful Logs

```bash
docker logs -f rfsim5g-oai-cu
docker logs -f rfsim5g-oai-du-pci0
docker logs -f rfsim5g-oai-nr-ue
docker logs -f rfsim5g-oai-amf
docker logs -f rfsim5g-oai-smf
docker logs -f rfsim5g-oai-upf
```

## Known Startup Issues

If UE registration is rejected and AMF logs show MySQL connection errors, restart
with the ordered startup above. MySQL must be healthy before AMF handles UE
authentication.

If `oaitun_ue1` does not exist and UE logs show an abort around
`pthread_setname_np()`, restart only the UE:

```bash
docker compose up -d oai-nr-ue
```

If DU/UE were restarted during packet capture and the RFsim socket is lost,
return to the ordered startup procedure instead of repeatedly restarting only
one side:

```bash
docker compose down
docker compose up -d mysql
docker compose up -d oai-amf oai-smf oai-upf oai-ext-dn
docker compose up -d oai-cu oai-nr-ue oai-du-pci0
```

The following log lines can be ignored for this baseline:

```text
[LOADER] library libtelnetsrv_gnb.so is not loaded
[TELNETSRV] couldn't find add_phy_cmds for module phy
```

## Stop Procedure

```bash
cd ~/bobo/openairinterface5g/ci-scripts/yaml_files/5g_f1_rfsimulator
docker compose down
```

## Next Candidate Tests

```text
1. Install Wireshark/tshark for full NGAP/F1AP ASN.1 IE-level decoding.
2. Add oai-du-pci1 for multi-DU validation.
3. Start NVIDIA Aerial/ACAR investigation only after this baseline is stable.
```
