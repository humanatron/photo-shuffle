"""Sets up external TestFlight sharing through the App Store Connect API.

  prepare: makes the "Friends" group (public link on), adds the build, writes tester text.
  submit:  also saves the reviewer contact and submits the build for Beta App Review.
Never prints the key. Contact details come from workflow inputs.
"""
import json, os, sys, time, urllib.request, urllib.error
import jwt

MODE = os.environ.get("MODE", "prepare")
BUILD = os.environ.get("BUILD_NUMBER", "").strip()
BUNDLE_ID = os.environ.get("BUNDLE_ID", "com.humanatron.photoshuffle")
GROUP = os.environ.get("GROUP_NAME", "Friends")
key = open(sys.argv[1]).read()
def make_token():
    # A fresh token for each call: Apple's tokens last under 20 minutes and we may wait longer for processing.
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": int(time.time()), "exp": int(time.time()) + 1100,
         "aud": "appstoreconnect-v1"},
        key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"].strip(), "typ": "JWT"})

DESCRIPTION = (
    "Photo Shuffle puts a random photo from your library on your Home Screen and lets you sort it "
    "without opening Photos: favourite it, add it to an album, mark it for deleting, or share it. "
    "Tap the photo to open it full screen, swipe through photos from the same day, and play "
    "Screenshot Sweep, a 60-second game for clearing out old screenshots.")
WHATS_NEW = (
    "Add the Photo Shuffle widget to your Home Screen (press and hold, tap Edit, then +). "
    "Try the buttons, tap the photo to open it, and give Screenshot Sweep a go. "
    "Nothing is deleted without Apple asking you first. Send feedback with a screenshot from TestFlight.")

def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, data=data, method=method,
                                 headers={"Authorization": f"Bearer {make_token()}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return r.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as e:
        raw = e.read()
        return e.code, (json.loads(raw) if raw else {})

def ok(status, body, what):
    if status >= 300:
        print(f"FAILED {what}: HTTP {status}")
        for err in body.get("errors", []):
            print("  ", err.get("code"), "-", err.get("title"), "-", err.get("detail"))
        return False
    print(f"OK {what}")
    return True

s, b = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE_ID}")
if not ok(s, b, "find app") or not b["data"]:
    sys.exit(1)
app_id = b["data"][0]["id"]
primary = b["data"][0]["attributes"].get("primaryLocale") or "en-US"
print("Primary language:", primary)

# WAIT_FOR_BUILD=1 (used right after an upload): wait up to 45 minutes for Apple to finish processing.
wait = os.environ.get("WAIT_FOR_BUILD") == "1" and BUILD
deadline = time.time() + 45 * 60
while True:
    s, b = call("GET", f"/v1/builds?filter[app]={app_id}&sort=-uploadedDate&limit=10")
    ok(s, b, "list builds")
    for item in b.get("data", []):
        a = item["attributes"]
        print(f"   build {a.get('version')} state={a.get('processingState')} expired={a.get('expired')}")
    builds = b.get("data", [])
    build = next((x for x in builds if x["attributes"]["version"] == BUILD), None) if BUILD else (builds[0] if builds else None)
    ready = build and build["attributes"].get("processingState") == "VALID"
    if ready or not wait or time.time() > deadline:
        break
    print(f"Waiting for Apple to finish processing build {BUILD}...")
    time.sleep(60)
if not build:
    print("Build not found"); sys.exit(1)
build_id = build["id"]
print(f"Using build {build['attributes']['version']}")

if MODE == "status":
    s, b = call("GET", f"/v1/builds/{build_id}/betaAppReviewSubmission")
    data = (b.get("data") or {}) if s == 200 else {}
    print("Review state:", (data.get("attributes") or {}).get("betaReviewState") or f"none (HTTP {s})")
    s, b = call("GET", f"/v1/builds/{build_id}/buildBetaDetail")
    a = (b.get("data") or {}).get("attributes", {})
    print("External build state:", a.get("externalBuildState"), "| internal:", a.get("internalBuildState"))
    s, b = call("GET", f"/v1/betaGroups?filter[app]={app_id}")
    for g in b.get("data", []):
        ga = g["attributes"]
        s2, t = call("GET", f"/v1/betaGroups/{g['id']}/betaTesters?limit=200")
        print(f"Group {ga['name']}: internal={ga.get('isInternalGroup')} publicLink={ga.get('publicLinkEnabled')} "
              f"{ga.get('publicLink')} testers={len(t.get('data', []))}")
    sys.exit(0)

# Tester-facing description and feedback email (app level).
email = os.environ.get("CONTACT_EMAIL", "").strip()
if not email:
    # Use the developer account holder's email (the person who owns this app).
    s, b = call("GET", "/v1/users?limit=50")
    if s == 200:
        holder = next((u for u in b["data"] if "ACCOUNT_HOLDER" in (u["attributes"].get("roles") or [])), None)
        if holder:
            email = holder["attributes"].get("username", "")
            name, _, domain = email.partition("@")
            print(f"Using account holder email {name[:2]}***@{domain}")
    else:
        print(f"Couldn't read the account email (HTTP {s})")
