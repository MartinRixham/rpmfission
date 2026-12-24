#!/usr/bin/python3
"""Writes python-deps.json, the manifest's module of Python wheels:

    python-deps.py <TuxTalk source> > python-deps.json

Run it with the Python of the manifest's SDK, whose version picks the wheels,
and network access (see the README). The versions are those of TuxTalk's
poetry.lock. evdev and dbus-python have no wheels, and are in the manifest.
"""
import json
import pathlib
import subprocess
import sys
import tempfile
import tomllib

# The dependencies of tuxtalk-whisper-cpp.patch's pyproject.toml, and what
# builds TuxTalk's own wheel
WANTED = ["onnxruntime", "huggingface-hub", "tqdm", "sounddevice", "numpy", "text2num",
          "poetry-core"]
ARCHES = ["x86_64", "aarch64"]
GLIBC = range(17, 42)


def locked(source):
    """The lock's versions, leaving out packages locked for each of several
    Pythons, of which the newest is the one for the SDK's."""
    versions = {}
    for package in tomllib.loads((source / "poetry.lock").read_text())["package"]:
        versions.setdefault(package["name"], []).append(package["version"])
    return [f"{name}=={max(found, key=lambda v: [int(n) for n in v.split('.') if n.isdigit()])}"
            for name, found in versions.items()]


def wheels(arch, constraints):
    """{file name: (URL, SHA256)} of WANTED and what they need."""
    platforms = [f"--platform=manylinux_2_{minor}_{arch}" for minor in GLIBC]
    report = json.loads(subprocess.run(
        [sys.executable, "-m", "pip", "install", "--quiet", "--dry-run", "--ignore-installed",
         "--target=/nonexistent", "--only-binary=:all:", "--report=-",
         f"--constraint={constraints}", f"--platform=manylinux2014_{arch}", *platforms, *WANTED],
        check=True, stdout=subprocess.PIPE).stdout)
    found = {}
    for package in report["install"]:
        download = package["download_info"]
        url = download["url"]
        found[url.rsplit("/", 1)[1]] = (url, download["archive_info"]["hashes"]["sha256"])
    return found


with tempfile.NamedTemporaryFile("w", suffix=".txt") as constraints:
    constraints.write("\n".join(locked(pathlib.Path(sys.argv[1]))))
    constraints.flush()
    by_arch = {arch: wheels(arch, constraints.name) for arch in ARCHES}

sources = []
for name in sorted(set().union(*by_arch.values())):
    arches = [arch for arch in ARCHES if name in by_arch[arch]]
    url, sha256 = by_arch[arches[0]][name]
    source = {"type": "file", "url": url, "sha256": sha256}
    if arches != ARCHES:
        source["only-arches"] = arches
    sources.append(source)

json.dump({
    "name": "python-deps",
    "buildsystem": "simple",
    # Over the SDK's own packaging, which is not in the runtime
    "build-commands": ["pip3 install --no-index --no-deps --ignore-installed --prefix=/app *.whl"],
    # What TuxTalk does not use, as the published repository has to stay small:
    # commands, tests, tools for models, the transfer that TuxTalk's
    # __init__.py turns off, and what only builds TuxTalk
    "cleanup": ["/bin", "tests", *(f"/lib/python3*/site-packages/{unused}" for unused in (
        "hf_xet*", "numpy/f2py", "onnxruntime/quantization", "onnxruntime/tools",
        "onnxruntime/transformers", "poetry*"))],
    "sources": sources,
}, sys.stdout, indent=2)
print()
