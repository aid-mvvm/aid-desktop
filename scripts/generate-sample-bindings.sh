#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: generate-sample-bindings.sh --aid-ios-dir <path> --aid-mvvm-dir <path> [--out-dir <path>]

Options:
  --aid-ios-dir <path>   Path to the aid-ios repository.
  --aid-mvvm-dir <path>  Path to the aid-mvvm repository.
  --out-dir <path>       Output directory for generated bindings.
                         Defaults to <aid-desktop repo root>/.generated/sample-bindings.

Environment variables:
  AID_IOS_DIR            Used when --aid-ios-dir is not provided.
  AID_MVVM_DIR           Used when --aid-mvvm-dir is not provided.
EOF
}

AID_IOS_DIR="${AID_IOS_DIR:-}"
AID_MVVM_DIR="${AID_MVVM_DIR:-}"
OUT_DIR=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --aid-ios-dir)
            if [[ $# -lt 2 ]]; then
                echo "Error: --aid-ios-dir requires a path argument." >&2
                usage >&2
                exit 1
            fi
            AID_IOS_DIR="$2"
            shift 2
            ;;
        --aid-mvvm-dir)
            if [[ $# -lt 2 ]]; then
                echo "Error: --aid-mvvm-dir requires a path argument." >&2
                usage >&2
                exit 1
            fi
            AID_MVVM_DIR="$2"
            shift 2
            ;;
        --out-dir)
            if [[ $# -lt 2 ]]; then
                echo "Error: --out-dir requires a path argument." >&2
                usage >&2
                exit 1
            fi
            OUT_DIR="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Error: Unknown argument: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if [[ -z "$AID_IOS_DIR" ]]; then
    echo "Error: --aid-ios-dir (or AID_IOS_DIR) is required." >&2
    usage >&2
    exit 1
fi

if [[ -z "$AID_MVVM_DIR" ]]; then
    echo "Error: --aid-mvvm-dir (or AID_MVVM_DIR) is required." >&2
    usage >&2
    exit 1
fi

if [[ ! -d "$AID_IOS_DIR" ]]; then
    echo "Error: aid-ios directory does not exist: $AID_IOS_DIR" >&2
    exit 1
fi

if [[ ! -d "$AID_MVVM_DIR" ]]; then
    echo "Error: aid-mvvm directory does not exist: $AID_MVVM_DIR" >&2
    exit 1
fi

if [[ ! -f "$AID_IOS_DIR/scripts/generate-sample-bindings.sh" ]]; then
    echo "Error: aid-ios sample bindings script not found: $AID_IOS_DIR/scripts/generate-sample-bindings.sh" >&2
    exit 1
fi

if [[ -z "$OUT_DIR" ]]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
    OUT_DIR="$REPO_ROOT/.generated/sample-bindings"
fi

bash "$AID_IOS_DIR/scripts/generate-sample-bindings.sh" --aid-mvvm-dir "$AID_MVVM_DIR" --out-dir "$OUT_DIR"
