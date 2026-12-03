#!/bin/sh
set -eu

if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi -L >/dev/null 2>&1; then
  IMAGE=quay.io/docling-project/docling-serve-cu128:v1.41.0
  GPU_FLAGS="--gpus all"
else
  IMAGE=quay.io/docling-project/docling-serve-cpu:v1.41.0
  GPU_FLAGS=""
fi

echo "Starting $IMAGE"
docker rm -f docling-serve >/dev/null 2>&1 || true
# shellcheck disable=SC2086
docker run -d --rm --name docling-serve -p 5001:5001 $GPU_FLAGS "$IMAGE"