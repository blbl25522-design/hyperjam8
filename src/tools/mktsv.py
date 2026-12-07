# ar.json -> data/ar.tsv for the HyperJamArabic builder (namespace, key, Arabic only: no game text).
import json
d = json.load(open("D:/HJ8/loc/ar.json", encoding="utf-8"))
BS = chr(92)
n = 0
with open("D:/HJ8/repo/HyperJamArabic/data/ar.tsv", "w", encoding="utf-8", newline="\n") as f:
    f.write("# Hyper Jam Arabic translation: namespace<TAB>key<TAB>Arabic text (" + BS + "n = new line)\n")
    for x in d:
        a = x.get("ar")
        if not a:
            continue
        assert BS + "n" not in a and "\t" not in a and "\t" not in x["key"] and "\t" not in x["ns"]
        a = a.replace("\r", BS + "r").replace("\n", BS + "n")
        f.write(x["ns"] + "\t" + x["key"] + "\t" + a + "\n")
        n += 1
print("wrote", n)
