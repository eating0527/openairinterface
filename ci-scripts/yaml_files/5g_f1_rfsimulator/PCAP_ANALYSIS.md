# OAI F1 RFsim PCAP Analysis

Date: `2026-04-22`

## Result

The saved pcaps validate the OAI CU/DU RFsim baseline at the transport and
GTP-U levels:

```text
Control plane:
DU <-> CU F1-C over SCTP
CU <-> AMF NGAP over SCTP

User plane:
UE 12.1.1.2 <-> external DN 192.168.72.135
encapsulated over F1-U and N3 GTP-U
```

The host does not currently have `tshark`, `wireshark`, or `capinfos`
installed, so this report uses `tcpdump` plus a local GTP-U header parse. This
is enough to prove the path and TEIDs. Full NGAP/F1AP ASN.1 IE-level decoding
still requires Wireshark or tshark.

## Endpoint Map

```text
AMF:         192.168.71.132
UPF N3:      192.168.71.134
CU:          192.168.71.150
DU pci0:     192.168.71.171
UPF N6:      192.168.72.134
External DN: 192.168.72.135
UE tunnel:   12.1.1.2
```

Docker bridge map:

```text
rfsim5g-public:  CU, DU, AMF, UPF N3
rfsim5g-traffic: UPF N6, external DN
```

## Capture Inventory

```text
captures/public_f1_ngap_n3_20260422_072725.pcap
  total packets: 123
  CU-DU SCTP packets: 65
  CU-AMF SCTP packets: 54
  N3 UDP/2152 packets: 2
  F1-U UDP/2153 packets: 2

captures/public_userplane_20260422_073648.pcap
  total packets: 20
  N3 UDP/2152 packets: 10
  F1-U UDP/2153 packets: 10

captures/traffic_userplane_20260422_073903.pcap
  total packets: 20
  N6 ICMP packets: 20
```

## F1-C Evidence

File:

```text
captures/public_f1_ngap_n3_20260422_072725.pcap
```

Observed transport:

```text
DU 192.168.71.171:* <-> CU 192.168.71.150:38472 over SCTP
SCTP PPID: 0x3e
Interpretation: F1AP/F1-C
```

Representative sequence:

```text
192.168.71.171:*     -> 192.168.71.150:38472  SCTP INIT
192.168.71.150:38472 -> 192.168.71.171:*      SCTP INIT ACK
192.168.71.171:*     -> 192.168.71.150:38472  SCTP COOKIE ECHO
192.168.71.150:38472 -> 192.168.71.171:*      SCTP COOKIE ACK
192.168.71.171:*     -> 192.168.71.150:38472  SCTP DATA PPID 0x3e
192.168.71.150:38472 -> 192.168.71.171:*      SCTP DATA PPID 0x3e
```

CU log corroboration from the running stack:

```text
Received F1 Setup Request from gNB_DU 3584 (du-rfsim)
DU 3584 (du-rfsim): sending F1 Setup Response
```

## NGAP / N2 Evidence

File:

```text
captures/public_f1_ngap_n3_20260422_072725.pcap
```

Observed transport:

```text
CU 192.168.71.150:* <-> AMF 192.168.71.132:38412 over SCTP
SCTP PPID: 0x3c
Interpretation: NGAP/N2
```

Representative sequence:

```text
192.168.71.150:*     -> 192.168.71.132:38412  SCTP DATA PPID 0x3c
192.168.71.132:38412 -> 192.168.71.150:*      SCTP DATA PPID 0x3c
```

CU and UE log corroboration from the running stack:

```text
Received NGSetupResponse from AMF
RRC_CONNECTED reached
PDUSESSIONSetup initiating message
Received RRCReconfigurationComplete
NGAP_PDUSESSION_SETUP_RESP: sending the message
Received Registration Accept with result 3GPP
Received PDU Session Establishment Accept, UE IPv4: 12.1.1.2
TUN Interface oaitun_ue1 successfully configured, IPv4 12.1.1.2
```

AMF log corroboration:

```text
UE_ID 208990100001100
5GMM-REGISTERED
Received PDU Session Resource Setup Request message
Handle PDU Session Resource Setup Response
```

## User-Plane GTP-U Evidence

File:

```text
captures/public_userplane_20260422_073648.pcap
```

This file contains both F1-U and N3 GTP-U. The local parser decoded the GTP-U
outer tunnel and the inner IP packet.

Representative uplink path:

```text
F1-U:
outer DU 192.168.71.171:2153 -> CU 192.168.71.150:2153
TEID 0x757a06ac
inner 12.1.1.2 -> 192.168.72.135 ICMP

N3:
outer CU 192.168.71.150:2152 -> UPF 192.168.71.134:2152
TEID 0x00000001
inner 12.1.1.2 -> 192.168.72.135 ICMP
```

Representative downlink path:

```text
N3:
outer UPF 192.168.71.134:2152 -> CU 192.168.71.150:2152
TEID 0x984cbbb4
inner 192.168.72.135 -> 12.1.1.2 ICMP

F1-U:
outer CU 192.168.71.150:2153 -> DU 192.168.71.171:2153
TEID 0xf2bc0ff6
inner 192.168.72.135 -> 12.1.1.2 ICMP
```

This confirms that the UE tunnel address `12.1.1.2` is carried inside GTP-U on
both F1-U and N3.

## N6 Evidence

File:

```text
captures/traffic_userplane_20260422_073903.pcap
```

Observed traffic-network ICMP:

```text
UPF traffic IP 192.168.72.134 <-> external DN 192.168.72.135
```

Representative packets:

```text
192.168.72.134 -> 192.168.72.135 ICMP echo request
192.168.72.135 -> 192.168.72.134 ICMP echo reply
```

The N6 capture shows the UPF-side traffic-network view. The UE IP itself is
visible inside the GTP-U packets on F1-U/N3, as shown above.

## Conclusion

This baseline is validated for:

```text
F1-C: DU <-> CU SCTP/F1AP transport present
N2:   CU <-> AMF SCTP/NGAP transport present
F1-U: DU <-> CU GTP-U present with UE inner ICMP
N3:   CU <-> UPF GTP-U present with UE inner ICMP
N6:   UPF <-> external DN ICMP present
UE:   12.1.1.2 PDU session established
```

For a full protocol-dissection report, install Wireshark or tshark and decode:

```text
SCTP PPID 0x3c / decimal 60 as NGAP
SCTP PPID 0x3e / decimal 62 as F1AP
UDP 2152 as GTP-U
UDP 2153 as GTP-U
```
