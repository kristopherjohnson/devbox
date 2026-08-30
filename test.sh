#!/usr/bin/env bash
set -euo pipefail

IMAGE="devbox"
CONTAINER="devbox-test"

cleanup() {
	docker stop "$CONTAINER" >/dev/null 2>&1 || true
	docker rm "$CONTAINER" >/dev/null 2>&1 || true
}
trap cleanup EXIT

build_image() {
	docker build --platform linux/arm64 -t "$IMAGE" .
}

wait_for_container() {
	local attempts=0
	while ! docker exec -u dev "$CONTAINER" true >/dev/null 2>&1; do
		if (( attempts >= 30 )); then
			echo "Timed out waiting for container to be ready" >&2
			exit 1
		fi
		sleep 1
		((attempts++)) || true
	done
}

start_container() {
	docker run --platform linux/arm64 --name "$CONTAINER" -d "$IMAGE"
	wait_for_container
}

exec_dev() {
	docker exec -u dev "$CONTAINER" bash -lc "$1"
}

PASS=0
FAIL=0

run_test() {
	local name="$1"
	local cmd="$2"
	local output
	if output=$(exec_dev "$cmd" 2>&1); then
		echo "PASS: $name"
		((PASS++)) || true
	else
		echo "FAIL: $name"
		while IFS= read -r line; do
			echo "    $line"
		done <<< "$output"
		((FAIL++)) || true
	fi
}

echo "Building image..."
build_image

echo "Starting container..."
start_container

# Rust
run_test "Rust: cargo builds and runs" \
	"cd /tmp && rm -rf rust_test && cargo new rust_test && cd rust_test && cargo run"
run_test "Rust: rustfmt available" "rustfmt --version"
run_test "Rust: clippy available" "cargo clippy --version"
run_test "Rust: rust-analyzer available" "rust-analyzer --version"

# Python
run_test "Python: interpreter runs" "python3 -c 'print(\"hello\")'"
run_test "Python: ruff available" "ruff --version"
run_test "Python: pylint available" "pylint --version"
run_test "Python: mypy available" "mypy --version"
run_test "Python: pyright available" "pyright --version"

# TypeScript
run_test "TypeScript: compiles and runs" \
	"echo 'console.log(\"hello\");' > /tmp/tstest.ts && tsc /tmp/tstest.ts && node /tmp/tstest.js"
run_test "TypeScript: prettier available" "prettier --version"
run_test "TypeScript: eslint available" "eslint --version"
run_test "TypeScript: typescript-language-server available" "typescript-language-server --version"

# Go
run_test "Go: builds and runs" \
	"mkdir -p /tmp/gotest && cd /tmp/gotest && go mod init test && printf 'package main\\nimport \"fmt\"\\nfunc main(){ fmt.Println(\"hello\") }\\n' > main.go && go run ."
run_test "Go: staticcheck available" "staticcheck --version"
run_test "Go: gopls available" "gopls version"

# C/C++
run_test "C++: compiles and runs" \
	"printf '#include <iostream>\\nint main(){ std::cout << \"hello\" << std::endl; return 0; }\\n' > /tmp/cpptest.cpp && clang++ -std=c++17 /tmp/cpptest.cpp -o /tmp/cpptest && /tmp/cpptest"
run_test "C++: clang-format available" "clang-format --version"
run_test "C++: clang-tidy available" "clang-tidy --version"
run_test "C++: clangd available" "clangd --version"

# Shell
run_test "Shell: script runs" \
	"echo 'echo hello' > /tmp/shtest.sh && bash /tmp/shtest.sh"
run_test "Shell: shellcheck available" "shellcheck --version"
run_test "Shell: shfmt available" "shfmt --version"
run_test "Shell: bash-language-server available" "bash-language-server --version"

# C#
run_test "C#: dotnet builds and runs" \
	"mkdir -p /tmp/cstest && cd /tmp/cstest && dotnet new console && dotnet run"
run_test "C#: dotnet format available" "dotnet format --version"
run_test "C#: OmniSharp available" "which OmniSharp"

# JavaScript
run_test "JavaScript: node runs" \
	"echo 'console.log(\"hello\");' > /tmp/jstest.js && node /tmp/jstest.js"
run_test "JavaScript: node available" "node --version"

echo
echo "Results: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]] || exit 1
