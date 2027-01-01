#!/usr/bin/python3
"""Writes the manifest's lists of what Meson downloads, from lsc's wraps:

    deps.py <lsc source>

grammar-sources.json, beside this script, has Tree-sitter and its grammars, and
server-sources.json the language servers, each put where Meson looks before it
downloads.
"""
import configparser
import json
import pathlib
import sys

ARCHES = ("x86_64", "aarch64")


def sources(directory, dest):
    found = []
    for path in sorted(directory.glob("*.wrap")):
        wrap = configparser.ConfigParser(interpolation=None)
        wrap.read(path)
        wrap = wrap["wrap-file"]
        source = {
            "type": "file",
            "url": wrap["source_url"],
            "sha256": wrap["source_hash"],
            "dest": dest,
            "dest-filename": wrap["source_filename"],
        }
        arches = [arch for arch in ARCHES if path.stem.endswith(f"-{arch}")]
        if arches:
            source["only-arches"] = arches
        found.append(source)
    if not found:
        sys.exit(f"There are no wraps in {directory}")
    return found


source, here = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).parent
for name, directory in (("grammar", "grammar"), ("server", "language-server/subprojects")):
    entries = sources(source / directory, f"{directory}/packagecache")
    # A line per source, to keep the files short and their diffs readable
    lines = ",\n".join(json.dumps(entry) for entry in entries)
    (here / f"{name}-sources.json").write_text(f"[\n{lines}\n]\n")
