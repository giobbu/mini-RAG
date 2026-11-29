set -eu

# Check for required commands
if [ $# -lt 2 ]; then
  echo "Usage: rag.sh <path-to-docs> <question> [<top-k>]"
  exit 1
fi

NAME_TMP_DIR="${NAME_TMP_DIR:-./tmp}"
DOCLING_URL="${DOCLING_URL:-http://localhost:5001}"
OLLAMA_URL="${OLLAMA_URL:-http://localhost:11434}"
MODEL="${MODEL:-qwen2.5:7b}"

echo "----------------------------"
echo "Docling-serve ($DOCLING_URL)."
echo " "
if ! curl -sf "$DOCLING_URL/health" >/dev/null 2>&1; then
  echo "No server found, starting docling-serve in Docker..."
  chmod +x docling-server.sh
  ./docling-server.sh
  i=0
  until curl -sf "$DOCLING_URL/health" >/dev/null 2>&1; do
    i=$((i + 1))
    if [ "$i" -gt 180 ]; then
      echo "docling-serve did not start (docker logs docling-serve)"
      exit 1
    fi
    sleep 1
  done
else
  echo "Using the running docling-serve."
fi
echo " "

echo "----------------------------"
echo "Docling documentation to markdown ($NAME_TMP_DIR)."
echo " "
mkdir -p "$NAME_TMP_DIR"
find "$1" -type f | sort | while IFS= read -r f; do
  echo "- $f"
  resp=$(curl -sf "$DOCLING_URL/v1/convert/file" \
    -F "files=@$f" \
    -F "to_formats=md" \
    -F "image_export_mode=placeholder") || { echo "  failed, skipping"; continue; }
  printf '%s' "$resp" | jq -r '.document.md_content // empty' \
    > "$NAME_TMP_DIR/$(basename "$f").md"
done
echo " "

echo "----------------------------"
chmod +x embed.sh
./embed.sh "$2" "${3:-4}"
echo " "

echo "----------------------------"
echo "Ollama ($OLLAMA_URL)."
echo " "
if ! curl -sf "$OLLAMA_URL/api/version" >/dev/null 2>&1; then
  echo "No server found, starting Ollama in Docker..."
  chmod +x ollama-server.sh
  ./ollama-server.sh
else
  echo "Using the running Ollama."
fi

if ! curl -sf "$OLLAMA_URL/api/show" -d "{\"model\":\"$MODEL\"}" >/dev/null 2>&1; then
  echo "Pulling $MODEL..."
  curl -sN "$OLLAMA_URL/api/pull" -d "{\"model\":\"$MODEL\"}" \
    | jq --unbuffered -r '.status'
fi
echo " "

echo "----------------------------"
echo "Ollama Answer based on context:"
echo " "
curl -sN "$OLLAMA_URL/api/chat" \
  -d "$(jq -n --arg m "$MODEL" --arg q "$2" --rawfile c "$NAME_TMP_DIR/ctx" \
    '{model:$m,stream:true,messages:[{role:"user",content:("Answer only from this context:\n"+$c+"\nQ: "+$q)}]}')" \
  | jq --unbuffered -rj '.message.content // empty'
echo