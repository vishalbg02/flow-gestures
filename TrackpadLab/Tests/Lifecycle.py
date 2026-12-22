"""Read no contacts. Exercise helper startup, shutdown and loss of its parent."""
import pathlib
import subprocess
import selectors
import time

source = pathlib.Path(__file__).resolve().parents[1] / ".build/FLOW Trackpad Lab.app/Contents/Helpers/ContactSource"
for case in ("stop", "parent-eof", "restart"):
    with subprocess.Popen([str(source), "--stream"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL, bufsize=0) as child:
        try:
            with selectors.DefaultSelector() as selector:
                selector.register(child.stdout, selectors.EVENT_READ)
                assert selector.select(timeout=3), "No startup response"
                assert child.stdout.readline() == b"READY\n", "Helper did not start"
            start = time.monotonic()
            if case == "parent-eof":
                child.stdin.close()
            else:
                child.stdin.write(b"X")
            assert child.wait(timeout=1) == 0, "Unclean shutdown"
            print("PASS", case, "exit observed after", round(1000*(time.monotonic()-start)), "ms")
        finally:
            if child.poll() is None:
                child.terminate()
