#!/usr/bin/env python3
"""README parity: English first, German second, same sections and the same command blocks.

Usage: readme-parity.py <README.md>
Prints one PASS/FAIL line per check and exits 1 on any FAIL.
"""
import re
import sys
from pathlib import Path

text = Path(sys.argv[1]).read_text()
lines = text.splitlines()
results = []


def check(name, ok, info=""):
    results.append((name, bool(ok), info))


de_idx = next((i for i, line in enumerate(lines) if line.strip() == "# Deutsch"), None)
en_idx = next((i for i, line in enumerate(lines) if line.strip() == "# Wallpainter"), None)
check("README has a '# Deutsch' part", de_idx is not None)
check("English part comes first", en_idx is not None and de_idx is not None and en_idx < de_idx)
check("language links are at the top", any("(#deutsch)" in line for line in lines[:6]))
check("German part links back to English", de_idx is not None and any("(#wallpainter)" in line for line in lines[de_idx:de_idx + 6]))


def headings(part):
    out, fenced = [], False
    for line in part:
        if line.startswith("```"):
            fenced = not fenced
        elif not fenced and line.startswith("## "):
            out.append(line)
    return out


def blocks(part):
    out, current, lang = [], None, None
    for line in part:
        if line.startswith("```"):
            if current is None:
                current, lang = [], line[3:].strip()
            else:
                out.append((lang, "\n".join(current)))
                current = None
        elif current is not None:
            current.append(line)
    return out


if de_idx is not None:
    en, de = lines[:de_idx], lines[de_idx:]
    check("same number of sections in both parts", len(headings(en)) == len(headings(de)), f"{len(headings(en))} vs {len(headings(de))}")
    keep = ("bash", "markdown", "text")
    be = [b for b in blocks(en) if b[0] in keep]
    bd = [b for b in blocks(de) if b[0] in keep]
    check("same command and rule blocks in the same order", be == bd, f"{len(be)} vs {len(bd)} blocks")
    badge = "buymeacoffee.com/bausi2k"
    check("badge in both parts", badge in "\n".join(en) and badge in "\n".join(de))
    german_words = len(re.findall(r"\b(und|der|die|das|nicht|mit|für)\b", "\n".join(de)))
    check("German part has real German text", german_words > 40)
    check("German part is not shorter than 60 percent of the English part", len("\n".join(de)) > 0.6 * len("\n".join(en)))

for name, ok, info in results:
    print(("PASS " if ok else "FAIL ") + name + ("" if ok else f" -> {info}"))
sys.exit(0 if all(r[1] for r in results) else 1)
