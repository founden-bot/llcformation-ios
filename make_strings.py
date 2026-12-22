"""Writes Resources/<language>.lproj from store/words/<language>.json, which are the Android app's words (founden-bot/llcformation-android,
store/i18n). A language with a missing or extra key, or one that drops a value, stops it."""
import json, os, re
HERE = os.path.dirname(os.path.abspath(__file__)); NAMES = {"zh": "zh-Hans"}
en = json.load(open(f"{HERE}/store/words/en.json"))["strings"]
q = lambda s: '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'
for f in sorted(os.listdir(f"{HERE}/store/words")):
    lang = f[:-5]; words = json.load(open(f"{HERE}/store/words/{f}"))["strings"]
    assert set(words) == set(en), (lang, set(words) ^ set(en))
    for k, v in words.items(): assert sorted(re.findall(r"%\d\$s", v)) == sorted(re.findall(r"%\d\$s", en[k])), (lang, k)
    out = f"{HERE}/Resources/{NAMES.get(lang, lang)}.lproj"; os.makedirs(out, exist_ok=True)
    open(f"{out}/Localizable.strings", "w").write("".join(f"{q(k)} = {q(v)};\n" for k, v in words.items()))
    open(f"{out}/InfoPlist.strings", "w").write(f"CFBundleDisplayName = {q(words['launcher_name'])};\n")
print(len(os.listdir(f"{HERE}/store/words")), "languages,", len(en), "texts")
