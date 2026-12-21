#!/usr/bin/env python3
"""Test photos for "Create from photo": from Wikimedia Commons, only files
whose own metadata says CC0 or public domain. Writes the photos (at most
1024 px) and sources.md (file page, author, licence) to the output folder.
Run by .github/workflows/fixtures.yml; a person checks them before they go
to Tests/Fixtures."""
import json, os, sys, urllib.parse, urllib.request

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

def get(params):
    url = API + "?" + urllib.parse.urlencode(params)
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30) as r:
        return json.load(r)

def main(out):
    os.makedirs(out, exist_ok=True)
    rows = []
    for name, query in WANTED:
        found = None
        for extra in ("hastemplate:Cc-zero", "hastemplate:PD-self", ""):
            data = get({"action": "query", "format": "json", "generator": "search",
                        "gsrsearch": f"{query} filetype:bitmap {extra}".strip(), "gsrnamespace": 6,
                        "gsrlimit": 20, "prop": "imageinfo", "iiprop": "url|extmetadata|size",
                        "iiurlwidth": 1024})
            pages = sorted(data.get("query", {}).get("pages", {}).values(), key=lambda p: p.get("index", 0))
            for p in pages:
                info = (p.get("imageinfo") or [{}])[0]
                meta = info.get("extmetadata", {})
                lic = meta.get("LicenseShortName", {}).get("value", "")
                if not lic.lower().startswith(OK) or info.get("width", 0) < 600:
                    continue
                if not info.get("thumburl", "").lower().endswith((".jpg", ".jpeg", ".png")):
                    continue
                found = (p["title"], info, lic, meta)
                break
            if found:
                break
        if not found:
            rows.append(f"| `{name}` | nessuna foto CC0 trovata per \"{query}\" | |")
            continue
        title, info, lic, meta = found
        ext = ".png" if info["thumburl"].lower().endswith(".png") else ".jpg"
        req = urllib.request.Request(info["thumburl"], headers=UA)
        with urllib.request.urlopen(req, timeout=60) as r, open(os.path.join(out, name + ext), "wb") as f:
            f.write(r.read())
        artist = meta.get("Artist", {}).get("value", "?").replace("|", "/").replace("\n", " ")[:200]
        rows.append(f"| `{name}{ext}` | [{title}]({info.get('descriptionurl', '')}), {artist} | {lic} |")
        print(name, title, lic)
    with open(os.path.join(out, "sources.md"), "w") as f:
        f.write("| File | Fonte | Licenza |\n| --- | --- | --- |\n" + "\n".join(rows) + "\n")

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "fixtures")
