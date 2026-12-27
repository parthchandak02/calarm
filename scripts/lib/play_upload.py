#!/usr/bin/env python3
"""Upload an Android App Bundle to a Google Play track and commit the edit.

    play_upload.py <service-account.json> <package> <bundle.aab> <track> [release-notes.txt]
    play_upload.py --max-code <service-account.json> <package>
    play_upload.py --listing <service-account.json> <package> <android/play/listing>

Standard library plus the openssl CLI (for the RS256 JWT), so it runs on a bare Mac.
The service account key lives outside the repo (~/.config/calarm-android/).
"""
import base64, json, pathlib, subprocess, sys, time, urllib.error, urllib.parse, urllib.request

API = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications"
UPLOAD = "https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications"


def b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def token(sa: dict) -> str:
    now = int(time.time())
    head = b64(json.dumps({"alg": "RS256", "typ": "JWT"}).encode())
    claims = b64(json.dumps({
        "iss": sa["client_email"], "scope": "https://www.googleapis.com/auth/androidpublisher",
        "aud": sa["token_uri"], "iat": now, "exp": now + 3600}).encode())
    signing_input = f"{head}.{claims}".encode()
    import tempfile, os
    with tempfile.NamedTemporaryFile("w", delete=False) as k:
        k.write(sa["private_key"]); key_path = k.name
    os.chmod(key_path, 0o600)
    try:
        sig = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key_path],
                             input=signing_input, capture_output=True, check=True).stdout
    finally:
        os.unlink(key_path)
    jwt = f"{head}.{claims}.{b64(sig)}"
    body = urllib.parse.urlencode({"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
                                   "assertion": jwt}).encode()
    # Without a timeout one stalled connection held the auto-ship lock for hours.
    with urllib.request.urlopen(sa["token_uri"], body, timeout=60) as r:
        return json.load(r)["access_token"]


def call(tok, method, url, data=None, ctype="application/json"):
    if isinstance(data, (dict, list)):
        data = json.dumps(data).encode()
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"Authorization": f"Bearer {tok}", "Content-Type": ctype})
    try:
        with urllib.request.urlopen(req, timeout=600) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        sys.exit(f"ERROR: {method} {url.split('?')[0]} -> {e.code}: {e.read().decode()[:800]}")


def max_version_code(sa_path, pkg):
    """Highest versionCode on any track: `play_upload.py --max-code <sa.json> <package>`."""
    sa = json.load(open(sa_path))
    tok = token(sa)
    edit = call(tok, "POST", f"{API}/{pkg}/edits", {})["id"]
    tracks = call(tok, "GET", f"{API}/{pkg}/edits/{edit}/tracks").get("tracks", [])
    call(tok, "DELETE", f"{API}/{pkg}/edits/{edit}")
    codes = [int(c) for t in tracks for r in t.get("releases", []) for c in r.get("versionCodes", [])]
    print(max(codes, default=0))


def update_listing(sa_path, pkg, listing_dir):
    """Send title.txt, short_description.txt and full_description.txt of each locale to Play."""
    sa = json.load(open(sa_path))
    tok = token(sa)
    edit = call(tok, "POST", f"{API}/{pkg}/edits", {})["id"]
    changed = []
    for locale in sorted(d.name for d in pathlib.Path(listing_dir).iterdir() if d.is_dir()):
        folder = pathlib.Path(listing_dir, locale)
        want = {key: (folder / name).read_text(encoding="utf-8").strip() for key, name in (
            ("title", "title.txt"), ("shortDescription", "short_description.txt"),
            ("fullDescription", "full_description.txt"))}
        url = f"{API}/{pkg}/edits/{edit}/listings/{locale}"
        live = call(tok, "GET", url)
        fields = [k for k in want if live.get(k, "").strip() != want[k]]
        if fields:
            call(tok, "PATCH", url, want)
            changed.append(f"{locale}: {', '.join(fields)}")
    if not changed:
        call(tok, "DELETE", f"{API}/{pkg}/edits/{edit}")
        return print("    listing already matches")
    # The default cancels a review in progress, which would hold back a release for a text change.
    call(tok, "POST", f"{API}/{pkg}/edits/{edit}:commit?changesInReviewBehavior=ERROR_IF_IN_REVIEW")
    print("    committed: " + "; ".join(changed))


def main():
    if sys.argv[1] == "--listing":
        return update_listing(*sys.argv[2:5])
    if sys.argv[1] == "--max-code":
        return max_version_code(sys.argv[2], sys.argv[3])
    sa_path, pkg, aab, track = sys.argv[1:5]
    notes = open(sys.argv[5]).read().strip() if len(sys.argv) > 5 else ""
    sa = json.load(open(sa_path))
    tok = token(sa)
    edit = call(tok, "POST", f"{API}/{pkg}/edits", {})["id"]
    print(f"    edit {edit}")
    bundle = call(tok, "POST", f"{UPLOAD}/{pkg}/edits/{edit}/bundles?uploadType=media",
                  open(aab, "rb").read(), "application/octet-stream")
    code = bundle["versionCode"]
    print(f"    uploaded versionCode {code}")
    release = {"versionCodes": [str(code)], "status": "completed"}
    if notes:
        release["releaseNotes"] = [{"language": "en-US", "text": notes[:500]}]
    call(tok, "PUT", f"{API}/{pkg}/edits/{edit}/tracks/{track}", {"track": track, "releases": [release]})
    call(tok, "POST", f"{API}/{pkg}/edits/{edit}:commit")
    print(f"    committed: versionCode {code} on {track}, sent for review")


if __name__ == "__main__":
    main()
