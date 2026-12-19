"""Distribution signing for CI using the App Store Connect API, with no Mac or devices needed.

setup:   makes a fresh Apple Distribution certificate and App Store profiles for the app and
         widget, installs them, and writes their names to $GITHUB_ENV.
cleanup: revokes that certificate and deletes the profiles. Builds already uploaded to
         TestFlight are not affected.

Never prints the API key or the signing key.
"""
import base64, json, os, subprocess, sys, time, urllib.request, urllib.error
import jwt

KEY_ID = os.environ["ASC_KEY_ID"].strip()
ISSUER = os.environ["ASC_ISSUER_ID"].strip()
KEY = open(os.environ["ASC_KEY_PATH"]).read()
PREFIX = os.environ["BUNDLE_ID_PREFIX"].strip()
RUN = os.environ.get("GITHUB_RUN_ID", str(int(time.time())))
WORK = os.environ.get("RUNNER_TEMP", "/tmp")
STATE = os.path.join(WORK, "asc_signing_state.json")
BUNDLES = {"app": f"{PREFIX}.photoshuffle", "widget": f"{PREFIX}.photoshuffle.widgetext"}
NAMES = {"app": "Photo Shuffle", "widget": "Photo Shuffle Widget"}


def token():
    now = int(time.time())
    return jwt.encode({"iss": ISSUER, "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      KEY, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"})


