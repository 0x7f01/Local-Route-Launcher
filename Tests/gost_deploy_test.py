"""Run the VPS deployment script against isolated command and filesystem fixtures."""
import hashlib
import io
import os
from pathlib import Path
import struct
import subprocess
import tarfile
import tempfile
import textwrap

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "Resources/gost-deploy.sh"
TOKEN = "1" * 32
NEXT = "2" * 32
IP_ARGS = ["192.168.50.42", "8443", "192.168.50.24/32", "1080", "ip"]
DOMAIN_ARGS = ["proxy.example.com", "443", "192.168.50.24/32", "0", "domain"]

MOCK = r"""
import hashlib
import os
from pathlib import Path
import shutil
import sys

tool = Path(sys.argv[0]).name
args = sys.argv[1:]
root = Path(os.environ["FIXTURE_ROOT"])
directory = root / "state"
units = root / "units"
ledger = root / "ledger"
active = root / "active"
user = root / "user"
table = root / "table"
with ledger.open("a") as file:
    file.write(tool + " " + " ".join(args) + "\n")
if tool == "id":
    print("0" if len(args) == 1 else "901")
elif tool == "uname":
    print("Linux" if args == ["-s"] else "x86_64")
elif tool == "getconf":
    assert args == ["_NPROCESSORS_ONLN"]
    print("2")
elif tool == "flock":
    pass
elif tool == "getent":
    sys.exit(0 if user.exists() else 2)
elif tool == "useradd":
    user.touch()
elif tool == "userdel":
    user.unlink(missing_ok=True)
elif tool == "groupdel":
    pass
elif tool == "ss":
    if os.getenv("FIXTURE_BUSY_PORT") and ":8443" in args[-1]:
        print("LISTEN")
elif tool == "nft":
    if args[0] == "list":
        sys.exit(0 if table.exists() else 1)
    if args[0] == "delete":
        table.unlink(missing_ok=True)
    if args[0] == "-c" and os.getenv("FIXTURE_FAIL_NFT"):
        sys.exit(1)
elif tool == "sha256sum":
    values = sys.stdin.read() if args[-1].startswith("-") else Path(args[-1]).read_text()
    for line in values.splitlines():
        digest, filename = line.split(maxsplit=1)
        if hashlib.sha256(Path(filename).read_bytes()).hexdigest() != digest:
            sys.exit(1)
elif tool == "systemd-run":
    assert any(arg.startswith("--on-active=") for arg in args)
    assert (directory / "rollback.sh").exists()
elif tool == "systemctl":
    action = args[0]
    if action == "is-active":
        if os.getenv("FIXTURE_STATUS_UNAVAILABLE"):
            sys.exit(1)
        sys.exit(0 if active.exists() else 3)
    if args[-1] == "local-route-gost.service":
        if action in ("restart", "start"):
            assert (directory / "current/gost").exists()
            assert (units / args[-1]).exists()
            active.touch()
            table.touch()
        if action in ("stop", "disable"):
            if os.getenv("FIXTURE_STOP_FAILS"):
                sys.exit(1)
            active.unlink(missing_ok=True)
            table.unlink(missing_ok=True)
elif tool == "curl":
    dest = Path(args[args.index("-o") + 1])
    name = args[-1].rsplit("/", 1)[-1]
    shutil.copyfile(root / name, dest)
    if os.getenv("FIXTURE_BAD_DOWNLOAD") and name.endswith(".tar.gz"):
        dest.write_bytes(b"wrong")
elif tool == "certbot":
    if args[:2] == ["--help", "all"]:
        print("--ip-address")
    else:
        assert args[0] == "certonly"
        assert "--standalone" in args
        if os.getenv("FIXTURE_FAIL_CERT"):
            sys.exit(1)
        if "--ip-address" in args:
            assert args[args.index("--preferred-profile") + 1] == "shortlived"
        path = Path(args[args.index("--config-dir") + 1]) / "live/proxy"
        path.mkdir(parents=True, exist_ok=True)
        for file in ("fullchain.pem", "privkey.pem"):
            (path / file).touch()
elif tool in ("apt-get", "snap"):
    raise AssertionError("unexpected package installation")
else:
    raise AssertionError(tool)
"""


