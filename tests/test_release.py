import importlib.util
from pathlib import Path
import struct
import tempfile
import unittest
import zipfile
import zlib

script = Path(__file__).resolve().parents[1] / "tools/github_release.py"
spec = importlib.util.spec_from_file_location("github_release", script)
release = importlib.util.module_from_spec(spec)
spec.loader.exec_module(release)


class ReleaseTests(unittest.TestCase):
    def test_keep_five_builds_and_milestones(self):
        def build(i, patch, **flags):
            return dict(id=i, tag_name=f'v0.0.{patch}-{i:012x}',
                        published_at=f'2026-11-{i:02d}T12:00:00Z', **flags)
        pages = [[build(1, 50), build(2, 100), build(3, 101), build(4, 150),
                  build(5, 151, immutable=True), build(6, 152), build(7, 200)],
                 [build(i, 202) for i in reversed(range(8, 13))],
                 [build(13, 203, draft=True), build(14, 204, prerelease=True),
                  dict(build(15, 205), tag_name='manual')]]
        self.assertEqual([r['id'] for r in release.retirement_candidates(pages)], [6, 3])
        self.assertEqual(release.retirement_candidates([pages[1]]), [])
        with self.assertRaises(ValueError):
            release.retirement_candidates(pages + [pages[1]])

    def test_commit_emails_allow_empty_and_github_noreply(self):
        domain = b"@users.noreply.github.com"
        for address in (b"", b"pilot" + domain, b"123+test-pilot" + domain, b"42+actions[bot]" + domain):
            release.audit_commit_emails(address + b"\t" + address)
            release.audit_commit_emails(b"\t" + address)
        with self.assertRaisesRegex(ValueError, "Private metadata"):
            release.scan("file", b"pilot" + domain)

    def test_commit_emails_reject_personal_and_lookalike_addresses(self):
        good = b"pilot" + b"@users.noreply.github.com"
        for bad in (b"pilot" + b"@example.invalid", good + b".invalid", b"other@" + good, b"missing"):
            for line in (bad + b"\t" + good, good + b"\t" + bad):
                with self.subTest(line=line), self.assertRaisesRegex(ValueError, "noreply"):
                    release.audit_commit_emails(line)

    def test_unexpected_path_is_rejected_even_with_runtime_extension(self):
        for path in ("private.bundle", release.MEDIA + "lua/shared/backup.lua",
                     release.MEDIA + "textures/Body/workbench.png"):
            with self.subTest(path=path), self.assertRaisesRegex(ValueError, "unexpected"):
                release.audit_paths(release.TRACKED | {path})

    def test_private_markers_are_rejected(self):
        for value in (b"author" + b"@" + b"example.invalid",
                      ("C:" + "/" + "Users" + "/" + "example/mesh").encode("utf-16le"),
                      ("/" + "home" + "/example/mesh").encode()):
            with self.subTest(), self.assertRaisesRegex(ValueError, "Private metadata"):
                release.scan("fixture", value)

    def test_png_exif_is_rejected(self):
        header = b"\x89PNG\r\n\x1a\n"
        exif = b"\0\0\0\0eXIf\0\0\0\0"
        with self.assertRaisesRegex(ValueError, "PNG metadata"):
            release.audit_png("fixture.png", header + exif)

    def test_png_audits_metadata_without_treating_pixels_as_text(self):
        def chunk(kind, data):
            return (struct.pack(">I", len(data)) + kind + data
                    + struct.pack(">I", zlib.crc32(kind + data)))

        pattern = b"user" + b"@" + b"example.invalid"
        header = b"\x89PNG\r\n\x1a\n" + chunk(
            b"IHDR", struct.pack(">IIBBBBB", len(pattern), 1, 8, 0, 0, 0, 0))
        pixels = chunk(b"IDAT", zlib.compress(b"\0" + pattern, 0)) + chunk(b"IEND", b"")
        release.audit_file("fixture.png", header + pixels)
        profile = chunk(b"iCCP", b"profile\0\0" + zlib.compress(pattern))
        with self.assertRaisesRegex(ValueError, "Private metadata"):
            release.audit_file("fixture.png", header + profile + pixels)

    def test_real_packages_and_untracked_work_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            output = Path(tmp)
            (output / "work-file.blend").write_bytes(b"test")
            head, files = release.snapshot("HEAD")
            _, (runtime, sources, _, _) = release.package(head, files, output)
            with zipfile.ZipFile(runtime) as archive:
                self.assertEqual(set(archive.namelist()), release.RUNTIME)
                self.assertNotIn("src/java/aces/railroaded/AircraftRailCargo.java", archive.namelist())
            with zipfile.ZipFile(sources) as archive:
                self.assertEqual(set(archive.namelist()), release.SOURCE)
                self.assertFalse(any(name.endswith(".jar") for name in archive.namelist()))
