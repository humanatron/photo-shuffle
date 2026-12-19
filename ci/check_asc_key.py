"""Checks the App Store Connect API key works, and prints Apple's answer (never the key)."""
import json, os, sys, time, urllib.request, urllib.error
import jwt  # PyJWT

key_id = os.environ["ASC_KEY_ID"].strip()
issuer = os.environ["ASC_ISSUER_ID"].strip()
key = open(sys.argv[1]).read()
prefix = os.environ.get("BUNDLE_ID_PREFIX", "").strip()

import hashlib
from cryptography.hazmat.primitives import serialization
pub = serialization.load_pem_private_key(key.encode(), password=None).public_key()
der = pub.public_bytes(serialization.Encoding.DER, serialization.PublicFormat.SubjectPublicKeyInfo)
print("Public key fingerprint (safe to share):", hashlib.sha256(der).hexdigest()[:12])
print(f"Key ID ends with ...{key_id[-3:]}")
print(f"Key ID length {len(key_id)}, issuer length {len(issuer)}, prefix '{prefix}'")
token = jwt.encode(
    {"iss": issuer, "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
    key, algorithm="ES256", headers={"kid": key_id, "typ": "JWT"})

def get(path):
    req = urllib.request.Request("https://api.appstoreconnect.apple.com" + path,
                                 headers={"Authorization": f"Bearer {token}"})
    try:
        with urllib.request.urlopen(req) as r:
            return r.status, json.load(r)
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")

for path in ["/v1/apps?limit=5", "/v1/bundleIds?limit=10", "/v1/certificates?limit=10"]:
    status, body = get(path)
    print(f"\n{path} -> HTTP {status}")
    if status == 200:
        for item in body.get("data", []):
            a = item.get("attributes", {})
            print("  ", item.get("type"), a.get("bundleId") or a.get("identifier") or a.get("name") or a.get("certificateType"))
    else:
        for err in body.get("errors", []):
            print("  ", err.get("status"), err.get("code"), "-", err.get("title"), "-", err.get("detail"))
