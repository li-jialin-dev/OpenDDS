#!/usr/bin/env bash
# Prepare official ACE 6.5.21 / TAO 2.5.21 for MSYS2 UCRT64 MinGW.
# Run from an MSYS2 UCRT64 terminal:
#   bash mingw-official/prepare-ace.sh

set -euo pipefail

MINGW_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$MINGW_DIR/env.sh"

if [ ! -d "$ACE_ROOT/ace" ]; then
  echo "ERROR: $ACE_ROOT/ace not found." >&2
  exit 1
fi

ACE_PATCH="$MINGW_DIR/patches/ace-6.5.21-mingw-max-time.patch"
if [ -f "$ACE_PATCH" ] && [ -f "$ACE_ROOT/ace/Time_Value.cpp" ]; then
  if ! grep -q '__MINGW32__' "$ACE_ROOT/ace/Time_Value.cpp"; then
    echo "Applying ACE MinGW max_time patch..."
    (cd "$ACE_ROOT" && patch -p1 < "$ACE_PATCH")
  fi
fi

cat > "$ACE_ROOT/ace/config.h" <<'EOF'
#include "ace/config-win32.h"
EOF

cat > "$ACE_ROOT/include/makeinclude/platform_macros.GNU" <<'EOF'
TCPU := generic
buildbits = 64
threads = 1
ssl = 0
optimize = 1
debug = 0
fl_reactor = 0
tk_reactor = 0
boost = 0
inline = 0

CCFLAGS += -std=gnu++11
include $(ACE_ROOT)/include/makeinclude/platform_mingw32.GNU
EOF

mkdir -p "$ACE_ROOT/bin/MakeProjectCreator/config"
cat > "$ACE_ROOT/bin/MakeProjectCreator/config/default.features" <<'EOF'
qos=0
ssl=0
ipv6=0
EOF

echo "Prepared:"
echo "  $ACE_ROOT/ace/config.h"
echo "  $ACE_ROOT/include/makeinclude/platform_macros.GNU"
echo "  $ACE_ROOT/bin/MakeProjectCreator/config/default.features"
