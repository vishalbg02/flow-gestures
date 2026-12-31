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
inventory = subprocess.run([sys.argv[1],"--inventory","device-idle"],capture_output=True,timeout=5,check=True)
if inventory.stdout != b"devices=1 builtIn=1\n" or inventory.stderr.split() != [b"0"]*4:
    sys.exit(f"Inventory must not start, stop or poll the device: {inventory!r}")
print("PASS inventory avoids device start, polling and teardown")
def fixture(devices,*arguments):
    read,write = os.pipe()
    try:
        return subprocess.run([sys.argv[1],*arguments],stdin=read,capture_output=True,timeout=5,
                              env={**os.environ,"FIXTURE_DEVICES":devices})
    finally:
        os.close(read)
        os.close(write)
# Devices, inventory line, helper status and how many pads it starts.
for devices,line,status,pads in [
    ("B","devices=1 builtIn=1",0,1),
    ("Bm","devices=2 builtIn=1",0,1),
    ("Bt","devices=2 builtIn=1",0,1),
    ("Bu","devices=2 builtIn=1",0,1),
    ("Bi","devices=2 builtIn=1",0,1),
    ("M","devices=1 builtIn=0 external=1",0,1),
    ("mM","devices=2 builtIn=0 external=1",0,1),
    ("BM","devices=2 builtIn=1 external=1",0,2),
    ("MBNm","devices=4 builtIn=1 external=2",0,3),
    ("m","devices=1 builtIn=0",4,0),
    ("u","devices=1 builtIn=0",4,0),
    ("","devices=0 builtIn=0",4,0),
    ("BB","devices=2 builtIn=2",4,0),
]:
    p = fixture(devices,"--inventory")
    if p.returncode or p.stdout.decode() != line+"\n" or p.stderr.split() != [b"0"]*3:
        sys.exit(f"Unexpected inventory for {devices!r}: {p!r}")
    p = fixture(devices,"--speed")
    if (p.returncode != status or p.stdout != (b"" if status else b"READY\n") or
            p.stderr.split()[-2:] != [str(pads).encode()]*2):
        sys.exit(f"Unexpected start for {devices!r}: {p!r}")
print("PASS built-in and external trackpads, without mice, Touch Bars or unidentified surfaces")
for devices in ["BM-B@3","B-BM@3","M-@3","M-N@3","BM-BN@3"]:
    p = fixture(devices,"--speed")
    if p.returncode != 9 or p.stdout != b"READY\n" or p.stderr.split()[0] != b"3":
        sys.exit(f"Unexpected hot plug result for {devices!r}: {p!r}")
for devices in ["B-Bm@3","BM-MB@3"]:
    p = fixture(devices,"--speed")
    if p.returncode != (7 if "M" in devices else 0) or p.stderr.split()[0] != b"615":
        sys.exit(f"An unrelated device change stopped {devices!r}: {p!r}")
p = fixture("BM","--speed","device-external-asleep")
if p.returncode or p.stdout != b"READY\n":
    sys.exit(f"A sleeping external pad disabled the built-in one: {p!r}")
print("PASS connecting or removing a trackpad ends the stream, other devices do not")
# Each step, then the contact count and phase reported (none when withheld).
for name,steps,expected in [
    ("either pad works alone","B1 B4 B7 B0 M1 M4 M0","1:1 1:4 1:7 0:0 1:1 1:4 0:0"),
    ("an idle pad cannot end a stroke","B4 M0 M7 M1 B4 B0","1:4 1:4 0:0"),
    ("a second pad cancels until both lift","B4 M4 B4 B0 M4 M0 B4 B0","1:4 2:0 2:0 2:0 2:0 0:0 1:4 0:0"),
    ("the first lift cannot commit","B4 M4 M0 B4 B7 M4 M0","1:4 2:0 2:0 2:0 0:0 1:4 0:0"),
    ("two fingers on the other pad","B4 M+ M0 B0","1:4 2:0 2:0 0:0"),
    ("two fingers on one pad","M+ B0 M0","2:0 0:0"),
    ("an unknown device is ignored","B4 X4 X0 B0","1:4 0:0"),
]:
    p = subprocess.run([sys.argv[1],"--script",*steps.split()],capture_output=True,timeout=5)
    rows = [line.split() for line in p.stdout.decode().splitlines()]
    if (p.returncode or " ".join(f"{r[3]}:{r[5]}" for r in rows) != expected or
            [int(r[1]) for r in rows] != list(range(1,len(rows)+1)) or
            any(r[3] != "1" and r[4:] != ["0"]*2+["0.000000"]*2+["0"] for r in rows)):
        sys.exit(f"Unexpected frames when {name}: {p!r}")
