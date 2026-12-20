"""Verify a committed Railroaded snapshot and publish its filtered archives."""
import argparse
import os
import hashlib
import io
from itertools import product
import json
from pathlib import Path
import re
import struct
import subprocess
import zipfile
import zlib

ROOT = Path(__file__).resolve().parents[1]
MOD = "Contents/mods/AceProjectRailroaded/"
MEDIA = MOD + "42/media/"
JAR = MEDIA + "java/AcesRailroaded.jar"
RUNTIME = {
    *(MOD + f"{layout}/{name}" for layout in ("42", "common")
      for name in ("mod.info", "icon.png", "poster.png")),
    MOD + "common/info.license", JAR,
    *(MEDIA + "lua/" + name for name in (
        "client/AcesRailCargoClient.lua", "client/AcesRailCargoVisual.lua", "server/AcesRailCargoServer.lua",
        "shared/AcesRailCargo.lua", "shared/AcesRailCargoAnimal.lua", "shared/AcesRailCargoAuthority.lua",
        "shared/AcesRailCargoStorage.lua",
        "shared/AcesRailRealUSADisplay.lua",
        "shared/AcesRailWorkshopAircraft.lua", "shared/AcesRailWorkshopAircraftParked.lua",
    )),
    *(MEDIA + f"lua/shared/Translate/{locale}/{name}" for locale in ("CN", "EN", "RU")
      for name in ("IG_UI.json", "Sandbox.json")),
    *(MEDIA + f"models_X/AcesRail/{name}.fbx" for name in ("AcesRailFlatcar", "AcesRailFlatcarAircraft")),
    *(MEDIA + f"models_X/AcesRailLoad{code}Ties.x" for code in "EHMNPSU"),
    *(MEDIA + f"models_X/AcesRailLoad{code}Rack.x" for code in "MNSU"),
    *(MEDIA + f"models_X/AcesRailLoadRafalePacked{suffix}.x" for suffix in ("", "Ties")),
    *(MEDIA + f"models_X/AcesRailLoad{code}{suffix}.x" for code in ("FA", "FP") for suffix in ("", "Ties")),
    *(MEDIA + f"models_X/AcesRailWorkshopTiedowns{name}.x" for name in (
        "AirBuzzSparrow", "BlackHawk", "Chinook", "Gyrocopter", "HomemadeGyro", "LittleBird",
        "LV93BusinessJet", "NyxHellcat", "NyxHummingbird", "NyxOrca", "ScrapMinicopter", "UH1",
    )),
    MEDIA + "sandbox-options.txt", MEDIA + "scripts/AcesRailCargoModel.txt",
    MEDIA + "textures/AcesRailFlatcar.png", MEDIA + "textures/AcesRailCargoHardware.png",
    MEDIA + "textures/Vehicles/AcesRailRafalePacked.png",
    MEDIA + "textures/Vehicles/AcesRailF16Options.png",
}
for plane, left, right in product(range(3), repeat=3):
    mask = f"{plane}{left}{right}"
    name = {"000": "AcesRailFlatcar", "100": "AcesRailFlatcarLoaded"}.get(mask, "AcesRailFlatcarCargo" + mask)
    RUNTIME.add(MEDIA + f"textures/Body/{name}.png")
    if plane:
        RUNTIME.add(MEDIA + f"textures/Body/AcesRailFlatcarReverse{mask}.png")
        RUNTIME.add(MEDIA + f"textures/Body/AcesRailFlatcarCrated{mask}.png")
        RUNTIME.add(MEDIA + f"textures/Body/AcesRailFlatcarRafale{mask}.png")
        RUNTIME.add(MEDIA + f"textures/Body/AcesRailFlatcarRafaleReverse{mask}.png")
    else:
        RUNTIME.add(MEDIA + f"textures/Body/AcesRailFlatcarPacked{mask}.png")

SOURCE = {
    "README.md", "CHANGELOG.txt", "CONTRIBUTORS.md", "src/java/aces/railroaded/AircraftRailCargo.java",
    *(f"docs/wiki/{page}.md" for page in ("Home", "Transport", "Troubleshooting")),
    "tools/Build-Java.ps1", "tools/build-rail-flatcar.py",
    "tools/build-transport-visuals.py", "tools/build-packed-rafale.py",
    "tools/build-f16-options.py",
    "workshop.txt", "workshop/localizations.json", "workshop/changelog.txt",
    *(f"workshop/descriptions/{language}.txt" for language in ("english", "russian", "schinese")),
} | {name for name in RUNTIME if Path(name).suffix in {".lua", ".json", ".info", ".license", ".txt"}}
TRACKED = RUNTIME | SOURCE | {
    ".gitignore", ".github/workflows/release.yml", "tests/test_release.py",
    "tools/github_release.py", "preview.png",
}
PNG_CHUNKS = {b"IHDR", b"sRGB", b"gAMA", b"cHRM", b"cICP", b"iCCP", b"pHYs", b"IDAT",
              b"IEND", b"PLTE", b"tRNS"}
