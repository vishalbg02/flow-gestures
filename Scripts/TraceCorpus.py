"""Normalize public fixtures for ReplayCorpus.swift. No hardware or local settings access."""
import csv
import datetime
import hashlib
import io
import itertools
import json
import pathlib
import subprocess
import sys
import tarfile
from concurrent.futures import ThreadPoolExecutor

CACHE = pathlib.Path(".build/TraceSearch")
MANIFEST = pathlib.Path(__file__).with_name("TraceSources.tsv")
PHASE = {"hovering":1,"starting":2,"making":3,"touching":4,
         "breaking":5,"lingering":6,"leaving":7}


def source(row):
    kind, repo, commit, path, expected = row
    if kind == "chromium":
        url = f"https://chromium.googlesource.com/{repo}/+archive/{commit}/{path}"
        file = CACHE / "archive.tar.gz"
    else:
        url = f"https://raw.githubusercontent.com/{repo}/{commit}/{path}".replace(" ", "%20")
        file = CACHE / "data" / repo.replace("/", "@") / pathlib.Path(path).name
    if not file.is_file():
        body = subprocess.check_output(["curl","-fsSL","--max-time","60","--retry","2",url])
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_bytes(body)
    body = file.read_bytes()
    if kind == "chromium":
        # Gitiles may regenerate the gzip header. Hash member names and raw log bytes.
        sha = hashlib.sha256()
        with tarfile.open(file) as archive:
            for m in sorted(archive, key=lambda item:item.name):
                if m.isfile() and m.name.endswith(".log"):
                    sha.update(m.name.encode()+b"\0"+hashlib.sha256(archive.extractfile(m).read()).digest())
        actual = sha.hexdigest()
    else:
        actual = hashlib.sha256(body).hexdigest()
    if expected != actual:
        raise ValueError("Fixture hash mismatch: "+url)
    return kind,repo,file


def chrome(body):
    # Linux type-B MT: axes persist per slot until overwritten. No interpolation.
    axes, slots, buttons = {}, {}, set()
    selected = 0
    for line in body.splitlines():
        if line.startswith(b"A: "):
            code, lo, hi = line.split()[1:4]
            axes[int(code,16)] = (int(lo),int(hi))
        if line.startswith(b"# absinfo: "):
            code, lo, hi = map(int,line.split()[2:5])
            axes[code] = (lo,hi)
        if not line.startswith(b"E: "):
            continue
        if not {47,53,54,57} <= axes.keys():
            return
        _, t, kind, code, value = line.split()[:5]
        value = int(value)
        if kind == b"0003":
            if code == b"002f":
                selected = value
            elif code in (b"0035",b"0036",b"0039"):
                slots.setdefault(selected,{})[int(code,16)] = value
        elif kind == b"0001" and b"0110" <= code <= b"0117":
            (buttons.add if value else buttons.discard)(code)
        elif kind == b"0000" and code == b"0003":
            raise ValueError("dropped evdev frames")
        elif kind == b"0000" and code == b"0000":
            points = []
            for slot in slots.values():
                if slot.get(57,-1) < 0:
                    continue
                if 53 not in slot or 54 not in slot:
                    raise ValueError("missing initial position")
                x0,x1 = axes[53]
                y0,y1 = axes[54]
                points.append(dict(id=slot[57], x=(slot[53]-x0)/(x1-x0), y=(y1-slot[54])/(y1-y0)))
            yield float(t), points, bool(buttons)


