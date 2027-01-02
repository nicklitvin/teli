#!/usr/bin/env python3
"""Teli's App Review submission: shows it or, with "withdraw", takes back an approved version that isn't out yet or, with "submit", sends the version in project.yml and any purchase
Apple hasn't approved yet. The listing itself is uploaded by fastlane. These logs are public: no contact details."""
import os
import re
import sys
import time
from pathlib import Path

import jwt
import requests

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.nicklitvin.teli"
VERSION = re.search(r'MARKETING_VERSION: "([^"]+)"', (Path(__file__).parent.parent / "project.yml").read_text())[1]
OPEN = ("READY_FOR_REVIEW", "WAITING_FOR_REVIEW", "IN_REVIEW", "UNRESOLVED_ISSUES", "CANCELING", "COMPLETING")
SENDABLE = ("PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "REJECTED", "DEVELOPER_REJECTED", "METADATA_REJECTED")


class ASC:
    def __init__(self):
        key = Path(os.environ["ASC_KEY_PATH"]).read_text()
        self.key, self.kid, self.iss = key, os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"]
        self.token_at = 0
        self.session = requests.Session()

    def headers(self):
        if time.time() - self.token_at > 600:
            now = int(time.time())
            self.token = jwt.encode({"iss": self.iss, "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
                                    self.key, algorithm="ES256", headers={"kid": self.kid, "typ": "JWT"})
            self.token_at = now
        return {"Authorization": f"Bearer {self.token}", "Content-Type": "application/json"}

    def call(self, method, path, body=None, ok=(200, 201, 204), params=None):
        url = path if path.startswith("http") else API + path
        r = self.session.request(method, url, headers=self.headers(), json=body, params=params, timeout=60)
        if r.status_code not in ok:
            raise APIError(method, path, r)
        return r.json() if r.content else {}

    def get(self, path, **params):
        return self.call("GET", path, params=params or None)

    def all(self, path, **params):
        params.setdefault("limit", 200)
        out, data = [], self.get(path, **params)
        while True:
            out += data.get("data", [])
            nxt = data.get("links", {}).get("next")
            if not nxt:
                return out
            data = self.call("GET", nxt)

    def patch(self, type_, id_, attributes=None, relationships=None):
        data = {"type": type_, "id": id_}
        if attributes:
            data["attributes"] = attributes
        if relationships:
            data["relationships"] = relationships
        return self.call("PATCH", f"/v1/{type_}/{id_}", {"data": data})

    def create(self, type_, attributes=None, relationships=None, included=None, version="v1"):
        data = {"type": type_}
        if attributes:
            data["attributes"] = attributes
        if relationships:
            data["relationships"] = relationships
        body = {"data": data}
        if included:
            body["included"] = included
        return self.call("POST", f"/{version}/{type_}", body)["data"]


class APIError(Exception):
    def __init__(self, method, path, response):
        self.status = response.status_code
        try:
            self.errors = response.json().get("errors", [])
        except ValueError:
            self.errors = [{"detail": response.text[:500]}]
        details = "; ".join(f"{e.get('title', '')}: {e.get('detail', '')}" for e in self.errors)
        super().__init__(f"{method} {path} -> {self.status}: {details}")


def rel(type_, id_):
    return {"data": {"type": type_, "id": id_}}


def contents(api, submission):
    """Each item's own ID and state, and which version or purchase it is for."""
    data = api.get(f"/v1/reviewSubmissions/{submission['id']}/items", include="appStoreVersion,inAppPurchaseVersion")["data"]
    return [(i, next(((k, r["data"]["id"]) for k, r in i.get("relationships", {}).items() if r.get("data")), ("?", "")))
            for i in data]


def withdraw(api, app):
    """Never releases or deletes anything: only asks Apple to drop the approved version from its submission."""
    def status():
        return api.get(f"/v1/appStoreVersions/{old['id']}")["data"]["attributes"]["appVersionState"]

    old = next((v for v in api.all(f"/v1/apps/{app['id']}/appStoreVersions")
                if v["attributes"]["appVersionState"] == "PENDING_DEVELOPER_RELEASE"), None)
    if not old or old["attributes"]["versionString"] == VERSION:
        return print("Nothing to withdraw.")
    for s in api.all("/v1/reviewSubmissions", **{"filter[app]": app["id"]}):
        items = contents(api, s)
        if old["id"] not in [x for _, (_, x) in items]:
            continue
        print(f"Submission with {old['attributes']['versionString']}: {s['attributes']['state']}")
        item = next(i for i, (_, x) in items if x == old["id"])
        for type_, id_, change in (("reviewSubmissionItems", item["id"], {"removed": True}), ("reviewSubmissions", s["id"], {"canceled": True})):
            try:
                api.patch(type_, id_, change)
                print(f"Accepted: {type_} {change}")
            except APIError as e:
                print(f"Refused: {e}")
            for _ in range(4):
                if status() != "PENDING_DEVELOPER_RELEASE":
                    return print(f"Withdrawn: {status()}")
                time.sleep(5)
    sys.exit(f"Still {status()}")


def main():
    api = ASC()
    app = api.all("/v1/apps", **{"filter[bundleId]": BUNDLE})[0]
    if sys.argv[1:] == ["withdraw"]:
        return withdraw(api, app)
    version = next(v for v in api.all(f"/v1/apps/{app['id']}/appStoreVersions") if v["attributes"]["versionString"] == VERSION)
    print(f"Version {VERSION}: {version['attributes'].get('appVersionState')}")
    build = api.get(f"/v1/appStoreVersions/{version['id']}/build").get("data")
    print(f"Build: {build['attributes']['version'] if build else 'none'}")
    review = api.get(f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail").get("data")
    a = review["attributes"] if review else {}
    print("Review notes:", "filled in" if a.get("notes") else "empty", "| contact:", "filled in" if a.get("contactEmail") else "empty")
    info = [i for i in api.all(f"/v1/apps/{app['id']}/appInfos")]
    for i in info:
        r = api.get(f"/v1/appInfos/{i['id']}/ageRatingDeclaration")["data"]["attributes"]
        print(f"Simulated gambling: {r.get('gamblingSimulated')}")
    wanted = [("appStoreVersion", "appStoreVersions", version["id"])]
    for p in api.all(f"/v1/apps/{app['id']}/inAppPurchasesV2"):
        newest = max(api.all(f"/v2/inAppPurchases/{p['id']}/versions"), key=lambda v: v["attributes"].get("version") or 0, default=None)
        now = newest["attributes"]["state"] if newest else "no version"
        print(f"Purchase {p['attributes']['name']}: {p['attributes']['state']} / {now}")
        if now in SENDABLE:
            wanted.append(("inAppPurchaseVersion", "inAppPurchaseVersions", newest["id"]))
    submissions = [s for s in api.all("/v1/reviewSubmissions", **{"filter[app]": app["id"]}) if s["attributes"]["state"] in OPEN]
    for s in submissions:
        print(f"Submission: {s['attributes']['state']}")
        for i, (kind, _) in contents(api, s):
            print(f"  {kind}: {i['attributes'].get('state')}")
    if sys.argv[1:] != ["submit"]:
        return
    if any(s["attributes"]["state"] in ("WAITING_FOR_REVIEW", "IN_REVIEW") for s in submissions):
        sys.exit("Already with Apple.")
    # A draft made from an older version keeps that version's build, so always attach this one's newest.
    builds = api.get("/v1/builds", **{"filter[app]": app["id"], "filter[preReleaseVersion.version]": VERSION,
                                      "filter[processingState]": "VALID", "sort": "-uploadedDate", "limit": 1})["data"]
    if not builds:
        sys.exit(f"No finished build of {VERSION} yet.")
    if not build or build["id"] != builds[0]["id"]:
        api.call("PATCH", f"/v1/appStoreVersions/{version['id']}/relationships/build", {"data": {"type": "builds", "id": builds[0]["id"]}})
        now = api.get(f"/v1/appStoreVersions/{version['id']}/build")["data"]
        if now["id"] != builds[0]["id"]:
            sys.exit("Apple kept the old build: not submitted.")
        print(f"Attached build {now['attributes']['version']}")
    s = next((s for s in submissions if s["attributes"]["state"] in ("UNRESOLVED_ISSUES", "READY_FOR_REVIEW")), None)
    s = s or api.create("reviewSubmissions", {"platform": "IOS"}, {"app": rel("apps", app["id"])})
    have = contents(api, s)
    for i, (kind, _) in have:
        if i["attributes"].get("state") == "REJECTED":
            api.patch("reviewSubmissionItems", i["id"], {"resolved": True})
            print(f"Marked as fixed: {kind}")
    for kind, type_, id_ in wanted:
        if id_ not in [x for _, (_, x) in have]:
            api.create("reviewSubmissionItems", None, {"reviewSubmission": rel("reviewSubmissions", s["id"]), kind: rel(type_, id_)})
            print(f"Added: {kind}")
    api.patch("reviewSubmissions", s["id"], {"submitted": True})
    print("Submitted for App Review.")


if __name__ == "__main__":
    main()
