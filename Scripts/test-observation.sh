#!/bin/bash
# Test the real C helper loop and its pipes without connecting to a trackpad.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun clang -O2 -Wall -Werror Scripts/CheckObservation.c -framework CoreFoundation -o "$work/fixture"
python3 - "$work/fixture" <<'PY'
import os,subprocess,sys
overlap = subprocess.run([sys.argv[1],"--overlap"], capture_output=True, timeout=5, check=True)
rows = [line.split() for line in overlap.stdout.splitlines()]
if [(int(r[1]),float(r[2]),int(r[3])) for r in rows] != [(1,0.001,1),(2,0.002,0)]:
    sys.exit(f"Contact and lift out of order: {rows!r}")
print("PASS concurrent contact and lift remain in sequence")
for stage in ["ready","frame"]:
    for failure,status in [("eintr",0),("full",8),("blocked",8),("short",7),("closed",7)]:
        fault = f"{stage}-{failure}"
        read,write = os.pipe()
        try:
            p = subprocess.run([sys.argv[1],"--speed",fault],stdin=read,capture_output=True,timeout=5)
        finally:
            os.close(read)
            os.close(write)
        ready = stage == "frame" or status == 0
        expected = b"READY\n" if ready else b""
        if status == 0:
            expected += b"F 1 615.000000 1 9 4 0.500000 0.900000 0\n"
        if (p.returncode != status or p.stdout != expected or
                p.stderr.split() != [b"615" if ready else b"0",b"1",b"1"]):
            sys.exit(f"Unexpected {fault} result {p.returncode} {p.stdout!r} {p.stderr!r}")
    print(f"PASS {stage} EINTR, EAGAIN, EWOULDBLOCK, short write, broken pipe and teardown")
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
