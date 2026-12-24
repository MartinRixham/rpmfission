#!/usr/bin/python3
"""Writes the manifest's lists of vendored dependencies, from MDHero's lockfiles:

    deps.py <MDHero source>

cargo-sources.json, beside this script, has the Rust crates, laid out as
`cargo vendor` does. npm-sources.json has the frontend's npm packages, laid
out as the npm registry is, for the build to serve to pnpm.
"""
import base64
import json
import pathlib
import re
import sys
import tomllib

ARCHES = {"x64": "x86_64", "arm64": "aarch64"}


def cargo(lock):
    sources = []
    for package in tomllib.loads(lock)["package"]:
        if "source" not in package:
            continue  # MDHero itself
        name, version = package["name"], package["version"]
        if package["source"] != "registry+https://github.com/rust-lang/crates.io-index":
            sys.exit(f"{name} {version} is not from crates.io")
        dest = f"cargo/vendor/{name}-{version}"
        sources += [{
            "type": "archive",
            "archive-type": "tar-gzip",
            "url": f"https://static.crates.io/crates/{name}/{name}-{version}.crate",
            "sha256": package["checksum"],
            "dest": dest,
        }, {
            "type": "inline",
            "contents": json.dumps({"package": package["checksum"], "files": {}}),
            "dest": dest,
            "dest-filename": ".cargo-checksum.json",
        }]
    return sources


def npm(lock):
    """The "packages" of pnpm-lock.yaml, whose layout is regular enough to do
    without a YAML parser, which Python does not come with."""
    section = re.search(r"^packages:\n(.*?)^\S", lock, re.M | re.S)[1]
    sources = []
    for entry in re.split(r"^  (?=\S)", section, flags=re.M)[1:]:
        key = re.match(r"'?(@?[^@']+)@([^':]+)'?:\n", entry)
        integrity = re.search(r"^    resolution: \{integrity: sha512-([\w+/=]+)\}$", entry, re.M)
        if not key or not integrity:
            sys.exit(f"Cannot parse this entry of pnpm-lock.yaml:\n{entry}")
        name, version = key.groups()

        # Native packages, of which pnpm installs those for the machine
        def limits(field):
            found = re.search(rf"^    {field}: \[(.*)\]$", entry, re.M)
            return found and re.split(r", *", found[1].replace("'", ""))
        systems, cpus, libcs = limits("os"), limits("cpu"), limits("libc")
        if (systems and "linux" not in systems and not any(s[0] == "!" for s in systems)
                or libcs and "glibc" not in libcs):
            continue
        arches = [arch for cpu, arch in ARCHES.items() if not cpus or cpu in cpus]
        if not arches:
            continue

        base = name.split("/")[-1]
        path = f"{name}/-"
        file = f"{base}-{version}.tgz"
        source = {
            "type": "file",
            "url": f"https://registry.npmjs.org/{path}/{file}",
            "sha512": base64.b64decode(integrity[1]).hex(),
            "dest": f"npm/{path}",
            "dest-filename": file,
        }
        if len(arches) < len(ARCHES):
            source["only-arches"] = arches
        sources.append(source)
    return sources


source, here = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).parent
for name, sources in (("cargo", cargo((source / "src-tauri/Cargo.lock").read_text())),
                      ("npm", npm((source / "pnpm-lock.yaml").read_text()))):
    # A line per source, to keep the files short and their diffs readable
    lines = ",\n".join(json.dumps(entry) for entry in sources)
    (here / f"{name}-sources.json").write_text(f"[\n{lines}\n]\n")