class Fixture:
    def __init__(self, directory):
        self.root = Path(directory)
        self.state = self.root / "state"
        self.units = self.root / "units"
        self.units.mkdir()
        systemd = self.root / "systemd"
        systemd.mkdir()
        os_release = self.root / "os-release"
        os_release.write_text("ID=ubuntu\nVERSION_ID=24.04\n")

        commands = self.root / "commands"
        commands.mkdir()
        executable = commands / "mock"
        executable.write_text("#!/usr/bin/env python3\n" + textwrap.dedent(MOCK).lstrip())
        executable.chmod(0o755)
        for name in ("id", "uname", "getconf", "flock", "getent", "useradd", "userdel", "groupdel", "ss", "nft",
                     "systemd-run", "systemctl", "curl", "certbot", "apt-get", "snap", "sha256sum"):
            (commands / name).symlink_to(executable)

        archive = self.root / "gost_3.3.3_linux_amd64.tar.gz"
        with tarfile.open(archive, "w:gz") as tar:
            binary = b"fixture binary\n"
            member = tarfile.TarInfo("gost")
            member.size = len(binary)
            tar.addfile(member, io.BytesIO(binary))
        checksums = self.root / "checksums.txt"
        checksums.write_text(f"{hashlib.sha256(archive.read_bytes()).hexdigest()}  {archive.name}\n")
        digest = hashlib.sha256(checksums.read_bytes()).hexdigest()
        source = SCRIPT.read_text()
        meminfo = self.root / "meminfo"
        meminfo.write_text("MemTotal:       1650000 kB\nMemFree:         100784 kB\nMemAvailable:    253824 kB\n")
        self.dmi_table = self.root / "DMI"
        self.script = (source.replace("/var/lib/local-route-launcher-gost", str(self.state))
                       .replace("/etc/systemd/system", str(self.units))
                       .replace("/run/systemd/system", str(systemd))
                       .replace("/etc/os-release", str(os_release))
                       .replace("/proc/meminfo", str(meminfo))
                       .replace("/sys/firmware/dmi/tables/DMI", str(self.dmi_table))
                       .replace("a702a17e5fad408cea238db930f2973ca5ffb34bda982425aeb924ae4e12433a", digest)
                       .replace("export PATH=", f"export PATH={commands}:"))
        self.environment = dict(os.environ, FIXTURE_ROOT=str(self.root))

    def run(self, action, token=TOKEN, args=(), expected=0, changes=None, match=None):
        result = subprocess.run(["/bin/bash", "-c", self.script, "--", action, token, *args],
                                env={**self.environment, **(changes or {})}, capture_output=True, text=True, timeout=15)
        assert result.returncode == expected, (action, result.returncode, result.stdout, result.stderr)
        if match:
            assert match in result.stdout, result.stdout
        return result.stdout

    def assert_absent(self):
        assert not self.state.exists(), self.state
        assert not list(self.units.iterdir())
        assert not any((self.root / name).exists() for name in ("active", "user", "table"))


def lifecycle():
    with tempfile.TemporaryDirectory(prefix="lrl-vps-test-") as tmp:
        f = Fixture(tmp)
        f.run("preflight", match="LRL:system:Ubuntu")
        f.run("preflight", match="LRL:machine:amd64:2:1650000:\n")
        f.run("deploy", args=IP_ARGS, match="LRL:verify")
        config = f.state / "current/proxy.yml"
        rules = f.state / "current/rules.nft"
        assert "type: tls" in config.read_text() and "type: socks5" in config.read_text()
        assert "whitelist: true" in config.read_text()
        assert "ct state new" in rules.read_text() and "saddr 192.168.50.24/32" in rules.read_text()
        f.run("status", match="LRL:pending")
        f.run("commit", match="LRL:committed")
        f.run("commit", match="LRL:running")
        f.run("status", changes={"FIXTURE_STATUS_UNAVAILABLE": "1"}, match="LRL:service-unknown")
        assert not (f.state / "pending").exists()
        changed = [*IP_ARGS]
        changed[2] = "192.168.50.16/32"
        f.run("access", token=NEXT, args=changed, match="LRL:running")
        assert changed[2] in config.read_text()
        f.run("rollback", token=NEXT, match="LRL:rolled-back")
        assert IP_ARGS[2] in config.read_text()
        f.run("stop", match="LRL:stopped")
        f.run("start", match="LRL:running")
        f.run("update", token=NEXT, args=IP_ARGS, match="LRL:up-to-date")
        f.run("update", token=NEXT, args=[*IP_ARGS, "3.3.4"], expected=1, match="LRL:error:version-changed")
        (f.state / "current/version").write_text("3.3.10\n")
        f.run("update", token=NEXT, args=[*IP_ARGS, "3.3.3"], expected=1, match="LRL:error:version-changed")
        assert not (f.state / "pending").exists()
        f.run("stop", match="LRL:stopped")
        (f.state / "current/version").write_text("3.3.2\n")
        f.run("update", token=NEXT, args=[*IP_ARGS, "3.3.3"], expected=1,
              changes={"FIXTURE_BAD_DOWNLOAD": "1"}, match="LRL:rolled-back")
        stopped = f.run("status", match="LRL:stopped")
        assert "LRL:version:3.3.2" in stopped
        f.run("update", token=NEXT, args=[*IP_ARGS, "3.3.3"], match="LRL:downloading")
        f.run("commit", token=NEXT, match="LRL:stopped")
        f.run("commit", token=NEXT, match="LRL:version:3.3.3")
        f.run("restart", match="LRL:running")
        f.run("uninstall", changes={"FIXTURE_STOP_FAILS": "1"}, expected=1, match="LRL:error:service")
        assert config.exists()
        assert (f.root / "active").exists()
        f.run("uninstall", match="LRL:removed")
        f.assert_absent()
        f.run("uninstall", match="LRL:removed")
        f.assert_absent()
        ledger = (f.root / "ledger").read_text()
        assert "certbot certonly" in ledger and "--ip-address" in ledger