def frames(kind, file):
    text = file.read_text()
    if kind == "sidl":
        rows = csv.DictReader(io.StringIO(text))
        for (t, _), group in itertools.groupby(rows,lambda r:(r["time"],r["device"])):
            yield float(t), [r for r in group if r["id"]], False
    elif kind == "retouch":
        for r in map(json.loads,text.splitlines()):
            if "c" in r:
                yield r["t"], [dict(c,state=c["st"]) for c in r["c"]], False
    elif kind == "fire":
        for r in map(json.loads,text.splitlines()):
            if "points" in r:
                t = datetime.datetime.fromisoformat(r["timestamp"].replace("Z","+00:00"))
                yield t.timestamp(),[dict(id=c["id"],x=c["position"][0],y=c["position"][1]) for c in r["points"]],False
    elif file.suffix == ".jsonl":
        for r in map(json.loads, text.splitlines()):
            if kind == "slidesense":
                yield r["t"], r["contacts"], r["button"]
            elif "touches" in r:
                yield r.get("t",r.get("at",r.get("timestamp"))), r["touches"], r.get("pressed",False)
    else:
        data = json.loads(text)
        for r in (data if isinstance(data,list) else data["frames"]):
            if kind == "swipekey":
                yield r[0], [dict(id=c[0],state=c[1],x=c[2],y=c[3]) for c in r[1]], False
            else:
                t = r.get("timestamp",r.get("time",r.get("t",r.get("device_timestamp"))))
                yield t, r.get("contacts",r.get("touches",[])), r.get("sampledButtonDown",False)


def emit(name, rows):
    lines = []
    ids = {}
    for t, contacts, button in rows:
        # AppKit ended contacts are no longer active. Keep raw MT phases, including
        # approaching frames, for FLOW's own parser. Preserve all multi-contact counts.
        active = [c for c in contacts if c.get("phase") not in ("ended","cancelled","canceled")]
        n = len(active)
        x = y = finger = phase = 0
        if n == 1:
            c = active[0]
            p = c.get("position",c.get("normalizedPosition",c))
            x,y = float(p["x"]),float(p["y"])
            key = c.get("id",c.get("identifier",c.get("identity")))
            if key is None:
                raise ValueError(name+" missing contact identity")
            finger = ids.setdefault(key,len(ids)+1)
            state = c.get("state",c.get("phase",4))
            phase = PHASE.get(state,4) if isinstance(state,str) and not state.isnumeric() else int(state)
        lines.append(f"{float(t)} {n} {finger} {phase} {x} {y} {int(button)}")
    if not lines:
        return False
    print("@"+name, *lines, ".", sep="\n")
    return True


def main():
    with MANIFEST.open() as stream:
        entries = list(csv.reader(stream, delimiter="\t"))[1:]
    with ThreadPoolExecutor(max_workers=4) as pool:
        files = list(pool.map(source,entries))
        descriptors = {f.stem:f for kind,_,f in files if kind == "evemu" and f.suffix == ".desc"}
        for kind, repo, file in files:
            if kind == "evemu":
                if file.suffix == ".desc":
                    continue
                reason = "no matching device axes"
                names = [s for s in descriptors if file.stem == s or file.stem.startswith(s+".")]
                if names and "Samsung" not in file.stem and "non-MT" not in file.stem:
                    desc = descriptors[max(names,key=len)]
                    data = desc.read_bytes()+b"\n"+file.read_bytes()
                    if b"0003 0039" in data:
                        try:
                            if emit(repo+"/"+file.name,chrome(data)):
                                continue
                        except ValueError as exc:
                            reason = str(exc)
                print(file.name,reason,sep="\t",file=sys.stderr)
                continue
            if kind != "chromium":
                if not emit(repo+"/"+file.name,frames(kind,file)):
                    raise ValueError("Empty "+str(file))
                continue
            seen = set()
            with tarfile.open(file) as archive:
                for m in sorted(archive,key=lambda member:member.name):
                    if not m.isfile() or not m.name.endswith(".log"):
                        continue
                    raw = archive.extractfile(m).read()
                    reason = None
                    if b"mouse" in raw.splitlines()[0].lower() or m.name.startswith("logitech-"):
                        reason = "not a trackpad"
                    elif raw in seen:
                        reason = "duplicate"
                    else:
                        seen.add(raw)
                        try:
                            if not emit(repo+"/"+m.name,chrome(raw)):
                                reason = "missing axes or slots"
                        except ValueError as exc:
                            reason = str(exc)
                    if reason:
                        print(m.name,reason,sep="\t",file=sys.stderr)


if __name__ == "__main__":
    main()
