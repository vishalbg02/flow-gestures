"""Use one local-only signing identity for the P0 bundle. Never install a trust root."""
import os, pathlib, secrets, shlex, subprocess, sys, tempfile

os.umask(0o077)
home = pathlib.Path.home() / "Library/Application Support/FLOW Trackpad Lab/Signing"
kc = home / "Lab.keychain-db"
secret = home / "unlock"
name = "FLOW Trackpad Lab Local Development"

def run(*args):
    result = subprocess.run(args, stdout=subprocess.PIPE, text=True)
    if result.returncode:
        raise SystemExit(f"{args[0]} {args[1]} failed")
    return result.stdout.strip()

def search():
    return shlex.split(run("/usr/bin/security", "list-keychains", "-d", "user"))

if not home.exists():
    home.mkdir(mode=0o700, parents=True)
    password = secrets.token_hex(32)
    secret.write_text(password)
    before = search()
    try:
        run("/usr/bin/security", "create-keychain", "-p", password, kc)
    finally:
        # Remove only the new lab keychain from the search list if creation added it.
        current = search()
        if str(kc) in current and str(kc) not in before:
            run("/usr/bin/security", "list-keychains", "-d", "user", "-s",
                *(p for p in current if p != str(kc)))
    with tempfile.TemporaryDirectory(dir=home) as tmp:
        key, cert, p12 = [pathlib.Path(tmp) / n for n in ("key","cert","identity.p12")]
        run("openssl","req","-new","-x509","-newkey","rsa:3072","-nodes","-sha256",
            "-days","1095","-subj","/CN="+name,"-keyout",key,"-out",cert,
            "-addext","basicConstraints=critical,CA:FALSE",
            "-addext","keyUsage=critical,digitalSignature","-addext","extendedKeyUsage=critical,codeSigning")
        run("openssl","pkcs12","-export","-legacy","-inkey",key,"-in",cert,
            "-out",p12,"-passout","pass:"+password)
        run("/usr/bin/security","import",p12,"-k",kc,"-x","-P",password,"-T","/usr/bin/codesign")
        run("/usr/bin/security","set-key-partition-list","-S","apple-tool:","-s","-k",password,kc)
if not (kc.is_file() and secret.is_file()) or home.stat().st_mode & 0o077:
    sys.exit("Local identity missing or unsafe directory permissions. Refusing ad hoc fallback.")
run("/usr/bin/security","unlock-keychain","-p",secret.read_text(),kc)
try:
    for obj in sys.argv[1:]:
        run("/usr/bin/codesign","--force","--timestamp=none","--keychain",kc,"--sign",name,obj)
        run("/usr/bin/codesign","--verify","--strict",obj)
finally:
    run("/usr/bin/security","lock-keychain",kc)
