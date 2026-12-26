#!/bin/bash
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/ai-setup.sh"
test_dir="$(mktemp -d)"
trap 'rm -rf -- "$test_dir"' EXIT

cat > "$test_dir/ollama-stub" <<'EOF'
#!/bin/sh
[ "$1" = list ] && [ "$OLLAMA_HOST" = 127.0.0.1:11434 ] \
    && [ -f "$TEST_FIXTURE/ready" ]
EOF

cat > "$test_dir/installer" <<'EOF'
#!/bin/sh
[ "$TEST_MODE" != installer-fail ] || exit 1
cp "$TEST_ROOT/ollama-stub" "$TEST_FIXTURE/bin/ollama"
chmod +x "$TEST_FIXTURE/bin/ollama"
touch "$TEST_FIXTURE/ready"
EOF

cat > "$test_dir/curl" <<'EOF'
#!/bin/sh
echo download >> "$TEST_FIXTURE/log"
[ "$TEST_MODE" != download-fail ] || exit 1
cp "$TEST_ROOT/installer" "$4"
EOF

cat > "$test_dir/sudo" <<'EOF'
#!/bin/sh
case "$*" in
    "apt-get update")
        echo apt-update >> "$TEST_FIXTURE/log"
        ;;
    "apt-get install -y zstd")
        echo install-zstd >> "$TEST_FIXTURE/log"
        [ "$TEST_MODE" != prereq-fail ] || exit 1
        ln -s "$TEST_ROOT/noop" "$TEST_FIXTURE/bin/zstd"
        ;;
    "systemctl start ollama")
        echo start >> "$TEST_FIXTURE/log"
        [ "$TEST_MODE" != service-fail ] || exit 1
        [ "$TEST_MODE" = unresponsive ] || touch "$TEST_FIXTURE/ready"
        ;;
    *) exit 1 ;;
esac
EOF

cat > "$test_dir/noop" <<'EOF'
#!/bin/sh
exit 0
EOF
cat > "$test_dir/llama-cli" <<'EOF'
#!/bin/sh
echo llama >> "$TEST_FIXTURE/llama-log"
[ "$TEST_MODE" != llama-fail ]
EOF
chmod +x "$test_dir/curl" "$test_dir/sudo" "$test_dir/noop" "$test_dir/ollama-stub" "$test_dir/llama-cli"

run_case() {
    local mode="$1" expected="$2" fixture="$test_dir/$1"
    mkdir -p "$fixture/bin"
    for tool in sh mktemp rm cp chmod touch ln dirname; do
        ln -s "$(command -v "$tool")" "$fixture/bin/$tool"
    done
    ln -s "$test_dir/curl" "$fixture/bin/curl"
    ln -s "$test_dir/sudo" "$fixture/bin/sudo"
    ln -s "$test_dir/noop" "$fixture/bin/systemctl"
    ln -s "$test_dir/noop" "$fixture/bin/sleep"
    ln -s "$test_dir/llama-cli" "$fixture/bin/llama-cli"
    mkdir -p "$fixture/home"
    case "$mode" in
        prereq-install|prereq-fail|existing-no-zstd) ;;
        *) ln -s "$test_dir/noop" "$fixture/bin/zstd" ;;
    esac

    case "$mode" in
        existing-ready|existing-no-zstd|llama-fail|start-ready|service-fail|unresponsive)
            cp "$test_dir/ollama-stub" "$fixture/bin/ollama"
            ;;
    esac
    [[ "$mode" != existing-ready && "$mode" != existing-no-zstd && "$mode" != llama-fail ]] || touch "$fixture/ready"

    if TEST_ROOT="$test_dir" TEST_FIXTURE="$fixture" TEST_MODE="$mode" \
        HOME="$fixture/home" TMPDIR="$fixture" PATH="$fixture/bin" /bin/bash "$script" >"$fixture/output" 2>&1; then
        result=success
    else
        result=failure
    fi
    if [[ "$result" != "$expected" ]]; then
        cat "$fixture/output"
        echo "$mode: expected $expected, got $result" >&2
        exit 1
    fi
    [[ -f "$fixture/llama-log" ]]

    case "$mode" in
        existing-ready|existing-no-zstd|llama-fail) [[ ! -e "$fixture/log" ]] ;;
        install-ready) grep -Fxq download "$fixture/log" ;;
        prereq-install) grep -Fxq install-zstd "$fixture/log" && grep -Fxq download "$fixture/log" ;;
        prereq-fail) grep -Fxq install-zstd "$fixture/log" && ! grep -Fxq download "$fixture/log" ;;
        start-ready) grep -Fxq start "$fixture/log" ;;
        download-fail|installer-fail) grep -Fxq download "$fixture/log" ;;
        service-fail|unresponsive) grep -Fxq start "$fixture/log" ;;
    esac
    if compgen -G "$fixture/tmp.*" >/dev/null; then
        echo "$mode: installer temporary file was not removed" >&2
        exit 1
    fi
}

run_case existing-ready success
run_case existing-no-zstd success
run_case install-ready success
run_case prereq-install success
run_case prereq-fail failure
run_case llama-fail failure
run_case start-ready success
run_case download-fail failure
run_case installer-fail failure
run_case service-fail failure
run_case unresponsive failure
echo "AI setup tests passed."