JAR_CLASSES = {"aces/railroaded/AircraftRailCargo" + tail + ".class"
               for tail in ("", "$Cargo", "$Footprint", "$Manifest", "$Transfer", "$Phase")}
PRIVATE_MARKER = re.compile(
    rb"[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}|"
    rb"[a-z]:[\\/](?:users|steamlibrary|program files|desktop|appdata)[\\/]|"
    rb"/(?:users|home)/[\w.-]+/|\.codex[\\/]|"
    rb"gh[pousr]_[a-z0-9]{20,}|github_pat_[a-z0-9_]{20,}|"
    rb"-----begin (?:[a-z]+ )?private key-----", re.IGNORECASE,
)


def git(*args):
    return subprocess.check_output(["git", "-C", str(ROOT), *args])


def scan(name, data):
    if PRIVATE_MARKER.search(data) or PRIVATE_MARKER.search(data.replace(b"\0", b"")):
        raise ValueError(f"Private metadata in {name}")


def audit_png(name, data):
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        offset = 8
        while offset + 12 <= len(data):
            size, kind = struct.unpack_from(">I4s", data, offset)
            end = offset + 12 + size
            if kind not in PNG_CHUNKS or end > len(data):
                break
            payload = data[offset+8:end-4]
            content, crc = data[offset+4:end-4], data[end-4:end]
            if zlib.crc32(content) != struct.unpack(">I", crc)[0]:
                break
            # Compressed pixel bytes can accidentally resemble an email.
            # Scan the registered metadata chunks and the expanded ICC profile.
            if kind != b"IDAT":
                scan(name, payload)
            if kind == b"iCCP":
                profile, compressed = payload.split(b"\0", 1)
                if compressed[0] != 0:
                    break
                scan(name, profile + zlib.decompress(compressed[1:]))
            offset = end
            if kind == b"IEND" and offset == len(data):
                return
    raise ValueError(f"Unexpected PNG metadata or structure: {name}")


def audit_file(name, data):
    if name.endswith(".png"):
        audit_png(name, data)
    else:
        scan(name, data)
    if name == "preview.png" and struct.unpack_from(">II", data, 16) != (256, 256):
        raise ValueError("Workshop preview.png must be exactly 256x256")
    if name == JAR:
        with zipfile.ZipFile(io.BytesIO(data)) as jar:
            members = [entry.filename for entry in jar.infolist() if not entry.is_dir()]
            directories = {entry.filename for entry in jar.infolist() if entry.is_dir()}
            if len(members) != len(JAR_CLASSES) or set(members) != JAR_CLASSES or directories - {"aces/", "aces/railroaded/"}:
                raise ValueError("Unexpected files in the Railroaded JAR")
            for member in members:
                scan(member, jar.read(member))


def audit_paths(paths):
    if set(paths) != TRACKED:
        extra = len(set(paths) - TRACKED)
        missing = len(TRACKED - set(paths))
        raise ValueError(f"Unapproved Git tree: {extra} unexpected and {missing} missing entries")


GITHUB_NOREPLY = re.compile(
    rb"(?:[0-9]+\+)?[a-z0-9]+(?:-[a-z0-9]+)*(?:\[bot\])?@users\.noreply\.github\.com",
    re.IGNORECASE,
)


def audit_commit_emails(line):
    addresses = line.split(b"\t")
    if len(addresses) != 2 or any(addr and not GITHUB_NOREPLY.fullmatch(addr) for addr in addresses):
        raise ValueError("Author and committer emails must be empty or GitHub noreply addresses")


def snapshot(ref):
    head = git("rev-parse", "--verify", ref + "^{commit}").decode().strip()
    # GitHub also exposes its own source archives for the release tag.
    for line in git("log", "--format=%ae%x09%ce", head).splitlines():
        audit_commit_emails(line)
    scan("commit messages", git("log", "--format=%B", head))
    entries = {}
    for raw in git("ls-tree", "-r", "-z", head).split(b"\0"):
        if not raw:
            continue
        header, name = raw.decode("utf-8").split("\t", 1)
        mode, kind, oid = header.split()
        if mode not in ("100644", "100755") or kind != "blob":
            raise ValueError("Git tree contains a symlink or submodule")
        entries[name] = oid
    audit_paths(entries)
    files = {name: git("cat-file", "blob", oid) for name, oid in entries.items()}
    for name, data in files.items():
        audit_file(name, data)
    return head, files


def digest(data):
    return hashlib.sha256(data).hexdigest()