s, b = call("GET", f"/v1/apps/{app_id}/betaAppLocalizations")
loc = next((x for x in b.get("data", []) if x["attributes"]["locale"] == primary), None)
attrs = {"description": DESCRIPTION}
if email:
    attrs["feedbackEmail"] = email
if loc:
    s, b = call("PATCH", f"/v1/betaAppLocalizations/{loc['id']}",
                {"data": {"type": "betaAppLocalizations", "id": loc["id"], "attributes": attrs}})
else:
    s, b = call("POST", "/v1/betaAppLocalizations",
                {"data": {"type": "betaAppLocalizations", "attributes": {"locale": primary, **attrs},
                          "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})
ok(s, b, f"beta app description (HTTP {s}, {'patched ' + loc['attributes']['locale'] if loc else 'created'})")
s2, b2 = call("GET", f"/v1/betaAppLocalizations?filter[app]={app_id}")
print("   localizations now:", [(x["id"][:8], x["attributes"]["locale"], bool(x["attributes"].get("feedbackEmail"))) for x in b2.get("data", [])])

# "What to test" for this build.
s, b = call("GET", f"/v1/builds/{build_id}/betaBuildLocalizations")
bl = next((x for x in b.get("data", []) if x["attributes"]["locale"] == primary), None)
if bl:
    s, b = call("PATCH", f"/v1/betaBuildLocalizations/{bl['id']}",
                {"data": {"type": "betaBuildLocalizations", "id": bl["id"], "attributes": {"whatsNew": WHATS_NEW}}})
else:
    s, b = call("POST", "/v1/betaBuildLocalizations",
                {"data": {"type": "betaBuildLocalizations", "attributes": {"locale": primary, "whatsNew": WHATS_NEW},
                          "relationships": {"build": {"data": {"type": "builds", "id": build_id}}}}})
ok(s, b, "what to test")

# The external group with a public link.
s, b = call("GET", f"/v1/betaGroups?filter[app]={app_id}&filter[name]={GROUP}")
group = next((g for g in b.get("data", []) if g["attributes"]["name"] == GROUP), None)
if not group:
    s, b = call("POST", "/v1/betaGroups",
                {"data": {"type": "betaGroups",
                          "attributes": {"name": GROUP, "publicLinkEnabled": True, "publicLinkLimitEnabled": True,
                                         "publicLinkLimit": 100, "feedbackEnabled": True},
                          "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})
    if ok(s, b, f"create group {GROUP}"):
        group = b["data"]
else:
    print(f"OK group {GROUP} already exists")
    s, b = call("PATCH", f"/v1/betaGroups/{group['id']}",
                {"data": {"type": "betaGroups", "id": group["id"],
                          "attributes": {"publicLinkEnabled": True, "feedbackEnabled": True}}})
    ok(s, b, "public link on")
    if s < 300: group = b["data"]
if not group:
    sys.exit(1)

s, b = call("POST", f"/v1/betaGroups/{group['id']}/relationships/builds",
            {"data": [{"type": "builds", "id": build_id}]})
ok(s, b, "add build to group")

if MODE == "submit":
    if not email:
        print("No email available; can't submit."); sys.exit(1)
    first, last = os.environ.get("CONTACT_FIRST", "").strip(), os.environ.get("CONTACT_LAST", "").strip()
    phone = os.environ.get("CONTACT_PHONE", "").strip()
    # Apple keeps the reviewer contact from earlier submissions; only update it when names are given.
    if first and last and phone:
        s, b = call("GET", f"/v1/apps/{app_id}/betaAppReviewDetail")
        detail_id = b.get("data", {}).get("id")
        s, b = call("PATCH", f"/v1/betaAppReviewDetails/{detail_id}",
                    {"data": {"type": "betaAppReviewDetails", "id": detail_id,
                              "attributes": {"contactFirstName": first, "contactLastName": last,
                                             "contactPhone": phone, "contactEmail": email,
                                             "demoAccountRequired": False,
                                             "notes": "No sign-in. The app needs Photos access. Add the widget to try the buttons."}}})
        ok(s, b, "reviewer contact")
    time.sleep(10)
    s, b = call("POST", "/v1/betaAppReviewSubmissions",
                {"data": {"type": "betaAppReviewSubmissions",
                          "relationships": {"build": {"data": {"type": "builds", "id": build_id}}}}})
    if not ok(s, b, "submit for Beta App Review"):
        sys.exit(1)

s, b = call("GET", f"/v1/betaGroups/{group['id']}")
a = b.get("data", {}).get("attributes", {})
print(f"Group public link enabled={a.get('publicLinkEnabled')} link={a.get('publicLink')}")
s, b = call("GET", f"/v1/builds/{build_id}/betaAppReviewSubmission")
data = (b.get("data") or {}) if s == 200 else {}
print("Review state:", (data.get("attributes") or {}).get("betaReviewState") or f"not submitted (HTTP {s})")
