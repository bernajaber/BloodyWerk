#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
./scripts/bootstrap.sh
export PATH="$PWD/.local/toolchain:$PATH"
blood pkg fetch
blood --frozen check
blood --frozen lint
blood --frozen test --all-reaching
git diff --exit-code -- package.lock workspace.blood
if [ "$(uname -s)" = Linux ]; then
  ./scripts/upstream.sh verify
  ./scripts/upstream.sh status
fi
