#!/bin/sh
set -eu

MODEL="${MODEL:-qwen2.5:7b}"

if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi -L >/dev/null 2>&1; then
  GPU_FLAGS="--gpus all"
else
  GPU_FLAGS=""
fi

docker rm -f ollama >/dev/null 2>&1 || trues
docker run -d --rm --name ollama -p 11434:11434 -v ollama:/root/.ollama $GPU_FLAGS ollama/ollama

until curl -sf http://localhost:11434/api/version >/dev/null 2>&1; do sleep 1; done

docker exec ollama ollama pull "$MODEL"