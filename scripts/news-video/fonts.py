"""Inline the Google fonts the compositions use (latin + latin-ext woff2 as data URLs) so renders are hermetic."""
import base64, re, sys, urllib.request
URL = ("https://fonts.googleapis.com/css2?family=Source+Serif+4:opsz,wght@8..60,600;8..60,700"
       "&family=Inter:wght@400;500;600;700;800&family=IBM+Plex+Mono:wght@500;600&display=block")
UA = {"User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Safari/537.36"}
css = urllib.request.urlopen(urllib.request.Request(URL, headers=UA)).read().decode()
out = []
for subset, block in re.findall(r"/\* ([\w-]+) \*/\s*(@font-face \{.*?\})", css, re.S):
    if subset not in ("latin", "latin-ext"):
        continue
    src = re.search(r"url\((.*?)\)", block).group(1)
    data = base64.b64encode(urllib.request.urlopen(src).read()).decode()
    out.append(block.replace(src, "data:font/woff2;base64," + data))
open(sys.argv[1], "w").write("\n".join(out))
