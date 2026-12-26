#!/bin/bash

version="b13722"
install_root="$HOME/.local/share/llama.cpp"
install_dir="$install_root/llama-$version"
bin_dir="$HOME/.local/bin"

echo "🦙 Setting up the standalone llama.cpp CLI..."

if command -v llama-cli >/dev/null 2>&1; then
    if llama-cli --version; then
        echo "✅ llama-cli is already installed."
        exit 0
    fi
    echo "❌ Existing llama-cli could not be run; leaving it unchanged."
    exit 1
fi

if [[ -x "$bin_dir/llama-cli" ]]; then
    if "$bin_dir/llama-cli" --version; then
        echo "✅ llama-cli is already installed. Add $bin_dir to PATH."
        exit 0
    fi
    echo "❌ Existing llama-cli could not be run; leaving it unchanged."
    exit 1
fi
if [[ -e "$bin_dir/llama-cli" || -L "$bin_dir/llama-cli" ]]; then
    echo "❌ $bin_dir/llama-cli already exists; leaving it unchanged."
    exit 1
fi

case "$(uname -m)" in
    x86_64)
        arch="x64"
        digest="40fa057faaa6157a8515db5b55be4a599ff7b947e8c476ea416565b275cdfe98"
        ;;
    aarch64|arm64)
        arch="arm64"
        digest="a86e8728166582dc90879f71031eba7ea72d785a5be89e7e34cfbefce360ab06"
        ;;
    *)
        echo "❌ No prebuilt llama-cli package for this architecture."
        exit 1
        ;;
esac

if ! mkdir -p "$install_root" "$bin_dir"; then
    echo "❌ Could not create llama-cli installation directories."
    exit 1
fi

if [[ -e "$install_dir" || -L "$install_dir" ]]; then
    if ! "$install_dir/llama-cli" --version; then
        echo "❌ Existing $install_dir is unusable; leaving it unchanged."
        exit 1
    fi
else
    temp_dir="$(mktemp -d "$install_root/.install.XXXXXXXX")" || exit 1
    trap 'rm -rf -- "$temp_dir"' EXIT
    archive="$temp_dir/llama.tar.gz"
    url="https://github.com/ggml-org/llama.cpp/releases/download/$version/llama-$version-bin-ubuntu-vulkan-$arch.tar.gz"

    if ! curl -fsSL "$url" -o "$archive" \
        || ! printf '%s  %s\n' "$digest" "$archive" | sha256sum -c - \
        || ! tar -xzf "$archive" -C "$temp_dir" \
        || ! "$temp_dir/llama-$version/llama-cli" --version \
        || ! mv -T "$temp_dir/llama-$version" "$install_dir"; then
        echo "❌ llama-cli installation failed. See https://github.com/ggml-org/llama.cpp"
        exit 1
    fi
fi

if ! ln -s "$install_dir/llama-cli" "$bin_dir/llama-cli" \
    || ! "$bin_dir/llama-cli" --version; then
    echo "❌ Could not link or run $bin_dir/llama-cli."
    exit 1
fi

echo "✅ llama-cli installed in $bin_dir (add it to PATH if needed)."
echo "   Run 'llama-cli --help' or 'llama-cli --list-devices' to get started."
