#!/bin/zsh
set -euo pipefail

cd -- "${0:A:h:h}"
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
swiftc Sources/Jingwei/Workspace.swift Tests/WorkspaceChecks.swift -o "$scratch/workspace-checks"
"$scratch/workspace-checks"
