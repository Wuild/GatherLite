#!/usr/bin/env python3
"""Preview or remove superseded dated Wowhead refresh caches."""

import argparse
from contextlib import ExitStack
import fcntl
from pathlib import Path
import re
import shutil
import sys


CACHE_ROOT = Path(__file__).resolve().parents[1] / ".wowhead-cache"
REFRESH_NAME = re.compile(r"refresh-[0-9]{4}-[0-9]{2}-[0-9]{2}(?:-[0-9]{6})?")
LOCK_NAMES = ("automation-refresh.lock", "scheduled-refresh.lock")


def prune(cache_root, apply=False):
    if not cache_root.exists():
        return []

    with ExitStack() as locks:
        for name in LOCK_NAMES:
            handle = locks.enter_context((cache_root / name).open("a"))
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)

        dated = sorted(
            (path for path in cache_root.iterdir()
             if REFRESH_NAME.fullmatch(path.name) and not path.is_symlink() and path.is_dir()),
            reverse=True,
        )
        expired = dated[2:]
        for path in expired:
            print(f"{'Removing' if apply else 'Would remove'} {path}")
            if apply:
                shutil.rmtree(path)
        return expired


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="Remove older dated caches after keeping the newest two")
    args = parser.parse_args()
    try:
        if not prune(CACHE_ROOT, args.apply):
            print("No older dated refresh caches to remove.")
    except BlockingIOError:
        print("Cleanup skipped because a refresh lock is held.", file=sys.stderr)
        return 1
    except OSError as exc:
        print(f"Cleanup stopped: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
