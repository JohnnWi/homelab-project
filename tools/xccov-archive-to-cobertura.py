#!/usr/bin/env python3
"""Converte l'export per-riga di `xcrun xccov view --archive --json`
in XML Cobertura, il formato che Codecov elabora per il flag iOS.

Uso: xccov-archive-to-cobertura.py <archive.json> <output.xml> [prefix]

Il JSON xccov ha la forma:
  {"/percorso/assoluto/File.swift": [{"line": 10, "isExecutable": true,
                                      "executionCount": 3}, ...]}
Solo le righe eseguibili finiscono nel report. `prefix` (di solito
$GITHUB_WORKSPACE) viene tolto dai percorsi per renderli relativi al repo;
i file fuori dal prefisso (header di sistema Xcode) vengono scartati.
"""
import json
import sys
from xml.sax.saxutils import escape


def main() -> int:
    src, out = sys.argv[1], sys.argv[2]
    prefix = sys.argv[3].rstrip("/") + "/" if len(sys.argv) > 3 else ""
    data = json.load(open(src))

    files = {}  # relpath -> list[(lineno, hits)]
    for abspath, lines in data.items():
        if prefix and not abspath.startswith(prefix):
            continue
        rel = abspath[len(prefix):] if prefix else abspath
        entries = [
            (int(e["line"]), int(e.get("executionCount", 0)))
            for e in lines
            if e.get("isExecutable")
        ]
        if entries:
            files[rel] = sorted(entries)

    packages = {}
    for rel, entries in files.items():
        pkg = rel.rsplit("/", 1)[0].replace("/", ".") if "/" in rel else "root"
        packages.setdefault(pkg, []).append((rel, entries))

    total_lines = sum(len(v) for v in files.values())
    total_hits = sum(1 for v in files.values() for _, h in v if h > 0)
    overall = (total_hits / total_lines) if total_lines else 0.0

    out_lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<!DOCTYPE coverage SYSTEM "http://cobertura.sourceforge.net/xml/coverage-04.dtd">',
        f'<coverage line-rate="{overall:.4f}" branch-rate="0" version="1.0" '
        f'timestamp="0" lines-covered="{total_hits}" lines-valid="{total_lines}">',
        "  <sources><source>.</source></sources>",
        "  <packages>",
    ]
    for pkg in sorted(packages):
        pkg_files = packages[pkg]
        p_lines = sum(len(e) for _, e in pkg_files)
        p_hits = sum(1 for _, e in pkg_files for _, h in e if h > 0)
        p_rate = (p_hits / p_lines) if p_lines else 0.0
        out_lines.append(
            f'    <package name="{escape(pkg, {chr(34): "&quot;"})}" '
            f'line-rate="{p_rate:.4f}" branch-rate="0">'
        )
        out_lines.append("      <classes>")
        for rel, entries in sorted(pkg_files):
            f_hits = sum(1 for _, h in entries if h > 0)
            f_rate = (f_hits / len(entries)) if entries else 0.0
            name = rel.rsplit("/", 1)[-1]
            out_lines.append(
                f'        <class name="{escape(name, {chr(34): "&quot;"})}" '
                f'filename="{escape(rel, {chr(34): "&quot;"})}" '
                f'line-rate="{f_rate:.4f}" branch-rate="0">'
            )
            out_lines.append("          <methods/>")
            out_lines.append("          <lines>")
            for lineno, hits in entries:
                out_lines.append(
                    f'            <line number="{lineno}" hits="{hits}"/>'
                )
            out_lines.append("          </lines>")
            out_lines.append("        </class>")
        out_lines.append("      </classes>")
        out_lines.append("    </package>")
    out_lines.append("  </packages>")
    out_lines.append("</coverage>")

    open(out, "w").write("\n".join(out_lines) + "\n")
    print(f"Cobertura: {len(files)} file, {total_lines} righe eseguibili, "
          f"{total_hits} coperte ({overall * 100:.1f}%) -> {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
