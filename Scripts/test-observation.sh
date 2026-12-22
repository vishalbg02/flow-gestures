#!/bin/bash
# Test the real C helper loop and its pipes without connecting to a trackpad.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun clang -O2 -Wall -Werror Scripts/CheckObservation.c -framework CoreFoundation -o "$work/fixture"
python3 - "$work/fixture" <<'PY'
import os,subprocess,sys
for mode,deadline in [("--observe",1805),("--speed",615),("--guided",315),("--everyday",615)]:
    for stop in [False,True]:
        read,write = os.pipe()
        if stop: os.close(write)
        try:
            p = subprocess.run([sys.argv[1],mode],stdin=read,capture_output=True,timeout=5)
        finally:
            os.close(read)
            if not stop: os.close(write)
        if p.returncode or p.stdout != b"READY\n" or p.stderr.split() != [str(0 if stop else deadline).encode(),b"1",b"1"]:
            sys.exit(f"Unexpected helper result {mode} {p.returncode} {p.stdout!r} {p.stderr!r}")
    print(f"PASS {mode} deadline {deadline}s and closed control pipe")
PY
