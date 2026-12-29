"""Run StuddyBuddyKit against a local HTTPS API, a fresh PostgreSQL 16 cluster and a test mailbox."""

import contextlib
import email
import os
import re
import secrets
import shutil
import socket
import socketserver
import ssl
import subprocess
import tempfile
import threading
import time
import urllib.request
from email import policy
from pathlib import Path

PACKAGE = Path(__file__).resolve().parent
API = PACKAGE.parents[1] / "src/backend/bin/Release/net10.0/StuddyBuddy.Api.dll"
LOCAL = "127.0.0.1"


def run(*args, **options):
    return subprocess.run(args, check=True, **options)


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def brew_bin(formula):
    if not shutil.which("brew"):
        raise SystemExit(f"Install {formula} or add its binaries to PATH.")
    return Path(output("brew", "--prefix", formula)) / "bin"


def postgres_bin():
    if os.getenv("PGBIN"):
        directory = Path(os.environ["PGBIN"]).expanduser().resolve()
    elif shutil.which("pg_config") and output("pg_config", "--version").startswith("PostgreSQL 16."):
        directory = Path(output("pg_config", "--bindir"))
    else:
        directory = brew_bin("postgresql@16")
    if not all((directory / tool).is_file() for tool in ("postgres", "initdb", "pg_ctl", "psql")):
        raise SystemExit("Set PGBIN to the PostgreSQL 16 bin directory.")
    if not output(directory / "postgres", "--version").startswith("postgres (PostgreSQL) 16."):
        raise SystemExit("This test requires PostgreSQL 16. Check PGBIN.")
    return directory


def prepare_tls(tmp):
    binary = shutil.which("openssl")
    if not binary or not output(binary, "version").startswith("OpenSSL 3."):
        binary = brew_bin("openssl@3") / "openssl"

    def openssl(*args):
        process = subprocess.run([binary, *args], cwd=tmp, capture_output=True)
        if process.returncode:
            raise RuntimeError(f"OpenSSL failed to create the temporary certificate ({args[0]}).")

    openssl("req", "-x509", "-newkey", "rsa:2048", "-noenc", "-keyout", "ca.key", "-out", "ca.pem",
            "-subj", "/CN=BuddySmoke temporary CA", "-days", "1",
            "-addext", "basicConstraints=critical,CA:TRUE", "-addext", "keyUsage=critical,keyCertSign,cRLSign")
    openssl("x509", "-in", "ca.pem", "-outform", "der", "-out", "ca.der")
    openssl("req", "-newkey", "rsa:2048", "-noenc", "-keyout", "app.key",
            "-out", "app.csr", "-subj", f"/CN={LOCAL}")
    (tmp / "tls.conf").write_text(
        f"basicConstraints=critical,CA:FALSE\nsubjectAltName=IP:{LOCAL}\n"
        "extendedKeyUsage=serverAuth\nkeyUsage=critical,digitalSignature,keyEncipherment\n"
    )
    openssl("x509", "-req", "-in", "app.csr", "-CA", "ca.pem", "-CAkey", "ca.key",
            "-CAcreateserial", "-out", "app.pem", "-days", "1", "-extfile", "tls.conf")
    (tmp / "ca.key").unlink()


@contextlib.contextmanager
def database(tmp, pg):
    data = tmp / "pgdata"
    run(pg / "initdb", "-D", data, "-U", "smoke", "--locale=C", "-E", "UTF8",
        "--auth-local=trust", "--auth-host=reject", stdout=subprocess.DEVNULL)
    # Unique private Unix socket directory. The server never binds a TCP port.
    run(pg / "pg_ctl", "-D", data, "-o", f"-k {tmp} -c listen_addresses='' -p 54222",
        "-l", tmp / "postgres.log", "start", stdout=subprocess.DEVNULL)
    try:
        yield f"Host={tmp};Port=54222;Database=postgres;Username=smoke"
    finally:
        run(pg / "pg_ctl", "-D", data, "-m", "fast", "stop", stdout=subprocess.DEVNULL)


class MailReceiver(socketserver.StreamRequestHandler):
    def handle(self):
        self.connection.settimeout(12)
        self.wfile.write(b"220 localhost SMTP\r\n")
        while line := self.rfile.readline():
            if line.lower().startswith(b"data"):
                self.wfile.write(b"354 Send message\r\n")
                body = bytearray()
                while (chunk := self.rfile.readline()) not in (b".\r\n", b""):
                    body.extend(chunk)
                    if len(body) > 65536:
                        return
                message = email.message_from_bytes(body, policy=policy.default)
                address = str(message["To"])
                if address not in ("alice@studdy.invalid", "bob@studdy.invalid"):
                    return
                kind = "recovery" if "Восстановление" in str(message["Subject"]) else "verification"
                key = address.split("@")[0] + "-" + kind
                code = re.search(r"\b[0-9]{6}\b", message.get_content())
                if not code or key in self.server.deliveries:
                    return
                self.server.deliveries[key] = code.group()
                os.write(self.server.sender, f"{key} {code.group()}\n".encode())
            if line.lower().startswith(b"quit"):
                self.wfile.write(b"221 Bye\r\n")
                return
            self.wfile.write(b"250 OK\r\n")


