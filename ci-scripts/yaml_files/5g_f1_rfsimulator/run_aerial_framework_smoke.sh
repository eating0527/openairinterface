#!/usr/bin/env bash

set -euo pipefail

# Required:
#   NGC_API_KEY: NGC API key with nvcr.io pull permission for your Aerial image.
#   AERIAL_IMAGE: Full nvcr.io image reference, e.g. nvcr.io/<org>/<repo>:<tag>
#
# Optional:
#   NGC_USER (default: $oauthtoken)

if [[ -z "${NGC_API_KEY:-}" ]]; then
  echo "[ERROR] NGC_API_KEY is not set."
  echo "        Export your NGC API key first."
  exit 1
fi

if [[ -z "${AERIAL_IMAGE:-}" ]]; then
  echo "[ERROR] AERIAL_IMAGE is not set."
  echo "        Example: export AERIAL_IMAGE='nvcr.io/<org>/<repo>:<tag>'"
  exit 1
fi

NGC_USER="${NGC_USER:-\$oauthtoken}"

echo "== Login nvcr.io =="
printf '%s' "$NGC_API_KEY" | docker login nvcr.io -u "$NGC_USER" --password-stdin

echo "== Pull Aerial image =="
docker pull "$AERIAL_IMAGE"

echo "== GPU smoke test in Aerial container =="
docker run --rm --runtime=nvidia \
  -e NVIDIA_VISIBLE_DEVICES=all \
  -e NVIDIA_DRIVER_CAPABILITIES=utility,compute \
  "$AERIAL_IMAGE" \
  nvidia-smi

echo "== PASS =="
echo "Aerial Framework smoke test passed: image pulled and GPU visible in container."
