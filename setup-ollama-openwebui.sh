#!/bin/bash
# ==============================================================================
# Ollama + Open WebUI RAG Setup Script
# Target: MacBook Air M1 · 8GB RAM
# Models: Llama 3.2 (3B) + nomic-embed-text
# ==============================================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

print_step() { echo -e "\n${GREEN}▶ $1${NC}"; }
print_warn() { echo -e "${YELLOW}⚠ $1${NC}"; }
print_error() { echo -e "${RED}✖ $1${NC}"; }

# ------------------------------------------------------------------------------
# Step 1: Check prerequisites
# ------------------------------------------------------------------------------
print_step "Checking prerequisites..."

# Check macOS
if [[ "$(uname)" != "Darwin" ]]; then
    print_error "This script is for macOS only."
    exit 1
fi

# Check Homebrew
if ! command -v brew &> /dev/null; then
    print_warn "Homebrew not found. Installing..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
else
    echo "  Homebrew: OK"
fi

# Check Docker
if ! command -v docker &> /dev/null; then
    print_error "Docker not found. Please install Docker Desktop from:"
    echo "  https://www.docker.com/products/docker-desktop/"
    echo ""
    echo "After installing, open Docker Desktop, then re-run this script."
    exit 1
else
    echo "  Docker: OK"
fi

# Check Docker is running
if ! docker info &> /dev/null 2>&1; then
    print_error "Docker Desktop is not running. Please start it and re-run this script."
    exit 1
else
    echo "  Docker running: OK"
fi

# ------------------------------------------------------------------------------
# Step 2: Install Ollama
# ------------------------------------------------------------------------------
print_step "Installing Ollama..."

if command -v ollama &> /dev/null; then
    echo "  Ollama already installed: $(ollama --version 2>/dev/null || echo 'version unknown')"
else
    brew install ollama
    echo "  Ollama installed successfully"
fi

# Start Ollama if not running
if ! curl -s http://localhost:11434 > /dev/null 2>&1; then
    print_step "Starting Ollama server..."
    ollama serve &
    OLLAMA_PID=$!
    sleep 3

    if ! curl -s http://localhost:11434 > /dev/null 2>&1; then
        print_error "Failed to start Ollama. Try running 'ollama serve' manually."
        exit 1
    fi
    echo "  Ollama server started (PID: $OLLAMA_PID)"
else
    echo "  Ollama server already running"
fi

# ------------------------------------------------------------------------------
# Step 3: Pull models
# ------------------------------------------------------------------------------
print_step "Pulling Llama 3.2 (3B) chat model (~2 GB)..."
ollama pull llama3.2:3b

print_step "Pulling nomic-embed-text embedding model (~274 MB)..."
ollama pull nomic-embed-text

echo ""
echo "  Models downloaded:"
ollama list

# ------------------------------------------------------------------------------
# Step 4: Set Ollama environment for 8GB RAM
# ------------------------------------------------------------------------------
print_step "Configuring Ollama for 8GB RAM..."

# Add memory-saving env vars to .zshrc if not already present
ZSHRC="$HOME/.zshrc"
if ! grep -q "OLLAMA_KEEP_ALIVE" "$ZSHRC" 2>/dev/null; then
    echo "" >> "$ZSHRC"
    echo "# Ollama config (added by setup script)" >> "$ZSHRC"
    echo "export OLLAMA_KEEP_ALIVE=5m" >> "$ZSHRC"
    echo "export OLLAMA_MAX_LOADED_MODELS=1" >> "$ZSHRC"
    echo "  Added OLLAMA_KEEP_ALIVE=5m and OLLAMA_MAX_LOADED_MODELS=1 to ~/.zshrc"
else
    echo "  Ollama env vars already configured in ~/.zshrc"
fi

# Apply for current session
export OLLAMA_KEEP_ALIVE=5m
export OLLAMA_MAX_LOADED_MODELS=1

# ------------------------------------------------------------------------------
# Step 5: Run Open WebUI in Docker
# ------------------------------------------------------------------------------
print_step "Setting up Open WebUI..."

# Remove existing container if present
if docker ps -a --format '{{.Names}}' | grep -q '^open-webui$'; then
    print_warn "Existing open-webui container found. Removing..."
    docker stop open-webui 2>/dev/null || true
    docker rm open-webui 2>/dev/null || true
fi

docker run -d \
  -p 3000:8080 \
  --add-host=host.docker.internal:host-gateway \
  -e OLLAMA_BASE_URL=http://host.docker.internal:11434 \
  -v open-webui:/app/backend/data \
  --memory=2g \
  --name open-webui \
  --restart always \
  ghcr.io/open-webui/open-webui:main

echo "  Open WebUI container started"

# Wait for Open WebUI to be ready
print_step "Waiting for Open WebUI to initialize (this takes ~30-60 seconds)..."
for i in $(seq 1 60); do
    if curl -s http://localhost:3000 > /dev/null 2>&1; then
        echo "  Open WebUI is ready!"
        break
    fi
    if [ "$i" -eq 60 ]; then
        print_warn "Open WebUI is still starting. Check 'docker logs open-webui' if it doesn't come up."
    fi
    sleep 2
done

# ------------------------------------------------------------------------------
# Done!
# ------------------------------------------------------------------------------
echo ""
echo -e "${GREEN}=============================================${NC}"
echo -e "${GREEN}  Setup Complete!${NC}"
echo -e "${GREEN}=============================================${NC}"
echo ""
echo "  Open WebUI:  http://localhost:3000"
echo "  Ollama API:  http://localhost:11434"
echo ""
echo "  Next steps:"
echo "  1. Open http://localhost:3000 in your browser"
echo "  2. Create an admin account (first signup = admin)"
echo "  3. Select 'llama3.2:3b' as your model"
echo "  4. Configure RAG:"
echo "     → Admin Panel → Settings → Documents"
echo "     → Set Embedding Engine to 'Ollama'"
echo "     → Set Embedding Model to 'nomic-embed-text'"
echo "     → Set Chunk Size to 1500, Overlap to 100"
echo "     → Enable Hybrid Search"
echo "  5. Upload docs: Workspace → Knowledge → + New"
echo "  6. In chat, type '#' to attach a knowledge collection"
echo ""
echo "  Useful commands:"
echo "    docker logs open-webui     # View logs"
echo "    docker restart open-webui  # Restart"
echo "    ollama list                # List models"
echo ""
