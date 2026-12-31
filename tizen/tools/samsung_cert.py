#!/usr/bin/env python3
"""Create a Samsung TV author + distributor certificate without Tizen Studio's GUI.

Same flow as Samsung's Certificate Extension (2.0.75), which this mirrors:
  1. Sign in to a Samsung account in a browser on this Mac. Samsung redirects the result to
     http://localhost:4794/signin/callback, where this script is listening.
  2. Generate an RSA key and CSR for the author and for the distributor (the distributor CSR carries the TV's DUID).
  3. POST each CSR to Samsung's VD CA (svdca.samsungqbe.com) and save the signed certificates.
  4. Bundle each certificate with Samsung's CA into a .p12 and write a Tizen signing profile (profiles.xml).

Needs only the system `openssl` and Python's standard library. Nothing is sent anywhere but Samsung.

  samsung_cert.py --duid <TV DUID> [--out ~/SamsungCertificate/WatchTonight]
"""
import argparse
import getpass
import json
import os
import secrets
import subprocess
import sys
import threading
import urllib.parse
import urllib.request
import uuid
from http.server import BaseHTTPRequestHandler, HTTPServer

LOGIN_URL = ("https://account.samsung.com/mobile/account/check.do?serviceID=v285zxnl3h&actionID=StartOAuth2"
             "&accessToken=Y&redirect_uri=http://localhost:4794/signin/callback")
AUTHOR_URL = "https://svdca.samsungqbe.com/apis/v3/authors"
DISTRIBUTOR_URL = "https://svdca.samsungqbe.com/apis/v3/distributors"
CA_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "samsung-ca")


