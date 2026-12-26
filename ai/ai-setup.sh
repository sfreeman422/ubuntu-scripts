#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

setup_ollama() (
echo "🦙 Setting up Ollama for local models..."

if command -v ollama >/dev/null 2>&1; then
    echo "✅ Ollama is already installed."
else
    if ! command -v curl >/dev/null 2>&1; then
        echo "❌ curl is required to install Ollama."
        exit 1
    fi

    if ! command -v zstd >/dev/null 2>&1; then
        echo "Installing zstd, required by the Ollama installer..."
        if ! sudo apt-get update || ! sudo apt-get install -y zstd || ! command -v zstd >/dev/null 2>&1; then
            echo "❌ Could not install zstd."
            exit 1
        fi
    fi

    installer="$(mktemp)" || exit 1
    trap 'rm -f -- "$installer"' EXIT

    echo "The official Ollama installer may install GPU drivers if they are missing."
    if ! curl -fsSL https://ollama.com/install.sh -o "$installer" || ! sh "$installer"; then
        echo "❌ Ollama installation failed. See https://docs.ollama.com/linux"
        exit 1
    fi
fi

if ! command -v ollama >/dev/null 2>&1; then
    echo "❌ Ollama is not available on PATH."
    exit 1
fi

if ! OLLAMA_HOST=127.0.0.1:11434 ollama list >/dev/null 2>&1; then
    echo "Starting the Ollama service..."
    if ! command -v systemctl >/dev/null 2>&1 || ! sudo systemctl start ollama; then
        echo "❌ Could not start Ollama. See https://docs.ollama.com/linux"
        exit 1
    fi
fi

for attempt in {1..10}; do
    if OLLAMA_HOST=127.0.0.1:11434 ollama list >/dev/null 2>&1; then
        echo "✅ Ollama is ready on localhost."
        echo "   Run: ollama run qwen3.5:4b"
        echo "   The model downloads on first use; run 'ollama ps' to see GPU/CPU usage."
        exit 0
    fi
    sleep 1
done

echo "❌ Ollama is not responding on localhost:11434."
exit 1
)

result=0
setup_ollama || result=1
"$SCRIPT_DIR/install-llama-cli.sh" || result=1
exit "$result"
