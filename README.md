# AI RAG Chatbot

A fully local Retrieval-Augmented Generation (RAG) chatbot that runs on a MacBook Air (Apple Silicon, 8 GB RAM). No cloud APIs, no data leaving your machine.

The stack pairs [Ollama](https://ollama.com) (for the local LLM and embedding model) with [Open WebUI](https://github.com/open-webui/open-webui) (for the chat UI and built-in RAG pipeline), and is orchestrated by a single setup script.

---

## Table of Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Repository Layout](#repository-layout)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Manual Setup (Step by Step)](#manual-setup-step-by-step)
- [Configure RAG in Open WebUI](#configure-rag-in-open-webui)
- [Using the Chatbot](#using-the-chatbot)
- [Memory & Performance Tuning](#memory--performance-tuning)
- [Useful Commands](#useful-commands)
- [Troubleshooting](#troubleshooting)
- [Disk Footprint](#disk-footprint)
- [Credits](#credits)

---

## Overview

| Property | Value |
|---|---|
| Target hardware | MacBook Air M1 · 8 GB RAM · 200 GB storage |
| Chat model | `llama3.2:3b` (~2 GB) |
| Embedding model | `nomic-embed-text` (~274 MB) |
| Runtime | Ollama (native) + Open WebUI (Docker) |
| Vector store | ChromaDB, embedded inside Open WebUI |
| Expected throughput | ~20–30 tokens/sec on the 3B model |
| Network requirement | None after initial pulls |

**Why this stack**

- **Ollama** runs the model natively on Apple Silicon using the Metal GPU, so inference is fast and efficient.
- **Open WebUI** ships a complete RAG pipeline (chunking, embedding, vector search, hybrid keyword+vector retrieval, source citations) with zero glue code.
- **Everything stays local**, which makes this a good fit for private documents, offline use, or experimenting with RAG without paying per-token.

---

## Architecture

```
┌───────────────────────────────────────────────────┐
│                   Your Browser                     │
│               http://localhost:3000                │
└──────────────────────┬────────────────────────────┘
                       │
┌──────────────────────▼────────────────────────────┐
│              Open WebUI  (Docker container)        │
│  ┌────────────────────────────────────────────┐   │
│  │  Built-in RAG Pipeline                     │   │
│  │  • Document upload & chunking              │   │
│  │  • ChromaDB vector store (embedded)        │   │
│  │  • Hybrid search (vector + keyword)        │   │
│  └───────────────┬────────────────────────────┘   │
│                  │                                 │
└──────────────────┼─────────────────────────────────┘
                   │  HTTP  (host.docker.internal:11434)
┌──────────────────▼─────────────────────────────────┐
│                Ollama  (native macOS)              │
│  ┌────────────────┐   ┌───────────────────────┐    │
│  │  llama3.2:3b   │   │  nomic-embed-text     │    │
│  │  (chat model)  │   │  (embedding model)    │    │
│  └────────────────┘   └───────────────────────┘    │
│           Metal GPU acceleration (M1)              │
└────────────────────────────────────────────────────┘
```

---

## Repository Layout

```
AI RAG Chatbot/
├── README.md                              This file — high-level docs
├── ollama-openwebui-rag-setup-guide.md    Long-form setup guide with every option explained
└── setup-ollama-openwebui.sh              One-shot installer script
```

---

## Prerequisites

The setup script handles Ollama, the models, Docker resource limits, and Open WebUI on its own. Two things it cannot install for you:

1. **[Homebrew](https://brew.sh)** — package manager for macOS.
2. **[Docker Desktop](https://www.docker.com/products/docker-desktop/)** — needs to be installed and running before the script executes.

Install Homebrew:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

Install Docker Desktop:

```bash
brew install --cask docker
open -a Docker
```

Recommended Docker Desktop settings for an 8 GB machine (**Settings → Resources**):

| Setting | Value |
|---|---|
| Memory | 4 GB |
| Swap   | 1 GB |

---

## Quick Start

Once Homebrew and Docker Desktop are installed and Docker is running:

```bash
cd "AI RAG Chatbot"
chmod +x setup-ollama-openwebui.sh
./setup-ollama-openwebui.sh
```

The script will:

1. Verify prerequisites (macOS, Homebrew, Docker running).
2. `brew install ollama` if it isn't already installed.
3. Start the Ollama server on `http://localhost:11434`.
4. Pull `llama3.2:3b` (~2 GB) and `nomic-embed-text` (~274 MB).
5. Persist memory-saving env vars (`OLLAMA_KEEP_ALIVE=5m`, `OLLAMA_MAX_LOADED_MODELS=1`) in `~/.zshrc`.
6. Launch the Open WebUI container on `http://localhost:3000` with a 2 GB memory cap.

When it finishes, open **http://localhost:3000** and create your admin account (first signup becomes admin).

> Optional but recommended: register Ollama as a launchd service so it survives reboots.
> ```bash
> brew services start ollama
> ```

---

## Manual Setup (Step by Step)

If you want to run each step yourself instead of using the script, this is what happens end-to-end.

### Step 1 — Install Ollama

```bash
brew install ollama
ollama serve                       # start the server (or use `brew services start ollama`)
curl http://localhost:11434         # should print "Ollama is running"
```

### Step 2 — Pull the models

```bash
ollama pull llama3.2:3b            # chat model, ~2 GB
ollama pull nomic-embed-text       # embedding model, ~274 MB
ollama list                        # verify both are present
```

### Step 3 — Persist memory-saving env vars

Add to `~/.zshrc`:

```bash
export OLLAMA_KEEP_ALIVE=5m
export OLLAMA_MAX_LOADED_MODELS=1
```

- `OLLAMA_KEEP_ALIVE=5m` unloads idle models after 5 minutes to free RAM.
- `OLLAMA_MAX_LOADED_MODELS=1` prevents Ollama from loading multiple models at once.

### Step 4 — Run Open WebUI in Docker

```bash
docker run -d \
  -p 3000:8080 \
  --add-host=host.docker.internal:host-gateway \
  -e OLLAMA_BASE_URL=http://host.docker.internal:11434 \
  -v open-webui:/app/backend/data \
  --memory=2g \
  --name open-webui \
  --restart always \
  ghcr.io/open-webui/open-webui:main
```

| Flag | Purpose |
|---|---|
| `-p 3000:8080` | Maps `localhost:3000` to the container's web server |
| `--add-host=host.docker.internal:host-gateway` | Lets the container reach Ollama on the Mac |
| `-e OLLAMA_BASE_URL=...` | Points Open WebUI to the Ollama endpoint |
| `-v open-webui:/app/backend/data` | Persists chats, settings, and uploaded documents |
| `--memory=2g` | Caps container memory (important on 8 GB machines) |
| `--restart always` | Auto-starts with Docker |

Wait ~30–60 seconds for the container to initialize, then open http://localhost:3000.

---

## Configure RAG in Open WebUI

After signing in as admin:

### 1. Set the embedding model

**Profile → Admin Panel → Settings → Documents**

| Field | Value |
|---|---|
| Embedding Model Engine | `Ollama` |
| Embedding Model | `nomic-embed-text` |

Click **Save**.

### 2. Configure chunking

Still on the **Documents** page:

| Field | Value |
|---|---|
| Chunk Size | `1500` |
| Chunk Overlap | `100` |
| Hybrid Search | `ON` |

Click **Save**. Hybrid search combines vector similarity with keyword matching for noticeably better retrieval on short queries.

### 3. Set the chat model's context window

**Admin Panel → Settings → Models → `llama3.2:3b` → Advanced Parameters**

| Field | Value |
|---|---|
| `num_ctx` | `4096` (raise to `8192` if RAM allows) |

---

## Using the Chatbot

### Option A — Per-chat documents

Drag files (PDF, TXT, MD, DOCX, CSV, XLSX, PPTX) directly into the chat input. The model uses them for that conversation only.

### Option B — Persistent knowledge collections (recommended)

1. Go to **Workspace → Knowledge** (left sidebar).
2. Click **+** to create a new collection (e.g. *"Product Docs"*, *"Research Papers"*).
3. Upload documents and wait for embedding to finish.
4. In any new chat, type `#` and pick your collection.
5. Ask a question — the model retrieves the relevant chunks and cites its sources.

---

## Memory & Performance Tuning

Approximate memory budget on an 8 GB machine:

| Component | RAM |
|---|---|
| macOS + system | ~2.5 GB |
| Ollama + Llama 3.2 3B | ~2.5 GB |
| Docker + Open WebUI | ~1.5 GB |
| Embedding model | ~0.5 GB |
| **Headroom** | **~1.0 GB** |

Tips if things feel sluggish:

- Close memory-heavy apps (browsers with many tabs, IDEs).
- Reduce `num_ctx` to `2048` on the chat model.
- Try a smaller model: `ollama pull gemma2:2b`.
- Keep `OLLAMA_MAX_LOADED_MODELS=1` so only one model is resident at a time.

---

## Useful Commands

```bash
# Ollama
ollama list                    # downloaded models
ollama ps                      # currently loaded models
ollama pull <model>            # download another model
brew services start ollama     # run Ollama as a background service
brew services stop ollama      # stop it

# Docker / Open WebUI
docker ps                      # running containers
docker logs open-webui         # view logs
docker restart open-webui
docker stop open-webui

# Update Open WebUI to the latest image
docker pull ghcr.io/open-webui/open-webui:main
docker stop open-webui && docker rm open-webui
# then re-run the `docker run` command from Step 4

# Storage
docker system df               # Docker disk usage
du -sh ~/.ollama/models        # Ollama model storage
```

---

## Troubleshooting

<details>
<summary><strong>Open WebUI says "Ollama connection failed"</strong></summary>

- Confirm Ollama is running: `curl http://localhost:11434` should print `Ollama is running`.
- In **Admin Panel → Settings → Connections**, confirm the URL is `http://host.docker.internal:11434`.
- If you started Ollama by hand (`ollama serve`) and closed the terminal, it stopped — use `brew services start ollama` to run it persistently.
</details>

<details>
<summary><strong>Responses are slow</strong></summary>

- Free up RAM: close browser tabs, quit heavy apps.
- Drop `num_ctx` to `2048`.
- Try `gemma2:2b` — smaller but still capable.
- Check `ollama ps` to see whether the model is loaded; the first request after idle re-loads it.
</details>

<details>
<summary><strong>Docker container won't start</strong></summary>

- Make sure Docker Desktop is running.
- Look at logs: `docker logs open-webui`.
- Check the port isn't already in use: `lsof -i :3000`.
</details>

<details>
<summary><strong>Uploaded documents aren't being retrieved</strong></summary>

- Confirm the embedding model is set to `nomic-embed-text` in **Admin → Documents**.
- Re-upload documents *after* changing embedding settings — chunks embedded with the wrong model are useless.
- Make sure Hybrid Search is enabled.
</details>

---

## Disk Footprint

| Component | Approximate size |
|---|---|
| Ollama binary | ~150 MB |
| Llama 3.2 3B model | ~2 GB |
| `nomic-embed-text` | ~274 MB |
| Docker Desktop | ~2.5 GB |
| Open WebUI image + volume | ~1.5 GB (plus your documents) |
| **Total before documents** | **~6.4 GB** |

---

## Credits

- [Ollama](https://ollama.com) — local LLM runtime.
- [Open WebUI](https://github.com/open-webui/open-webui) — chat interface with built-in RAG.
- [Meta Llama 3.2](https://ai.meta.com/blog/llama-3-2-connect-2024-vision-edge-mobile-devices/) — chat model.
- [`nomic-embed-text`](https://ollama.com/library/nomic-embed-text) — embedding model.

---

## License

This repository is intended as a personal reference / example. The components it installs are subject to their own upstream licenses.