def wait_for_sign_in(timeout=900):
    """Serves the redirect target and returns the account info Samsung posts to it."""
    result = {}
    done = threading.Event()

    class Handler(BaseHTTPRequestHandler):
        def _finish(self, raw):
            fields = urllib.parse.parse_qs(raw)
            code = fields.get("code", [""])[0]
            try:
                result.update(json.loads(code))
            except ValueError:
                result["raw"] = raw
            body = b"<html><body style='font:20px sans-serif;text-align:center;padding-top:20%'>Signed in. You can close this tab.</body></html>"
            self.send_response(200)
            self.send_header("Content-Type", "text/html")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            done.set()

        def do_POST(self):
            length = int(self.headers.get("Content-Length") or 0)
            self._finish(self.rfile.read(length).decode("utf-8", "replace"))

        def do_GET(self):
            query = urllib.parse.urlparse(self.path).query
            if "code" in query:
                self._finish(query)
            else:
                self.send_response(204)
                self.end_headers()

        def log_message(self, *_):
            pass

    server = HTTPServer(("127.0.0.1", 4794), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    print("Sign in here:\n  " + LOGIN_URL, flush=True)
    if not done.wait(timeout):
        server.shutdown()
        sys.exit("Timed out waiting for the Samsung sign-in.")
    server.shutdown()
    return result


def run(*args, stdin=None):
    subprocess.run(args, check=True, input=stdin, capture_output=True)


def make_csr(out, name, subject, san=None):
    key = os.path.join(out, name + ".pri")
    csr = os.path.join(out, name + ".csr")
    run("openssl", "genrsa", "-out", key, "2048")
    args = ["openssl", "req", "-new", "-key", key, "-out", csr, "-subj", subject, "-sha512"]
    if san:
        cnf = os.path.join(out, name + ".cnf")
        with open(cnf, "w") as f:
            f.write("[req]\ndistinguished_name=dn\nreq_extensions=ext\n[dn]\n[ext]\nsubjectAltName=%s\n" % san)
        args += ["-config", cnf]
    run(*args)
    return key, csr


def post_csr(url, fields, csr_path):
    boundary = "*****"
    parts = []
    for name, value in fields.items():
        parts.append("--%s\r\nContent-Disposition: form-data; name=%s\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n%s\r\n"
                     % (boundary, name, value))
    body = "".join(parts).encode()
    filename = os.path.basename(csr_path)
    body += ("--%s\r\nContent-Disposition: form-data; name=csr; filename=%s\r\n\r\n" % (boundary, filename)).encode()
    with open(csr_path, "rb") as f:
        body += f.read()
    body += ("\r\n--%s--\r\n" % boundary).encode()
    req = urllib.request.Request(url, data=body, method="POST",
                                 headers={"Content-Type": 'multipart/form-data; boundary="%s"' % boundary})
    try:
        with urllib.request.urlopen(req, timeout=60) as res:
            return res.read().decode()
    except urllib.error.HTTPError as e:
        sys.exit("Samsung refused the request (%s): %s" % (e.code, e.read().decode(errors="replace")[:500]))


def p12(out, name, crt_text, key, ca_file, password):
    crt = os.path.join(out, name + ".crt")
    with open(crt, "w") as f:
        f.write(crt_text if crt_text.startswith("-----BEGIN") else
                "-----BEGIN CERTIFICATE-----\n%s\n-----END CERTIFICATE-----\n" % crt_text.strip())
    ca_pem = os.path.join(out, name + "-ca.pem")
    with open(ca_file, "rb") as src:
        raw = src.read()
    if b"BEGIN CERTIFICATE" in raw:
        with open(ca_pem, "wb") as dst:
            dst.write(raw)
    else:
        run("openssl", "x509", "-inform", "DER", "-in", ca_file, "-out", ca_pem)
    target = os.path.join(out, name + ".p12")
    run("openssl", "pkcs12", "-export", "-out", target, "-inkey", key, "-in", crt, "-certfile", ca_pem,
        "-name", "usercertificate", "-passout", "pass:" + password, "-legacy")
    return target, ca_pem


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--duid", action="append", required=True, help="TV DUID from `sdb.py shell 0 getduid` (repeatable)")
    parser.add_argument("--out", default=os.path.expanduser("~/SamsungCertificate/WatchTonight"))
    parser.add_argument("--name", default="WatchTonight")
    opts = parser.parse_args()
    os.makedirs(opts.out, exist_ok=True)

    account = wait_for_sign_in()
    token = account.get("access_token")
    user_id = account.get("userId") or account.get("user_id")
    email = account.get("inputEmailID") or account.get("email") or ""
    if not token or not user_id:
        sys.exit("Sign-in didn't return a token: keys %s" % sorted(account))
    print("Signed in.", flush=True)

    password = secrets.token_urlsafe(18)

    akey, acsr = make_csr(opts.out, "author", "/CN=%s" % opts.name)
    author_crt = post_csr(AUTHOR_URL, {"access_token": token, "user_id": user_id, "platform": "VD"}, acsr)
    author_p12, _ = p12(opts.out, "author", author_crt, akey, os.path.join(CA_DIR, "vd_tizen_dev_author_ca.cer"), password)
    print("Author certificate ready.", flush=True)

    san = ",".join(["URI:URN:tizen:packageid="] + ["URI:URN:tizen:deviceid=" + d for d in opts.duid])
    dkey, dcsr = make_csr(opts.out, "distributor", "/CN=TizenSDK/emailAddress=%s" % email, san)
    distributor_crt = post_csr(DISTRIBUTOR_URL, {
        "access_token": token, "user_id": user_id, "privilege_level": "Public",
        "developer_type": "Individual", "platform": "VD"}, dcsr)
    distributor_p12, _ = p12(opts.out, "distributor", distributor_crt, dkey,
                             os.path.join(CA_DIR, "vd_tizen_dev_public2.crt"), password)
    print("Distributor certificate ready.", flush=True)

    with open(os.path.join(opts.out, "password"), "w") as f:
        f.write(password)
    os.chmod(os.path.join(opts.out, "password"), 0o600)
    profile = """<?xml version="1.0" encoding="UTF-8" standalone="no"?>
<profiles active="WatchTonight" version="3.1">
<profile name="WatchTonight">
<profileitem ca="" distributor="0" key="{a}" password="{p}" rootca=""/>
<profileitem ca="" distributor="1" key="{d}" password="{p}" rootca=""/>
<profileitem ca="" distributor="2" key="" password="" rootca=""/>
</profile>
</profiles>
""".format(a=author_p12, d=distributor_p12, p=password)
    with open(os.path.join(opts.out, "profiles.xml"), "w") as f:
        f.write(profile)
    os.chmod(os.path.join(opts.out, "profiles.xml"), 0o600)
    print("Profile written to", os.path.join(opts.out, "profiles.xml"))


if __name__ == "__main__":
    main()
