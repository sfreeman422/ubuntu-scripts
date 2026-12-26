#!/bin/bash
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/install-llama-cli.sh"
test_dir="$(mktemp -d)"
trap 'rm -rf -- "$test_dir"' EXIT

cat > "$test_dir/curl" <<'EOF'
#!/bin/sh
echo download >> "$TEST_FIXTURE/log"
[ "$TEST_MODE" != download-fail ] || exit 1
: > "$4"
EOF

cat > "$test_dir/sha256sum" <<'EOF'
#!/bin/sh
[ "$TEST_MODE" != checksum-fail ]
EOF

cat > "$test_dir/tar" <<'EOF'
#!/bin/sh
echo extract >> "$TEST_FIXTURE/log"
mkdir -p "$4/llama-b13722"
cp "$TEST_ROOT/llama-cli" "$4/llama-b13722/llama-cli"
EOF

cat > "$test_dir/uname" <<'EOF'
#!/bin/sh
if [ "$TEST_MODE" = unsupported ]; then echo mips; else echo x86_64; fi
EOF

cat > "$test_dir/llama-cli" <<'EOF'
#!/bin/sh
[ "$1" = --version ]
EOF
chmod +x "$test_dir/curl" "$test_dir/sha256sum" "$test_dir/tar" "$test_dir/uname" "$test_dir/llama-cli"

run_case() {
    local mode="$1" expected="$2" fixture="$test_dir/$1"
    mkdir -p "$fixture/bin" "$fixture/home/.local/bin"
    for tool in mkdir mktemp rm cp mv ln; do
        ln -s "$(command -v "$tool")" "$fixture/bin/$tool"
    done
    for tool in curl sha256sum tar uname; do
        ln -s "$test_dir/$tool" "$fixture/bin/$tool"
    done
    case "$mode" in
        existing) cp "$test_dir/llama-cli" "$fixture/bin/llama-cli" ;;
        conflict) ln -s /does/not/exist "$fixture/home/.local/bin/llama-cli" ;;
    esac

    if TEST_ROOT="$test_dir" TEST_FIXTURE="$fixture" TEST_MODE="$mode" \
        HOME="$fixture/home" PATH="$fixture/bin" /bin/bash "$script" >"$fixture/output" 2>&1; then
        result=success
    else
        result=failure
    fi
    if [[ "$result" != "$expected" ]]; then
        cat "$fixture/output"
        echo "$mode: expected $expected, got $result" >&2
        exit 1
    fi

    case "$mode" in
        existing) [[ ! -e "$fixture/log" ]] ;;
        install)
            [[ -x "$fixture/home/.local/bin/llama-cli" ]]
            TEST_ROOT="$test_dir" TEST_FIXTURE="$fixture" TEST_MODE="$mode" \
                HOME="$fixture/home" PATH="$fixture/bin" /bin/bash "$script" > /dev/null
            [[ "$(grep -c '^download$' "$fixture/log")" == 1 ]]
            ;;
        conflict) [[ -L "$fixture/home/.local/bin/llama-cli" && ! -e "$fixture/log" ]] ;;
        unsupported) [[ ! -e "$fixture/log" ]] ;;
        checksum-fail) grep -Fxq download "$fixture/log" && ! grep -Fxq extract "$fixture/log" ;;
        download-fail) grep -Fxq download "$fixture/log" ;;
    esac
    if compgen -G "$fixture/home/.local/share/llama.cpp/.install.*" >/dev/null; then
        echo "$mode: temporary files were not removed" >&2
        exit 1
    fi
}

run_case existing success
run_case install success
run_case conflict failure
run_case unsupported failure
run_case checksum-fail failure
run_case download-fail failure
echo "llama-cli installer tests passed."