def api(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, data=data, method=method,
                                 headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        detail = e.read().decode(errors="replace")
        raise SystemExit(f"App Store Connect {method} {path} failed: HTTP {e.code}\n{detail}")


def run(*cmd, **kw):
    subprocess.run(cmd, check=True, **kw)


def find_bundle_id(identifier):
    res = api("GET", f"/v1/bundleIds?filter[identifier]={identifier}&limit=200")
    for item in res.get("data", []):
        if item["attributes"]["identifier"] == identifier:  # exact, case-sensitive
            return item["id"]
    return None


def ensure_bundle_id(kind):
    identifier = BUNDLES[kind]
    bid = find_bundle_id(identifier)
    if not bid:
        print(f"Registering App ID {identifier}")
        bid = api("POST", "/v1/bundleIds", {"data": {"type": "bundleIds", "attributes": {
            "identifier": identifier, "name": NAMES[kind], "platform": "IOS"}}})["data"]["id"]
    caps = api("GET", f"/v1/bundleIds/{bid}/bundleIdCapabilities")
    if not any(c["attributes"]["capabilityType"] == "APP_GROUPS" for c in caps.get("data", [])):
        print(f"Turning on App Groups for {identifier}")
        api("POST", "/v1/bundleIdCapabilities", {"data": {"type": "bundleIdCapabilities",
            "attributes": {"capabilityType": "APP_GROUPS"},
            "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bid}}}}})
    return bid


def setup():
    state = {"profiles": []}
    # 1. Signing key and certificate request.
    key_pem = os.path.join(WORK, "dist_key.pem")
    csr = os.path.join(WORK, "dist.csr")
    run("/usr/bin/openssl", "genrsa", "-out", key_pem, "2048", stderr=subprocess.DEVNULL)
    run("/usr/bin/openssl", "req", "-new", "-key", key_pem, "-out", csr, "-subj", "/CN=CI Distribution/C=US")
    csr_body = "".join(l for l in open(csr).read().splitlines() if "-----" not in l)

    # 2. Apple Distribution certificate.
    cert = api("POST", "/v1/certificates", {"data": {"type": "certificates", "attributes": {
        "certificateType": "DISTRIBUTION", "csrContent": csr_body}}})["data"]
    state["certificate"] = cert["id"]
    json.dump(state, open(STATE, "w"))
    cer = os.path.join(WORK, "dist.cer")
    open(cer, "wb").write(base64.b64decode(cert["attributes"]["certificateContent"]))
    print("Created certificate", cert["attributes"].get("name"), cert["attributes"].get("serialNumber"))

    # 3. Temporary keychain with the key and certificate.
    kc = os.path.join(WORK, "signing.keychain-db")
    pw = "ci-" + RUN
    run("security", "create-keychain", "-p", pw, kc)
    run("security", "set-keychain-settings", "-lut", "21600", kc)
    run("security", "unlock-keychain", "-p", pw, kc)
    existing = subprocess.run(["security", "list-keychains", "-d", "user"], capture_output=True, text=True).stdout
    run("security", "list-keychains", "-d", "user", "-s", kc, *[k.strip().strip('"') for k in existing.split()])
    wwdr = os.path.join(WORK, "AppleWWDRCAG3.cer")
    subprocess.run(["curl", "-fsSL", "-o", wwdr, "https://www.apple.com/certificateauthority/AppleWWDRCAG3.cer"])
    if os.path.exists(wwdr):
        subprocess.run(["security", "import", wwdr, "-k", kc, "-T", "/usr/bin/codesign"])
    run("security", "import", key_pem, "-k", kc, "-T", "/usr/bin/codesign", "-T", "/usr/bin/security")
    run("security", "import", cer, "-k", kc, "-T", "/usr/bin/codesign", "-T", "/usr/bin/security")
    run("security", "set-key-partition-list", "-S", "apple-tool:,apple:,codesign:", "-s", "-k", pw, kc,
        stdout=subprocess.DEVNULL)
    os.remove(key_pem)
    run("security", "find-identity", "-v", "-p", "codesigning", kc)

    # 4. App IDs and App Store profiles.
    env_lines = []
    export_profiles = {}
    missing_groups = []
    for kind in ("app", "widget"):
        bid = ensure_bundle_id(kind)
        name = f"CI {NAMES[kind]} {RUN}"
        prof = api("POST", "/v1/profiles", {"data": {"type": "profiles",
            "attributes": {"name": name, "profileType": "IOS_APP_STORE"},
            "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bid}},
                              "certificates": {"data": [{"type": "certificates", "id": cert["id"]}]}}}})["data"]
        state["profiles"].append(prof["id"])
        json.dump(state, open(STATE, "w"))
        content = base64.b64decode(prof["attributes"]["profileContent"])
        uuid = prof["attributes"]["uuid"]
        for d in ("~/Library/MobileDevice/Provisioning Profiles",
                  "~/Library/Developer/Xcode/UserData/Provisioning Profiles"):
            d = os.path.expanduser(d)
            os.makedirs(d, exist_ok=True)
            open(os.path.join(d, uuid + ".mobileprovision"), "wb").write(content)
        # Show which entitlements Apple put in the profile (helps spot a missing App Group).
        plist = subprocess.run(["security", "cms", "-D", "-i", os.path.join(d, uuid + ".mobileprovision")],
                               capture_output=True, text=True).stdout
        groups = "application-groups" in plist and "group." in plist
        print(f"Profile '{name}' for {BUNDLES[kind]} (App Group in profile: {'yes' if groups else 'NO'})")
        if not groups:
            missing_groups.append(BUNDLES[kind])
        env_lines.append(f"{kind.upper()}_PROFILE_NAME={name}")
        export_profiles[BUNDLES[kind]] = name

    if missing_groups:
        group = "group.Com.humanatron.photoshuffle"
        raise SystemExit(
            "\nThe App Group isn't assigned to: " + ", ".join(missing_groups) +
            f"\nIn developer.apple.com > Identifiers, open each one, tap Configure next to App Groups,"
            f"\ntick {group}, Continue, Save. Then run the build again.")

    with open(os.environ["GITHUB_ENV"], "a") as f:
        f.write("\n".join(env_lines) + "\n")
    json.dump(export_profiles, open(os.path.join(WORK, "export_profiles.json"), "w"))


def cleanup():
    if not os.path.exists(STATE):
        return
    state = json.load(open(STATE))
    for pid in state.get("profiles", []):
        try:
            api("DELETE", f"/v1/profiles/{pid}")
        except SystemExit as e:
            print(e)
    if state.get("certificate"):
        try:
            api("DELETE", f"/v1/certificates/{state['certificate']}")
            print("Revoked the temporary certificate")
        except SystemExit as e:
            print(e)


if __name__ == "__main__":
    {"setup": setup, "cleanup": cleanup}[sys.argv[1]]()
