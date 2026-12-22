#!/usr/bin/env python3
"""App Store Connect setup for LLCformation.cc's iPhone app, through the platform's API door.

Usage: asc.py <step> [args]   (FOUNDEN_BACKEND_URL, FOUNDEN_COMPANY_ID, FOUNDEN_API_TOKEN in the environment)
  info                    the app, its appInfo and its 1.0 version ids
  listing                 category, age rating, content rights, subtitle, privacy URL, description, keywords, URLs
  price                   free, in every territory
  screenshots <dir>       uploads the PNGs in <dir> (sorted; the release's store-*.png, captioned) to the 6.9"/6.7" iPhone slot of en-US
  build <build number>    attaches that processed build to version 1.0
  review                  review contact details (REVIEW_FIRST, REVIEW_LAST, REVIEW_PHONE in the environment) + notes
  locales                 the storefront listings beyond en-US (listing.json "locales"), each with its own keywords, and its own words where it has them
  swap <build number>     withdraws a submission still waiting for review and attaches a corrected build (then run submit)
  version <1.1>           opens that new version, once the one before it is in the store
  update <dir>            every language's words, update notes and pictures of the open version: <dir> holds the release's store-<language>.zip unpacked (<dir>/<language>/01-cost.jpg)
  submit                  submits the open version for review; run again after a timeout, it reports a submission already waiting
The listing text lives in listing.json beside this file.
"""
import hashlib, json, os, sys, time, urllib.request, urllib.error

BASE = f"{os.environ['FOUNDEN_BACKEND_URL']}/enterprise/companies/{os.environ['FOUNDEN_COMPANY_ID']}/app-store/api/"
TOKEN = os.environ["FOUNDEN_API_TOKEN"]
BUNDLE = "cc.llcformation.app"
HERE = os.path.dirname(os.path.abspath(__file__))
META = json.load(open(os.path.join(HERE, "listing.json")))

AGE_YES_NO = {"advertising", "ageAssurance", "gambling", "healthOrWellnessTopics", "lootBox", "messagingAndChat", "parentalControls",
              "unrestrictedWebAccess", "userGeneratedContent", "socialMedia", "socialMediaAgeRestricted", "sharedLocation", "datingAndRelationships"}


def call(method, path, body=None):
    req = urllib.request.Request(BASE + path.lstrip("/"), method=method,
                                 data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": f"Bearer {TOKEN}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        raise SystemExit(f"{method} {path} -> {e.code}: {e.read().decode()[:1500]}")


def ids():
    apps = call("GET", f"v1/apps?filter[bundleId]={BUNDLE}")["data"]
    if not apps:
        raise SystemExit("No App Store record for cc.llcformation.app yet (made once in App Store Connect).")
    app = apps[0]["id"]
    infos = call("GET", f"v1/apps/{app}/appInfos")["data"]
    info = next((i for i in infos if i["attributes"].get("appStoreState") != "READY_FOR_SALE"), infos[0])["id"]
    versions = call("GET", f"v1/apps/{app}/appStoreVersions?filter[platform]=IOS")["data"]
    version = versions[0]["id"] if versions else None
    return app, info, version


def listing():
    app, info, version = ids()
    call("PATCH", f"v1/apps/{app}", {"data": {"type": "apps", "id": app, "attributes": {
        "contentRightsDeclaration": "USES_THIRD_PARTY_CONTENT"}}})
    call("PATCH", f"v1/appInfos/{info}", {"data": {"type": "appInfos", "id": info, "relationships": {
        "primaryCategory": {"data": {"type": "appCategories", "id": "BUSINESS"}},
        "secondaryCategory": {"data": {"type": "appCategories", "id": "FINANCE"}}}}})
    age = call("GET", f"v1/appInfos/{info}/ageRatingDeclaration")["data"]
    # Nothing in the app raises its rating: every question is answered no (a yes/no one) or never (a how-often one).
    skip = ("kidsAgeBand", "ageRatingOverride", "ageRatingOverrideV2", "koreaAgeRatingOverride", "gracRatingClassificationNumber", "developerAgeRatingInfoUrl")
    attrs = {k: (False if k in AGE_YES_NO else "NONE") for k in age["attributes"] if k not in skip}
    call("PATCH", f"v1/ageRatingDeclarations/{age['id']}", {"data": {"type": "ageRatingDeclarations", "id": age["id"], "attributes": attrs}})
    for loc in call("GET", f"v1/appInfos/{info}/appInfoLocalizations")["data"]:
        if loc["attributes"]["locale"] == "en-US":
            call("PATCH", f"v1/appInfoLocalizations/{loc['id']}", {"data": {"type": "appInfoLocalizations", "id": loc["id"], "attributes": {
                "subtitle": META["subtitle"], "privacyPolicyUrl": META["privacyPolicyUrl"]}}})
    call("PATCH", f"v1/appStoreVersions/{version}", {"data": {"type": "appStoreVersions", "id": version, "attributes": {
        "copyright": META["copyright"]}}})
    for loc in call("GET", f"v1/appStoreVersions/{version}/appStoreVersionLocalizations")["data"]:
        if loc["attributes"]["locale"] == "en-US":
            call("PATCH", f"v1/appStoreVersionLocalizations/{loc['id']}", {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": {
                "description": META["description"], "keywords": META["keywords"], "promotionalText": META["promotionalText"],
                "supportUrl": META["supportUrl"], "marketingUrl": META["marketingUrl"], **news(version, META)}}})
    print("listing set", app, info, version)


