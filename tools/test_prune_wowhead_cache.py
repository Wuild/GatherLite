from contextlib import redirect_stdout
import io
from pathlib import Path
import tempfile
import unittest

try:
    import fcntl
except ImportError:
    raise unittest.SkipTest("Cache cleanup shares POSIX refresh locks") from None

from prune_wowhead_cache import prune


class WowheadCacheCleanupTests(unittest.TestCase):
    def test_preview_and_prune_preserve_recent_and_non_refresh_caches(self):
        with tempfile.TemporaryDirectory() as temp_dir, redirect_stdout(io.StringIO()):
            cache = Path(temp_dir)
            expired = cache / "refresh-2026-11-19"
            expired.mkdir()
            (expired / "1731.html").write_text("cached page")
            kept = [
                cache / "refresh-2026-12-05-102548",
                cache / "refresh-2026-12-06-010600",
                cache / "refresh-2026-11-30-manual",
                cache / "forever",
                cache / "browser-venv",
            ]
            for path in kept:
                path.mkdir()
            link = cache / "refresh-2026-12-07-000000"
            link.symlink_to(kept[3], target_is_directory=True)

            self.assertEqual(prune(cache), [expired])
            self.assertTrue(expired.is_dir())
            self.assertEqual(prune(cache, apply=True), [expired])
            self.assertFalse(expired.exists())
            self.assertTrue(all(path.is_dir() for path in kept))
            self.assertTrue(link.is_symlink())

    def test_cleanup_refuses_while_scheduled_refresh_is_locked(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            cache = Path(temp_dir)
            with (cache / "scheduled-refresh.lock").open("a") as lock:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                with self.assertRaises(BlockingIOError):
                    prune(cache, apply=True)
