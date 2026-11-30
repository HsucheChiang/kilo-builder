#!/usr/bin/env python3
"""Unit tests for the decoupled CBM runtime directory.

Run with: python -m unittest discover -s tests -v
"""

import hashlib
import importlib.util
import os
import shutil
import tempfile
import unittest

SCRIPTS = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "kilo-kit",
    "scripts",
)
spec = importlib.util.spec_from_file_location(
    "tpl_core", os.path.join(SCRIPTS, "tpl_core.py")
)
tpl_core = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tpl_core)


def _short_root():
    """A deliberately short base: POSIX sun_path is only 103 bytes."""
    if os.name == "nt":
        drive = os.path.splitdrive(tempfile.gettempdir())[0]
        return os.path.join(drive + os.sep, "kct%d" % os.getpid())
    return "/tmp/kct%d" % os.getpid()


class RuntimeDirTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="kc-test-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.short = _short_root()
        try:
            os.makedirs(self.short, exist_ok=True)
        except OSError:
            self.short = os.path.join(self.tmp, "kc")
            os.makedirs(self.short, exist_ok=True)
        else:
            self.addCleanup(shutil.rmtree, self.short, True)
        self._saved_is_windows = tpl_core.is_windows
        self._saved_candidates = tpl_core._runtime_candidates
        tpl_core.is_windows = lambda: False
        tpl_core._runtime_candidates = lambda: [
            (self.short, os.path.join(self.short, "kc"))
        ]

    def tearDown(self):
        tpl_core.is_windows = self._saved_is_windows
        tpl_core._runtime_candidates = self._saved_candidates

    def test_deep_path_fits_sun_path(self):
        deep = os.path.join(self.tmp, "a" * 150)
        self.assertGreater(len(deep), 150)
        runtime = tpl_core.cbm_runtime_dir(deep)
        self.assertLessEqual(
            len(runtime.encode("utf-8")) + tpl_core.RUNTIME_SOCKET_RESERVE,
            tpl_core.SUN_PATH_MAX,
        )
        self.assertTrue(os.path.isdir(runtime))
        self.assertFalse(os.path.islink(runtime))
        self.assertEqual(len(os.path.basename(runtime)), 8)
        if hasattr(os, "getuid"):
            self.assertEqual(os.stat(runtime).st_uid, os.getuid())
            self.assertEqual(os.stat(runtime).st_mode & 0o777, 0o700)

    def test_distinct_projects_distinct_dirs(self):
        first = tpl_core.cbm_runtime_dir(os.path.join(self.tmp, "one"))
        second = tpl_core.cbm_runtime_dir(os.path.join(self.tmp, "two"))
        self.assertNotEqual(first, second)

    def test_same_project_stable_dir(self):
        project = os.path.join(self.tmp, "stable")
        self.assertEqual(
            tpl_core.cbm_runtime_dir(project),
            tpl_core.cbm_runtime_dir(project),
        )

    def test_overlong_candidate_falls_back(self):
        long_base = os.path.join(self.short, "x" * 80)
        short_base = os.path.join(self.short, "kc")
        tpl_core._runtime_candidates = lambda: [
            (self.short, long_base),
            (self.short, short_base),
        ]
        runtime = tpl_core.cbm_runtime_dir(os.path.join(self.tmp, "proj"))
        self.assertTrue(runtime.startswith(short_base + os.sep))

    def test_symlink_refused(self):
        base = os.path.join(self.short, "kc")
        os.makedirs(base, exist_ok=True)
        project = os.path.join(self.tmp, "proj")
        digest = hashlib.sha256(
            os.path.realpath(project).encode("utf-8")
        ).hexdigest()[:8]
        leaf = os.path.join(base, digest)
        target = os.path.join(self.tmp, "elsewhere")
        os.makedirs(target, exist_ok=True)
        try:
            os.symlink(target, leaf, target_is_directory=True)
        except (OSError, NotImplementedError):
            self.skipTest("symlinks unavailable")
        with self.assertRaises(tpl_core.ConfigError):
            tpl_core.cbm_runtime_dir(project)

    def test_windows_keeps_project_local(self):
        tpl_core.is_windows = lambda: True
        project = os.path.join(self.tmp, "winproj")
        self.assertEqual(
            tpl_core.cbm_runtime_dir(project),
            os.path.normpath(os.path.join(project, ".kilo-cache", "cbm-rt")),
        )


if __name__ == "__main__":
    unittest.main()