def news(version, words):
    """The update notes: every version after the first carries them, the first may not."""
    first = call("GET", f"v1/appStoreVersions/{version}")["data"]["attributes"]["versionString"] == "1.0"
    return {} if first or "whatsNew" not in words else {"whatsNew": words["whatsNew"]}


def version(number):
    app, _, open_one = ids()
    now = call("GET", f"v1/appStoreVersions/{open_one}")["data"]["attributes"]
    if now["versionString"] == number:
        return print(number, "is open already:", now["appVersionState"])
    if now["appVersionState"] not in ("READY_FOR_DISTRIBUTION", "READY_FOR_SALE"):
        raise SystemExit(f"{now['versionString']} is {now['appVersionState']}: Apple opens no new version beside it")
    made = call("POST", "v1/appStoreVersions", {"data": {"type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": number, "releaseType": "AFTER_APPROVAL"},
                "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]
    print("opened", number, made["id"])


def update(folder):
    listing()
    locales()
    for locale, words in [("en-US", META), *META["locales"].items()]:
        screenshots(os.path.join(folder, words["screens"]), locale=locale)


def price():
    app, _, _ = ids()
    points = call("GET", f"v1/apps/{app}/appPricePoints?filter[territory]=USA&limit=200")["data"]
    free = next(p for p in points if float(p["attributes"]["customerPrice"]) == 0)
    call("POST", "v1/appPriceSchedules", {
        "data": {"type": "appPriceSchedules", "relationships": {
            "app": {"data": {"type": "apps", "id": app}},
            "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
            "manualPrices": {"data": [{"type": "appPrices", "id": "${free}"}]}}},
        "included": [{"type": "appPrices", "id": "${free}", "attributes": {"startDate": None},
                      "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free["id"]}}}}]})
    territories = []
    url = "v1/territories?limit=200"
    while url:
        page = call("GET", url)
        territories += [t["id"] for t in page["data"]]
        nxt = page.get("links", {}).get("next")
        url = nxt.split("api.appstoreconnect.apple.com/", 1)[1] if nxt else None
    call("POST", "v2/appAvailabilities", {
        "data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
            "app": {"data": {"type": "apps", "id": app}},
            "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": f"${{{t}}}"} for t in territories]}}},
        "included": [{"type": "territoryAvailabilities", "id": f"${{{t}}}", "attributes": {"available": True},
                      "relationships": {"territory": {"data": {"type": "territories", "id": t}}}} for t in territories]})
    print("free in", len(territories), "territories")


def screenshots(folder, display="APP_IPHONE_67", locale="en-US"):
    _, _, version = ids()
    loc = next(l for l in call("GET", f"v1/appStoreVersions/{version}/appStoreVersionLocalizations")["data"] if l["attributes"]["locale"] == locale)
    sets = call("GET", f"v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]
    s = next((x for x in sets if x["attributes"]["screenshotDisplayType"] == display), None)
    if s is None:
        s = call("POST", "v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": display},
             "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]
    for old in call("GET", f"v1/appScreenshotSets/{s['id']}/appScreenshots")["data"]:
        call("DELETE", f"v1/appScreenshots/{old['id']}")
    for name in sorted(f for f in os.listdir(folder) if f.endswith((".png", ".jpg"))):
        data = open(os.path.join(folder, name), "rb").read()
        shot = call("POST", "v1/appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": name, "fileSize": len(data)},
               "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": s["id"]}}}}})["data"]
        for op in shot["attributes"]["uploadOperations"]:
            part = data[op["offset"]:op["offset"] + op["length"]]
            req = urllib.request.Request(op["url"], data=part, method=op["method"],
                                         headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
            urllib.request.urlopen(req, timeout=120).read()
        call("PATCH", f"v1/appScreenshots/{shot['id']}", {"data": {"type": "appScreenshots", "id": shot["id"], "attributes": {
            "uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
        print("uploaded", locale, name)


def preview(path, display="IPHONE_67"):
    """The app preview video (886 x 1920, 15-30 s) for the iPhone 6.9"/6.7" set, replacing any earlier one."""
    _, _, version = ids()
    loc = next(l for l in call("GET", f"v1/appStoreVersions/{version}/appStoreVersionLocalizations")["data"] if l["attributes"]["locale"] == "en-US")
    sets = call("GET", f"v1/appStoreVersionLocalizations/{loc['id']}/appPreviewSets")["data"]
    s = next((x for x in sets if x["attributes"]["previewType"] == display), None)
    if s is None:
        s = call("POST", "v1/appPreviewSets", {"data": {"type": "appPreviewSets", "attributes": {"previewType": display},
             "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]
    for old in call("GET", f"v1/appPreviewSets/{s['id']}/appPreviews")["data"]:
        call("DELETE", f"v1/appPreviews/{old['id']}")
    data = open(path, "rb").read()
    name = os.path.basename(path)
    prev = call("POST", "v1/appPreviews", {"data": {"type": "appPreviews", "attributes": {"fileName": name, "fileSize": len(data), "mimeType": "video/mp4"},
           "relationships": {"appPreviewSet": {"data": {"type": "appPreviewSets", "id": s["id"]}}}}})["data"]
    for op in prev["attributes"]["uploadOperations"]:
        part = data[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=part, method=op["method"],
                                     headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
        urllib.request.urlopen(req, timeout=300).read()
    call("PATCH", f"v1/appPreviews/{prev['id']}", {"data": {"type": "appPreviews", "id": prev["id"], "attributes": {
        "uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    print("uploaded preview", name)


def build(number):
    app, _, version = ids()
    builds = call("GET", f"v1/builds?filter[app]={app}&filter[version]={number}")["data"]
    if not builds:
        raise SystemExit(f"build {number} not in App Store Connect yet")
    b = builds[0]
    print("build", b["id"], b["attributes"].get("processingState"))
    call("PATCH", f"v1/appStoreVersions/{version}/relationships/build", {"data": {"type": "builds", "id": b["id"]}})
    print("attached to", version)


def review():
    _, _, version = ids()
    attrs = {"contactFirstName": os.environ["REVIEW_FIRST"], "contactLastName": os.environ["REVIEW_LAST"], "contactPhone": os.environ["REVIEW_PHONE"],
             "contactEmail": "hello@llcformation.cc",
             "demoAccountRequired": False, "notes": META["reviewNotes"]}
    try:
        cur = call("GET", f"v1/appStoreVersions/{version}/appStoreReviewDetail")["data"]
    except SystemExit:
        cur = None
    if cur:
        call("PATCH", f"v1/appStoreReviewDetails/{cur['id']}", {"data": {"type": "appStoreReviewDetails", "id": cur["id"], "attributes": attrs}})
    else:
        call("POST", "v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attrs,
             "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version}}}}})
    print("review details set")


def locales():
    _, info, version = ids()
    have_info = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"v1/appInfos/{info}/appInfoLocalizations")["data"]}
    for locale, extra in META.get("locales", {}).items():
        info_attrs = {"name": extra.get("name", META["name"]), "subtitle": extra.get("subtitle", META["subtitle"]), "privacyPolicyUrl": META["privacyPolicyUrl"]}
        if locale in have_info:
            call("PATCH", f"v1/appInfoLocalizations/{have_info[locale]}", {"data": {"type": "appInfoLocalizations", "id": have_info[locale], "attributes": info_attrs}})
        else:
            call("POST", "v1/appInfoLocalizations", {"data": {"type": "appInfoLocalizations", "attributes": {"locale": locale, **info_attrs},
                 "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info}}}}})
        # Apple adds the version text of a language itself once its app name exists, so it is read after that.
        have_ver = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"v1/appStoreVersions/{version}/appStoreVersionLocalizations")["data"]}
        ver_attrs = {"description": extra.get("description", META["description"]), "keywords": extra["keywords"],
                     "promotionalText": extra["promotionalText"], "supportUrl": META["supportUrl"], "marketingUrl": META["marketingUrl"], **news(version, extra)}
        if locale in have_ver:
            call("PATCH", f"v1/appStoreVersionLocalizations/{have_ver[locale]}", {"data": {"type": "appStoreVersionLocalizations", "id": have_ver[locale], "attributes": ver_attrs}})
        else:
            call("POST", "v1/appStoreVersionLocalizations", {"data": {"type": "appStoreVersionLocalizations", "attributes": {"locale": locale, **ver_attrs},
                 "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version}}}}})
        print("locale", locale)


def swap(number):
    app, _, version = ids()
    found = call("GET", f"v1/builds?filter[app]={app}&filter[version]={number}")["data"]
    if not found or found[0]["attributes"]["processingState"] != "VALID":
        raise SystemExit(f"build {number} is not processed yet; nothing changed")
    subs = call("GET", f"v1/reviewSubmissions?filter[app]={app}&filter[platform]=IOS")["data"]
    if any(s["attributes"]["state"] == "IN_REVIEW" for s in subs):
        raise SystemExit("already in review; nothing changed")
    for s in subs:
        if s["attributes"]["state"] == "WAITING_FOR_REVIEW":
            call("PATCH", f"v1/reviewSubmissions/{s['id']}", {"data": {"type": "reviewSubmissions", "id": s["id"], "attributes": {"canceled": True}}})
    for _ in range(12):
        if call("GET", f"v1/appStoreVersions/{version}")["data"]["attributes"]["appVersionState"] in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED"):
            return build(number)
        time.sleep(5)
    raise SystemExit("the version is still locked; run swap again")


def submit():
    app, _, version = ids()
    # A slow answer from Apple can end a run after the submission went through: a second one must not start beside it.
    if call("GET", f"v1/reviewSubmissions?filter[app]={app}&filter[platform]=IOS&filter[state]=WAITING_FOR_REVIEW")["data"]:
        return print("already waiting for review")
    # A submission Apple refused (a form still open) stays there empty, and a second one cannot be made beside it.
    waiting = call("GET", f"v1/reviewSubmissions?filter[app]={app}&filter[platform]=IOS&filter[state]=READY_FOR_REVIEW")["data"]
    sub = waiting[0] if waiting else call("POST", "v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
          "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]
    if not call("GET", f"v1/reviewSubmissions/{sub['id']}/items")["data"]:
        call("POST", "v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
            "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version}}}}})
    done = call("PATCH", f"v1/reviewSubmissions/{sub['id']}", {"data": {"type": "reviewSubmissions", "id": sub["id"], "attributes": {"submitted": True}}})
    print("submitted", sub["id"], done["data"]["attributes"].get("state"))


if __name__ == "__main__":
    step = sys.argv[1]
    if step == "info":
        print(ids())
    elif step == "listing":
        listing()
    elif step == "version":
        version(sys.argv[2])
    elif step == "update":
        update(sys.argv[2])
    elif step == "price":
        price()
    elif step == "screenshots":
        screenshots(sys.argv[2], *(sys.argv[3:4]))
    elif step == "preview":
        preview(sys.argv[2], *(sys.argv[3:4]))
    elif step == "build":
        build(sys.argv[2])
    elif step == "review":
        review()
    elif step == "locales":
        locales()
    elif step == "swap":
        swap(sys.argv[2])
    elif step == "submit":
        submit()
