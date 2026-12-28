#!/usr/bin/env bash
# MSYS2 UCRT64 environment for the official ACE 6.5.21 / TAO 2.5.21 experiment.
# Usage: source mingw-official/env.sh

MINGW_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export REPO_ROOT=$(cd "$MINGW_DIR/.." && pwd)

export ACE_ROOT="$REPO_ROOT/ACE_wrappers"
export TAO_ROOT="$ACE_ROOT/TAO"
export MPC_ROOT="$ACE_ROOT/MPC"
export DDS_ROOT="$REPO_ROOT"

export PATH="$ACE_ROOT/bin:$TAO_ROOT/bin:$DDS_ROOT/bin:$PATH"
export PATH="$ACE_ROOT/lib:$TAO_ROOT/lib:$DDS_ROOT/lib:$PATH"

echo "REPO_ROOT=$REPO_ROOT"
echo "ACE_ROOT=$ACE_ROOT"
echo "TAO_ROOT=$TAO_ROOT"
echo "MPC_ROOT=$MPC_ROOT"
echo "DDS_ROOT=$DDS_ROOT"
echo "gcc: $(command -v gcc)"
