# Install OAI F1 RFsim Baseline From Scratch

This guide installs and validates the same OAI F1 RF simulator baseline that was
validated on the original host.

Validated topology:

```text
OAI 5GC <-> OAI CU <-> OAI DU <-> OAI RFsim UE
```

This setup uses Docker images. It does not require SDR hardware, a physical RU,
or a local OAI source build.

## 1. Target Machine Requirements

Recommended host:

```text
Ubuntu 22.04 / 24.04 / 25.04
x86_64 CPU
At least 8 CPU cores
At least 16 GiB RAM
At least 40 GiB free disk
Internet access for pulling Docker images
```

Required software:

```text
git
Docker Engine
Docker Compose v2
```

The user running the test should be able to access Docker without `sudo`.

## 2. Install Basic Packages

```bash
sudo apt update
sudo apt install -y git ca-certificates curl iproute2 iputils-ping
```

## 3. Install Docker

If Docker is already installed and `docker compose version` works, skip this
section.

Simple Ubuntu install:

```bash
sudo apt update
sudo apt install -y docker.io docker-compose-v2
sudo systemctl enable --now docker
```

Allow your user to use Docker:

```bash
sudo usermod -aG docker "$USER"
newgrp docker
```

Verify Docker access:

```bash
docker version
docker compose version
docker run --rm hello-world
```

## 4. Get This Repository

Clone the same repository/branch that contains this baseline:

```bash
mkdir -p ~/bobo
cd ~/bobo
git clone <YOUR_REPO_URL> openairinterface5g
cd openairinterface5g
git checkout <YOUR_BRANCH>
```

Important: the following files must exist on the new machine:

```text
ci-scripts/yaml_files/5g_f1_rfsimulator/docker-compose.yaml
ci-scripts/yaml_files/5g_f1_rfsimulator/README.md
ci-scripts/yaml_files/5g_f1_rfsimulator/validate_oai_f1_rfsim.sh
ci-scripts/yaml_files/5g_f1_rfsimulator/INSTALL_FROM_SCRATCH.md
ci-scripts/conf_files/gnb-cu.sa.band78.106prb.conf
ci-scripts/conf_files/gnb-du.sa.band78.106prb.rfsim.conf
ci-scripts/conf_files/nrue.uicc.conf
```

If these files are not present after cloning, commit and push them from the
original host, or copy the `ci-scripts/yaml_files/5g_f1_rfsimulator` directory
and the related `ci-scripts/conf_files` changes to the new host.

## 5. Check Required Host Device

The UE container needs `/dev/net/tun`.

```bash
ls -l /dev/net/tun
```

If it is missing:

```bash
sudo modprobe tun
ls -l /dev/net/tun
```

## 6. Pull Images

Run from the F1 RFsim directory:

```bash
cd ~/bobo/openairinterface5g/ci-scripts/yaml_files/5g_f1_rfsimulator
docker compose pull
```

The compose file uses these images by default:

```text
mysql:9.6
oaisoftwarealliance/oai-amf:v2.2.1
oaisoftwarealliance/oai-smf:v2.2.1
oaisoftwarealliance/oai-upf:v2.2.1
oaisoftwarealliance/trf-gen-cn5g:latest
oaisoftwarealliance/oai-gnb:develop
oaisoftwarealliance/oai-nr-ue:develop
```

## 7. Start The Baseline

Always start in this order.

```bash
cd ~/bobo/openairinterface5g/ci-scripts/yaml_files/5g_f1_rfsimulator
docker compose down
```

Start MySQL first:

```bash
docker compose up -d mysql
docker compose ps mysql
```

Wait until MySQL shows `healthy`.

Start the 5G core:

```bash
docker compose up -d oai-amf oai-smf oai-upf oai-ext-dn
docker compose ps
```

Start CU, UE, and one DU:

```bash
docker compose up -d oai-cu oai-nr-ue oai-du-pci0
docker compose ps
```

## 8. Validate The Connection

Run the validator:

```bash
./validate_oai_f1_rfsim.sh
```

Expected final output:

```text
PASS=28 WARN=0 FAIL=0
OAI F1 RFsim baseline: PASS
```

The validator checks:

```text
Docker access
Container health
CU to AMF NGAP setup
CU to DU F1 setup
UE initial sync
UE RRC connected state
UE registration accept
UE PDU session establishment accept
UE tunnel oaitun_ue1
UE IP 12.1.1.2/24
UE -> external DN ping
external DN -> UE ping
AMF 5GMM-REGISTERED state
```

## 9. Manual Validation Commands

Check containers:

```bash
docker compose ps
```

Check F1 setup:

```bash
docker logs rfsim5g-oai-cu | grep -E "Received F1 Setup Request|sending F1 Setup Response"
```

Check UE attach:

```bash
docker logs rfsim5g-oai-nr-ue | grep -E "Initial sync successful|RRC_CONNECTED|Registration Accept|PDU Session Establishment Accept|oaitun"
```

Check UE tunnel:

```bash
docker exec rfsim5g-oai-nr-ue ip addr show oaitun_ue1
```

Expected:

```text
inet 12.1.1.2/24
```

Check UE to external DN:

```bash
docker exec rfsim5g-oai-nr-ue ping -I oaitun_ue1 -c 5 192.168.72.135
```

Check external DN to UE:

```bash
docker exec rfsim5g-oai-ext-dn ping -c 5 12.1.1.2
```

Check AMF registration:

```bash
docker logs rfsim5g-oai-amf | grep -E "5GMM-REGISTERED|208990100001100"
```

## 10. Common Fixes

If Docker permission fails:

```bash
sudo usermod -aG docker "$USER"
newgrp docker
docker ps
```

If MySQL is not healthy, restart in order:

```bash
docker compose down
docker compose up -d mysql
docker compose ps mysql
```

If UE exits or `oaitun_ue1` is missing:

```bash
docker compose up -d oai-nr-ue
./validate_oai_f1_rfsim.sh
```

If DU/UE RFsim connection gets stuck, do a full ordered restart:

```bash
docker compose down
docker compose up -d mysql
docker compose up -d oai-amf oai-smf oai-upf oai-ext-dn
docker compose up -d oai-cu oai-nr-ue oai-du-pci0
./validate_oai_f1_rfsim.sh
```

If `/dev/net/tun` is missing:

```bash
sudo modprobe tun
docker compose up -d oai-nr-ue
```

## 11. Stop The Setup

```bash
cd ~/bobo/openairinterface5g/ci-scripts/yaml_files/5g_f1_rfsimulator
docker compose down
```

## 12. Notes About The Original Baseline

The CU config was changed for this baseline:

```text
ci-scripts/conf_files/gnb-cu.sa.band78.106prb.conf
```

Required value:

```text
cu_sibs = ( 2 );
```

Do not change it back to:

```text
cu_sibs = ( 2, 3, 4 );
```

The `develop` gNB image used by this baseline asserted during F1 setup with
`SIB3 not handled yet` when SIB3/SIB4 were enabled.
