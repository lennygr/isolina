#!/usr/bin/env python3
"""Test photos for "Create from photo": from Wikimedia Commons, only files
whose own metadata says CC0 or public domain. Writes the photos (at most
1024 px) and sources.md (file page, author, licence) to the output folder.
Run by .github/workflows/fixtures.yml; a person checks them before they go
to Tests/Fixtures."""
import json, os, sys, time, urllib.error, urllib.parse, urllib.request

API = "https://commons.wikimedia.org/w/api.php"
UA = {"User-Agent": "isolina-ci-fixtures/1.0 (test photos)"}
WANTED = [
    ("dog-small", "chihuahua dog"), ("dog-large", "golden retriever dog"), ("dog-black", "black labrador dog"),
    ("cat-black", "black cat"), ("rabbit", "domestic rabbit"), ("hamster", "hamster"),
    ("guinea-pig", "guinea pig"), ("bird-small", "budgerigar"), ("parrot", "parrot"),
    ("turtle", "tortoise"), ("chicken", "hen chicken"), ("fish", "goldfish"),
    ("lizard", "gecko"), ("horse", "horse"), ("cat-dog", "cat and dog"),
]
OK = ("cc0", "public domain", "pd", "cc-zero")

def fetch(url):
    """Politely: a pause before each request, and longer ones after 429."""
    for wait in (2, 10, 30, 60):
        time.sleep(wait)
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code != 429:
                raise
    raise RuntimeError("still 429: " + url)

def get(params):
    """Retries while Commons search says it is too busy."""
    for wait in (0, 20, 60):
        time.sleep(wait)
        data = json.loads(fetch(API + "?" + urllib.parse.urlencode(params)))
        if data.get("error", {}).get("code") != "cirrussearch-too-busy-error":
            return data
    return data

def search(query):
    """The first big enough JPEG/PNG whose metadata says CC0 or public domain."""
    for extra in ("hastemplate:Cc-zero", "hastemplate:PD-self", ""):
        data = get({"action": "query", "format": "json", "generator": "search",
                    "gsrsearch": f"{query} filetype:bitmap {extra}".strip(), "gsrnamespace": 6,
                    "gsrlimit": 20, "prop": "imageinfo", "iiprop": "url|extmetadata|size|mime",
                    "iiurlwidth": 1024})
        pages = sorted(data.get("query", {}).get("pages", {}).values(), key=lambda p: p.get("index", 0))
        print(f"  {query!r} {extra!r}: {len(pages)} results;", ", ".join(
            f"{(p.get('imageinfo') or [{}])[0].get('extmetadata', {}).get('LicenseShortName', {}).get('value', '?')}"
            f"/{(p.get('imageinfo') or [{}])[0].get('width', 0)}" for p in pages[:6]))
        if "error" in data or "warnings" in data:
            print("  api:", json.dumps(data.get("error") or data.get("warnings"))[:300])
        for p in pages:
            info = (p.get("imageinfo") or [{}])[0]
            meta = info.get("extmetadata", {})
            lic = meta.get("LicenseShortName", {}).get("value", "")
            if not lic.lower().startswith(OK) or info.get("width", 0) < 600:
                continue
            if info.get("mime") not in ("image/jpeg", "image/png") or not info.get("thumburl"):
                print("  skip:", info.get("mime"), info.get("thumburl", "")[-60:])
                continue
            return (p["title"], info, lic, meta)
    return None

def main(out):
    os.makedirs(out, exist_ok=True)
    rows = []
    for name, query in WANTED:
        found = None
        try:
            found = search(query)
        except Exception as e:
            print(name, "search failed:", e)
        if not found:
            rows.append(f"| `{name}` | nessuna foto CC0 trovata per \"{query}\" | |")
            continue
        title, info, lic, meta = found
        ext = ".png" if info["mime"] == "image/png" else ".jpg"
        try:
            data = fetch(info["thumburl"])
        except Exception as e:
            rows.append(f"| `{name}` | download fallito ({e}) | |")
            continue
        with open(os.path.join(out, name + ext), "wb") as f:
            f.write(data)
        artist = meta.get("Artist", {}).get("value", "?").replace("|", "/").replace("\n", " ")[:200]
        rows.append(f"| `{name}{ext}` | [{title}]({info.get('descriptionurl', '')}), {artist} | {lic} |")
        print(name, title, lic)
    with open(os.path.join(out, "sources.md"), "w") as f:
        f.write("| File | Fonte | Licenza |\n| --- | --- | --- |\n" + "\n".join(rows) + "\n")

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "fixtures")