def write_zip(path, entries):
    with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as output:
        for name, data in sorted(entries.items()):
            info = zipfile.ZipInfo(name)
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            output.writestr(info, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=6)
    with zipfile.ZipFile(path) as archive:
        if archive.namelist() != sorted(entries) or archive.testzip():
            raise ValueError("Invalid archive entries or CRC")
        actual = {name: digest(archive.read(name)) for name in archive.namelist()}
    if actual != {name: digest(data) for name, data in entries.items()}:
        raise ValueError("Archive contents differ from the audited commit")
    return actual


def package(head, files, output):
    build = files[MOD + "42/mod.info"]
    version = re.search(rb"(?m)^modversion=([0-9]+\.[0-9]+\.[0-9]+)$", build)
    if not version or files[MOD + "common/mod.info"] != build:
        raise ValueError("Mod versions or metadata differ")
    version = version[1].decode("ascii")
    output.mkdir(parents=True, exist_ok=True)
    stem = f"AceProject-Railroaded-{version}-{head[:12]}"
    runtime, sources = (output / (stem + suffix) for suffix in (".zip", "-sources.zip"))
    hashes = {
        runtime.name: write_zip(runtime, {name: files[name] for name in RUNTIME}),
        sources.name: write_zip(sources, {name: files[name] for name in SOURCE}),
    }
    sums = output / "SHA256SUMS.txt"
    sums.write_text("".join(f"{digest(path.read_bytes())}  {path.name}\n" for path in (runtime, sources)),
                    encoding="ascii")
    manifest = output / "manifest.json"
    manifest.write_text(json.dumps({"commit": head, "version": version, "archives": hashes},
                                  indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"Verified {len(RUNTIME)} runtime files and {len(SOURCE)} source files")
    return version, (runtime, sources, sums, manifest)


def gh(*args):
    return subprocess.run(['gh', *args], check=True, capture_output=True, text=True)


def retirement_candidates(pages):
    """Keep the five most recently published builds plus every positive 50th patch."""
    builds = {}
    for page in pages:
        for item in page:
            match = re.fullmatch(r'v[0-9]+\.[0-9]+\.([0-9]+)-[0-9a-f]{12}', item['tag_name'])
            if not match or item.get('draft') or item.get('prerelease') or not item.get('published_at'):
                continue
            identifier = item['id']
            if type(identifier) is not int or identifier <= 0 or identifier in builds:
                raise ValueError('Invalid or duplicate release ID')
            builds[identifier] = (item, int(match[1]))
    ordered = sorted(builds.values(), key=lambda pair: (pair[0]['published_at'], pair[0]['id']), reverse=True)
    return [item for item, patch in ordered[5:]
            if not item.get('immutable') and not (patch > 0 and patch % 50 == 0)]


def prune_older(release, repo):
    if not re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+', repo):
        raise ValueError('Invalid repository')
    endpoint = f'repos/{repo}/releases'
    current = json.loads(gh('api', endpoint + '/tags/' + release['tag']).stdout)
    if (current['tag_name'] != release['tag'] or current.get('draft') or current.get('prerelease')
            or not current.get('published_at') or not release['assets']):
        raise ValueError('New release is not published; preserving old releases')
    assets = {a['name']: a for a in current['assets']}
    for path in map(Path, release['assets']):
        asset = assets.get(path.name)
        digest = 'sha256:' + hashlib.sha256(path.read_bytes()).hexdigest()
        if not asset or asset.get('digest') != digest or asset.get('size') != path.stat().st_size:
            raise ValueError('New release assets not verified; preserving old releases')
    pages = json.loads(gh('api', '--paginate', '--slurp', endpoint + '?per_page=100').stdout)
    if not any(item['id'] == current['id'] for page in pages for item in page):
        raise ValueError('New release missing from list; preserving old releases')
    deleted = []
    for item in retirement_candidates(pages):
        if item['id'] == current['id'] or item['published_at'] > current['published_at']:
            continue
        # Delete the release and its attached assets only. Keep the Git reference.
        gh('api', '-X', 'DELETE', endpoint + '/' + str(item['id']))
        deleted.append(item['tag_name'])
    print('Retired releases:', deleted)
    return deleted


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--head", default="HEAD")
    parser.add_argument("--output", type=Path, default=ROOT / "build/releases")
    parser.add_argument("--publish", action="store_true")
    parser.add_argument('--prune', action='store_true')
    args = parser.parse_args()
    head, files = snapshot(args.head)
    version, assets = package(head, files, args.output.resolve())
    if args.publish:
        notes = args.output.resolve() / "notes.txt"
        notes.write_bytes(files["workshop/changelog.txt"])
        subprocess.run([
            "gh", "release", "create", f"v{version}-{head[:12]}",
            *(str(path) for path in assets), "--target", head,
            "--title", f"AceProject - Railroaded {version}", "--notes-file", str(notes),
        ], cwd=ROOT, check=True)
        if args.prune:
            prune_older({'tag': f'v{version}-{head[:12]}', 'assets': assets}, os.environ['GITHUB_REPOSITORY'])


if __name__ == "__main__":
    main()
