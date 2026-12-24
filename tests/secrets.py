#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Looks for passwords where they must never be. It types in the real window, in an X server and a D-Bus of its own,
with a sample vault, and then searches in what the program printed, said on D-Bus, wrote and shows to assistive tools.
usage: secrets.py path/to/vitro-keepass"""
import ctypes, os, re, shutil, signal, subprocess, sys, tempfile, time
from pathlib import Path

app = os.path.abspath(sys.argv[1])
missing = [tool for tool in ("Xvfb", "dbus-daemon", "dbus-monitor", "gdbus", "xprop", "keepassxc-cli") if not shutil.which(tool)]
if missing:
    print("skipped, without", *missing)
    sys.exit(77)

MASTER, PASSWORD, NOTE, FIELD = "masterxq", "Canary-pw-7731", "Canary-note-7732", "Canary-field-7733"
work = Path(tempfile.mkdtemp(prefix="vitro-keepass-"))
started, failures = [], 0


def check(name, ok, detail=""):
    global failures
    failures += not ok
    print("ok  " if ok else "FAIL", name, "" if ok else detail)


def start(*command, **more):
    started.append(subprocess.Popen(command, env=env, start_new_session=True, **more))
    return started[-1]


def ask(method, *arguments):
    out = subprocess.run(["gdbus", "call", "--session", "-d", ID, "-o", "/Vault", "-m", f"{ID}.{method}", *arguments], env=env, capture_output=True, text=True, timeout=10)
    return out.stdout + out.stderr


def until(what, seconds=15):
    end = time.time() + seconds
    while time.time() < end:
        if what():
            return True
        time.sleep(0.1)
    return False


class Keys:
    """Types with XTest, for the X server of this test"""

    def __init__(self, display):
        self.x, self.t = ctypes.CDLL("libX11.so.6"), ctypes.CDLL("libXtst.so.6")
        self.x.XOpenDisplay.restype = ctypes.c_void_p
        self.x.XStringToKeysym.restype = ctypes.c_ulong
        self.x.XKeysymToKeycode.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
        self.t.XTestFakeKeyEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_int, ctypes.c_ulong]
        self.x.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
        self.d = self.x.XOpenDisplay(display.encode())

    def press(self, *names):
        codes = [self.x.XKeysymToKeycode(self.d, self.x.XStringToKeysym(name.encode())) for name in names]
        for code, down in [(c, 1) for c in codes] + [(c, 0) for c in reversed(codes)]:
            self.t.XTestFakeKeyEvent(self.d, code, down, 0)
            self.x.XSync(self.d, 0)
            time.sleep(0.02)


def spoken(node, depth=0):
    """Every text that a screen reader gets from the window"""
    from gi.repository import Atspi
    out = []
    try:
        out += [node.get_name() or "", node.get_description() or ""]
        text = node.get_text_iface()
        if text:
            out.append(Atspi.Text.get_text(text, 0, -1))
        for i in range(node.get_child_count()):
            out += spoken(node.get_child_at_index(i), depth + 1)
    except Exception:
        pass
    return out


ID = "io.github.jvwaldrich0.VitroKeepass"
env = {k: v for k, v in os.environ.items() if not k.startswith(("XDG_", "WAYLAND", "DBUS_", "QT_", "KDE", "SESSION"))}
env |= {"HOME": str(work), "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8", "LANGUAGE": "en", "QT_QPA_PLATFORM": "xcb", "QT_FORCE_STDERR_LOGGING": "1", "QT_LINUX_ACCESSIBILITY_ALWAYS_ON": "1", "DBUS_SYSTEM_BUS_ADDRESS": "disabled:"}
for name in ("CONFIG", "DATA", "CACHE", "STATE"):
    env[f"XDG_{name}_HOME"] = str(work / name.lower())
env["XDG_RUNTIME_DIR"] = str(work / "run")
(work / "run").mkdir(mode=0o700)
(work / "config/vitro-keepass").mkdir(parents=True)
(work / "config/vitro-keepass/vitro-keepass.conf").write_text("[General]\nisland=true\nclipSeconds=5\n")
try:
    entry = "".join(f"<String><Key>{k}</Key><Value>{v}</Value></String>" for k, v in {"Title": "Sample", "UserName": "ana", "Password": PASSWORD, "Notes": NOTE}.items())
    entry += f'<String><Key>PIN</Key><Value ProtectInMemory="True">{FIELD}</Value></String>'
    xml, vault = work / "in.xml", work / "sample.kdbx"
    xml.write_text(f"<KeePassFile><Meta/><Root><Group><UUID>AAAAAAAAAAAAAAAAAAAAAQ==</UUID><Name>Root</Name><Entry><UUID>AAAAAAAAAAAAAAAAAAAAAg==</UUID>{entry}</Entry></Group></Root></KeePassFile>")
    subprocess.run(["keepassxc-cli", "import", "-q", "-p", "-t", "100", xml, vault], env=env, input=f"{MASTER}\n{MASTER}\n", text=True, check=True, capture_output=True)
    xml.unlink()

    read, write = os.pipe()
    start("Xvfb", "-displayfd", str(write), "-screen", "0", "1200x800x24", stderr=subprocess.DEVNULL, pass_fds=[write])
    env["DISPLAY"] = ":" + os.read(read, 16).decode().strip()
    env["DBUS_SESSION_BUS_ADDRESS"] = start("dbus-daemon", "--session", "--nofork", "--print-address", stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout.readline().decode().strip()
    bus, said = open(work / "bus.log", "wb"), open(work / "said.log", "wb")
    start("dbus-monitor", "--session", stdout=bus)
    time.sleep(0.3)
    registry = next((p for p in ("/usr/lib/at-spi2-registryd", "/usr/libexec/at-spi2-registryd", "/usr/lib/at-spi2-core/at-spi2-registryd") if os.path.exists(p)), None)
    if registry:
        start(registry, stderr=subprocess.DEVNULL)
        time.sleep(0.7)
    window = start(app, "-qmljsdebugger=port:39173,block", str(vault), stdout=said, stderr=said)
    check("it starts, and a QML debugger can't stop it", until(lambda: "allowed" in ask("State")), (work / "said.log").read_text())
    check("no debugger listens", "has not been enabled" in (work / "said.log").read_text(), (work / "said.log").read_text())

    proc = Path(f"/proc/{window.pid}")
    check("no memory goes to a file in a crash", re.search(r"Max core file size\s+0\s+0", subprocess.run(["cat", proc / "limits"], capture_output=True, text=True).stdout) or os.stat(proc).st_uid == 0)
    try:
        open(proc / "mem", "rb").close()
        check("other programs can't read its memory", os.geteuid() == 0)
    except PermissionError:
        check("other programs can't read its memory", True)

    keys = Keys(env["DISPLAY"])
    time.sleep(1)
    for letter in MASTER:
        keys.press(letter)
    keys.press("Return")
    check("the vault opens", until(lambda: "'open': <true>" in ask("State")), ask("State"))
    time.sleep(1)
    identity = "00000000-0000-0000-0000-000000000002"
    found = ask("Search", "sample")
    check("the island finds the entry", identity in found, found)
    check("the island can have it copied", "true" in ask("Copy", identity, "password"))
    time.sleep(0.5)
    check("it says until when", re.search(r"'left': <[1-5]>", ask("State")), ask("State"))
    keys.press("Return")  # the details
    time.sleep(0.6)
    keys.press("Control_L", "c")
    time.sleep(0.4)

    try:
        import gi
        if not registry:
            raise ImportError
        gi.require_version("Atspi", "2.0")
        os.environ.update({k: env[k] for k in ("DISPLAY", "DBUS_SESSION_BUS_ADDRESS", "XDG_RUNTIME_DIR")})
        os.environ.pop("AT_SPI_BUS_ADDRESS", None)
        from gi.repository import Atspi
        Atspi.init()
        read_out = lambda: "\n".join(t for i in range(Atspi.get_desktop(0).get_child_count()) for t in spoken(Atspi.get_desktop(0).get_child_at_index(i)))
        until(lambda: "Sample" in read_out(), 5)
        texts = read_out()
        check("a screen reader gets the names", "Sample" in texts, texts[:400])
        check("and no hidden secret", not any(s in texts for s in (PASSWORD, FIELD)))
        keys.press("Control_L", "e")  # the editor has the password behind its dots
        time.sleep(0.8)
        texts = read_out()
        check("not from the editor either", "Username" in texts and not any(s in texts for s in (PASSWORD, FIELD)), texts[:400])
        keys.press("Escape")
    except (ImportError, ValueError):
        print("     without AT-SPI and its Python bindings, the accessibility isn't checked")

    titles = subprocess.run(["xprop", "-root", "_NET_CLIENT_LIST"], env=env, capture_output=True, text=True).stdout
    tree = subprocess.run("xwininfo -root -tree" if shutil.which("xwininfo") else "true", shell=True, env=env, capture_output=True, text=True).stdout
    check("the title doesn't name the vault nor the entry", "sample" not in (tree + titles).lower().replace(ID.lower(), ""), tree)
    check("the clipboard is cleared, and it is said", until(lambda: (bus.flush() or "member=Cleared" in (work / "bus.log").read_text(errors="replace")), 10))
    ask("Lock")
    check("it locks", until(lambda: "'open': <false>" in ask("State")), ask("State"))
    check("and then answers nothing", identity not in ask("Search", "sample") and "false" in ask("Copy", identity, "password"))

    window.send_signal(signal.SIGTERM)
    window.wait(10)
    time.sleep(0.3)
    traffic = (work / "bus.log").read_text(errors="replace")
    check("the traffic was recorded", "member=Search" in traffic and "Sample" in traffic)
    for place, text in (("D-Bus", traffic), ("what it prints", (work / "said.log").read_text(errors="replace"))):
        check(f"no secret in {place}", not any(s in text for s in (MASTER, PASSWORD, NOTE, FIELD)))
    check("no name in what it prints", "Sample" not in (work / "said.log").read_text(errors="replace"))
    secrets = [s.encode(code) for s in (MASTER, PASSWORD, NOTE, FIELD) for code in ("utf-8", "utf-16-le")]
    leaks = [str(p) for p in work.rglob("*") if p.is_file() and any(s in p.read_bytes() for s in secrets)]
    check("no secret in any file", not leaks, " ".join(leaks))
finally:
    for process in reversed(started):
        try:
            os.killpg(process.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        process.wait(5)
    shutil.rmtree(work, ignore_errors=True)
sys.exit(1 if failures else 0)