@contextlib.contextmanager
def mailbox():
    with socketserver.ThreadingTCPServer((LOCAL, 0), MailReceiver) as smtp:
        smtp.daemon_threads = True
        smtp.deliveries = {}
        reader, smtp.sender = os.pipe()
        threading.Thread(target=smtp.serve_forever, daemon=True).start()
        try:
            yield smtp.server_address[1], reader, smtp.deliveries
        finally:
            smtp.shutdown()
            os.close(smtp.sender)
            os.close(reader)


def wait_for_api(process, url, tmp):
    trust = ssl.create_default_context(cafile=str(tmp / "ca.pem"))
    http = urllib.request.build_opener(urllib.request.ProxyHandler({}), urllib.request.HTTPSHandler(context=trust))
    for _ in range(75):
        if process.poll() is not None:
            raise RuntimeError("The Release API exited during startup.")
        try:
            with http.open(url + "/health/ready", timeout=2) as response:
                if response.status == 200:
                    return
        except OSError:
            time.sleep(0.2)
    raise RuntimeError("Timed out waiting for HTTPS /health/ready.")


def exercise(tmp, executable, connection, port, reader):
    with socket.socket() as test:
        test.bind((LOCAL, 0))
        url = f"https://{LOCAL}:{test.getsockname()[1]}"
    # Do not inherit a developer's deployment endpoints, SMTP credentials or application secrets.
    env = {key: value for key, value in os.environ.items()
           if key.upper() in ("HOME", "PATH", "DOTNET_ROOT", "LANG", "TMPDIR")}
    env.update({
        "ASPNETCORE_ENVIRONMENT": "Development",
        "ConnectionStrings__StuddyBuddy": connection,
        "Storage__Root": str(tmp / "storage"),
        "Jwt__Key": secrets.token_hex(32),
        "Smtp__Host": LOCAL,
        "Smtp__Port": str(port),
        "Smtp__From": "no-reply@studdy.invalid",
        "Kestrel__Certificates__Default__Path": str(tmp / "app.pem"),
        "Kestrel__Certificates__Default__KeyPath": str(tmp / "app.key"),
    })
    (tmp / "storage").mkdir()
    run("dotnet", API, "--migrate", cwd=API.parent, env=env, stdout=subprocess.DEVNULL)
    with tempfile.TemporaryFile() as logs:
        server = subprocess.Popen(["dotnet", API, "--urls", url], cwd=API.parent, env=env,
                                  stdout=logs, stderr=subprocess.STDOUT)
        try:
            wait_for_api(server, url, tmp)
            run(executable, url, tmp / "ca.der", stdin=reader, timeout=100)
        finally:
            server.terminate()
            try:
                server.wait(timeout=10)
            except subprocess.TimeoutExpired:
                server.kill()
                server.wait()
        logs.seek(0)
        return logs.read().decode(errors="replace")


def verify(tmp, pg, deliveries, logs):
    if set(deliveries) != {"alice-recovery", "alice-verification", "bob-verification"}:
        raise RuntimeError("Expected two confirmations and one password recovery email.")
    if "POST /api/v1/auth/login 400 " not in logs or "GET /api/v1/files/{id} 404 " not in logs:
        raise RuntimeError("Expected 400 for the old password and 404 for a private certificate.")
    if re.search(r" 5[0-9]{2} trace=", logs):
        raise RuntimeError("Unexpected server error in the audit log.")
    private = ["@studdy.invalid", "alice_student", "bob_student", *deliveries.values()]
    # Ignore digits inside timestamps or trace IDs when checking for a leaked six-digit code.
    audit = "\n".join(line.partition(" ")[2].split(" trace=")[0] for line in logs.splitlines())
    if any(value in audit for value in private):
        raise RuntimeError("The audit log contains private data.")
    tables = ["Accounts", "Profiles", "SearchRequests", "Matches", "Chats", "LoginSessions"]
    query = "SELECT " + ",".join(f'(SELECT count(*) FROM "{table}")' for table in tables)
    counts = output(pg / "psql", "-X", "-U", "smoke", "-h", tmp, "-p", "54222", "-d", "postgres", "-Atqc", query)
    if counts != "2|2|2|1|1|0":
        raise RuntimeError(f"Wrong row counts for {tables}: {counts}")
    print("PASS 3 SMTP deliveries, 2 profiles and requests, 1 pair, 1 chat, 0 active sessions")


if __name__ == "__main__":
    if not API.is_file():
        raise SystemExit("Build the API first with dotnet build src/backend -c Release")
    pg = postgres_bin()
    # Keep socket paths short even on macOS, where the normal temporary path can exceed the Unix socket limit.
    with tempfile.TemporaryDirectory(dir="/tmp", prefix="buddy-smoke-") as directory:
        tmp = Path(directory).resolve()
        build = ["swift", "build", "--package-path", PACKAGE, "--scratch-path", tmp / "build"]
        run(*build)
        executable = Path(output(*build, "--show-bin-path")) / "BuddySmoke"
        prepare_tls(tmp)
        with database(tmp, pg) as connection, mailbox() as (port, reader, deliveries):
            logs = exercise(tmp, executable, connection, port, reader)
            verify(tmp, pg, deliveries, logs)
