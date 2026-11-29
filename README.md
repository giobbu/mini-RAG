# mini-RAG

Ask questions about your documents with mini-RAG.
Built in a few lines of shell on top of this open source stack:

**Stack:** [Docling](https://github.com/docling-project/docling) (parsing) → TF-IDF with [scikit-learn](https://scikit-learn.org) (retrieval) → [Ollama](https://ollama.com) (local LLM)

```
docs/ ──docling-serve──▶ tmp/*.md ──TF-IDF top-k──▶ tmp/ctx ──Ollama──▶ answer
```

Docling and Ollama run as Docker containers. The GPU image is used automatically when an NVIDIA GPU is detected, otherwise the CPU image.

## Requirements

- macOS or Linux (Windows via WSL)
- [Docker](https://docs.docker.com/get-docker/) (for NVIDIA GPU: the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/))
- Python 3
- `curl` and `jq` (`brew install jq` on macOS, `apt install jq` on Debian/Ubuntu)
- **Optional, NVIDIA GPU on Linux:** NVIDIA driver + [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html) (see [GPU support](#gpu-support))

> **macOS:** Docker cannot use the Apple GPU, so the containers run on CPU.
> For faster answers, run Ollama natively (`brew install ollama && ollama serve`).
> `rag.sh` detects it on `OLLAMA_URL` and skips the container.

## Files

| File                | Role                                                                 |
|---------------------|----------------------------------------------------------------------|
| `rag.sh`            | Main script: docling → embed → Ollama answer                         |
| `embed.sh`          | TF-IDF retrieval (venv + scikit-learn), writes `tmp/ctx`             |
| `docling-server.sh` | Starts docling-serve in Docker (`cu128` image with NVIDIA, else `cpu`) |
| `ollama-server.sh`  | Starts Ollama in Docker (GPU flags if NVIDIA detected)               |

## Quick start

**0. Make the scripts executable**

```bash
chmod +x *.sh
```

**1. (Optional) Start the servers**

`rag.sh` starts them automatically if nothing answers on their URLs, so this step is only needed to warm them up in advance.

```bash
sh ollama-server.sh
sh docling-server.sh
```

**2. Ask a question**

```bash
sh rag.sh ./docs "What are geospatial foundation models?"
```

The model is pulled automatically on first use.

## Usage

```bash
sh rag.sh <docs_path> "<question>" [top_k]
```

Arguments are **positional** (there are no `--flags`), so they must be given in this order:

| Position | Argument    | Description                      | Default  |
|----------|-------------|----------------------------------|----------|
| 1        | `docs_path` | File or folder of documents      | required |
| 2        | `question`  | Your question, in quotes         | required |
| 3        | `top_k`     | Number of chunks sent to the LLM | `4`      |

Example with 8 chunks:

```bash
sh rag.sh ./docs "What are geospatial foundation models?" 8
```

**Environment variables** (optional):

| Variable         | Description                         | Default                  |
|------------------|-------------------------------------|--------------------------|
| `MODEL`          | Ollama model name                   | `qwen2.5:7b`             |
| `OLLAMA_URL`     | Ollama server address               | `http://localhost:11434` |
| `DOCLING_URL`    | docling-serve address               | `http://localhost:5001`  |
| `NAME_TMP_DIR`   | Folder for intermediate files       | `./tmp`                  |

```bash
MODEL=llama3.1:8b sh rag.sh ./docs "Question?"      # use another model
OLLAMA_URL=http://gpu-box:11434 sh rag.sh ...       # remote Ollama server
DOCLING_URL=http://gpu-box:5001 sh rag.sh ...       # remote docling-serve
```

If a server already answers on its URL, the container is not started.

## Re-running retrieval only

To ask another question on documents that are already converted, skip the docling step and call `embed.sh` directly:

```bash
sh embed.sh "another question" 6
cat tmp/ctx
```

## Debugging

Intermediate files are saved in `./tmp/`:

| File                    | Content                                              |
|-------------------------|------------------------------------------------------|
| `tmp/*.md`              | Markdown produced by Docling, one file per document  |
| `tmp/ctx`               | The retrieved chunks sent to the LLM (last run only) |

If an answer looks wrong, run `cat tmp/ctx` to check whether the right chunks were retrieved. To force a clean re-parse, run `rm -rf tmp`.

Container logs: `docker logs docling-serve` and `docker logs ollama`.

## Stopping the servers

```bash
docker stop docling-serve ollama
```

The Ollama models are kept in the `ollama` Docker volume, so they are not downloaded again on the next start.

> ⚠️ **The first launch is slow.** Docker images are downloaded, Docling loads its
> models, and Ollama pulls the LLM (~4.7 GB for `qwen2.5:7b`).

## Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant R as rag.sh
    participant DS as docling-server.sh
    participant D as docling-serve (Docker)
    participant E as embed.sh
    participant OS as ollama-server.sh
    participant O as Ollama (Docker)

    U->>R: rag.sh ./docs "question" [top_k]

    R->>D: GET /health

    loop each file in docs/
        R->>D: POST /v1/convert/file (to_formats=md)
        D-->>R: JSON (document.md_content)
        R->>R: save tmp/<file>.md
    end

    R->>E: embed.sh "question" top_k
    E->>E: TF-IDF over tmp/*.md paragraphs
    E-->>R: tmp/ctx (top-k paragraphs)

    R->>O: GET /api/version

    R->>O: POST /api/show (model)

    R->>O: POST /api/chat (context + question, stream)
    O-->>R: streamed tokens
    R-->>U: answer
```