print("PASS one trackpad owns each stroke and a second one cancels it")
# Contact count, number and phase for each frame.
thumb = "7:4:0.5:0.1"
for name,steps,expected in [
    ("a resting thumb does not cancel a slide",
     ["1 "+thumb,"1.5 "+thumb,f"1.6 {thumb} 8:3:0.97:0.4",f"1.7 {thumb} 8:4:0.97:0.6",f"1.8 {thumb} 8:5:0.97:0.6","1.9 "+thumb,"2 7:5:0.5:0.1","2.1"],
     "1:7:4 1:7:4 0:0:0 1:8:3 1:8:4 1:8:5 0:0:0 1:7:5 0:0:0"),
    ("two fingers that land together cancel",[f"1 {thumb} 8:4:0.97:0.4",f"1.6 {thumb} 8:4:0.97:0.6"],"2:0:0 2:0:0"),
    ("a scroll cancels after a pause",["1 "+thumb,f"1.6 {thumb} 8:4:0.97:0.4","1.7 7:4:0.5:0.13 8:4:0.97:0.43"],"1:7:4 0:0:0 1:8:4 2:0:0"),
    ("a finger that moved never counts as resting",["1 "+thumb,"1.1 7:4:0.5:0.3","1.8 7:4:0.5:0.3","1.9 7:4:0.5:0.3 8:4:0.97:0.4"],"1:7:4 1:7:4 1:7:4 2:0:0"),
    ("a quick second finger cancels",["1 "+thumb,f"1.2 {thumb} 8:4:0.97:0.4"],"1:7:4 2:0:0"),
    ("three fingers cancel",["1 "+thumb,f"1.6 {thumb} 8:4:0.9:0.4 9:4:0.97:0.4"],"1:7:4 3:0:0"),
    ("a hovering finger is ignored",["1 8:4:0.97:0.4 9:2:0.5:0.5","1.1 9:1:0.5:0.5 8:4:0.97:0.5","1.2 9:2:0.5:0.5 8:5:0.97:0.5"],"1:8:4 1:8:4 1:8:5"),
    ("an unknown layout is never read",["1! 8:4:0.97:0.4 9:2:0.5:0.5"],"2:0:0"),
]:
    p = subprocess.run([sys.argv[1],"--fingers",*steps],capture_output=True,timeout=5)
    rows = [line.split() for line in p.stdout.decode().splitlines()]
    if p.returncode or " ".join(f"{r[3]}:{r[4]}:{r[5]}" for r in rows) != expected:
        sys.exit(f"Unexpected contacts when {name}: {p!r}")
print("PASS resting and hovering fingers are ignored, moving ones still cancel")
for mode,device,status,seconds,checks in [
    ("--speed","device-lost",9,3,4),
    ("--speed","device-start",7,0,1),
    ("--speed","device-stop-error",7,3,4),
    ("--speed","device-last",9,615,616),
    ("--speed","device-idle",0,615,616),
    ("--observe","device-lost",9,3,4),
    ("--speed","control-stop",0,3,3),
    ("--speed","control-eintr",0,615,616),
    ("--speed","control-error",7,3,3),
]:
    read,write = os.pipe()
    try:
        p = subprocess.run([sys.argv[1],mode,device],stdin=read,capture_output=True,timeout=5)
    finally:
        os.close(read)
        os.close(write)
    expected = b"" if device == "device-start" else b"READY\n"
    if (p.returncode != status or p.stdout != expected or
            list(map(int,p.stderr.split())) != [seconds,1,1,checks]):
        sys.exit(f"Unexpected {device} result {mode} {p.returncode} {p.stdout!r} {p.stderr!r}")
print("PASS device loss, failed start/teardown, boundary loss, idle input and control pipe faults")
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