def memory_capacity():
    def record(dmi_type, handle, payload=b"", strings=b""):
        return struct.pack("<BBH", dmi_type, 4 + len(payload), handle) + payload + strings + b"\0\0"

    def device(handle, array, size, extended=0):
        payload = bytearray(28)
        struct.pack_into("<H", payload, 0, array)
        struct.pack_into("<H", payload, 8, size)
        struct.pack_into("<I", payload, 24, extended)
        return record(17, handle, payload, b"Memory slot")

    with tempfile.TemporaryDirectory(prefix="lrl-vps-memory-test-") as tmp:
        f = Fixture(tmp)
        system = record(16, 0x1000, b"\x03\x03" + bytes(9))
        video = record(16, 0x1001, b"\x03\x04" + bytes(9))
        end = record(127, 0x7f00)
        unused = device(0x1101, 0x1000, 0)
        video_device = device(0x1102, 0x1001, 4096)
        f.dmi_table.write_bytes(system + video + device(0x1100, 0x1000, 2048) + unused + video_device + end)
        f.run("preflight", match="LRL:machine:amd64:2:1650000:2097152\n")
        f.dmi_table.write_bytes(system + device(0x1100, 0x1000, 32767, 32768) + unused + end)
        f.run("preflight", match="LRL:machine:amd64:2:1650000:33554432\n")
        f.dmi_table.write_bytes(system + device(0x1100, 0x1000, 2048) + device(0x1101, 0x1000, 65535) + end)
        f.run("preflight", match="LRL:machine:amd64:2:1650000:\n")


def failure_cases():
    for variable, event in (("FIXTURE_FAIL_CERT", "certificate"), ("FIXTURE_BAD_DOWNLOAD", "download"), ("FIXTURE_FAIL_NFT", "firewall")):
        with tempfile.TemporaryDirectory(prefix="lrl-vps-test-") as tmp:
            f = Fixture(tmp)
            f.run("deploy", args=DOMAIN_ARGS, changes={variable: "1"}, expected=1, match=f"LRL:error:{event}")
            f.assert_absent()
    with tempfile.TemporaryDirectory(prefix="lrl-vps-test-") as tmp:
        f = Fixture(tmp)
        existing = f.units / "local-route-gost.service"
        existing.write_text("unrelated service\n")
        f.run("deploy", args=IP_ARGS, expected=1, match="LRL:error:ownership")
        assert existing.read_text() == "unrelated service\n"
        assert not f.state.exists()
        existing.unlink()
        f.run("deploy", args=IP_ARGS, changes={"FIXTURE_BUSY_PORT": "1"}, expected=1, match="LRL:error:port")
        assert not (f.state / "pending").exists()
        f.run("deploy", args=DOMAIN_ARGS, match="LRL:verify")
        assert "type: socks5" not in (f.state / "current/proxy.yml").read_text()
        f.run("rollback", match="LRL:rolled-back")
        f.assert_absent()


if __name__ == "__main__":
    lifecycle()
    failure_cases()
    memory_capacity()
    print("PASS: GOST deployment, maintenance and firmware memory inventory against isolated OS fixtures")
