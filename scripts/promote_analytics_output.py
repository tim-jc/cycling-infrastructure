"""Validate a fresh Analytics render and atomically exchange it with the live tree."""

import ctypes
import os
import stat
import sys
from pathlib import Path


def promote(candidate, live):
    candidate, live = Path(candidate), Path(live)
    if not all(stat.S_ISDIR(path.lstat().st_mode) for path in (candidate, live)):
        raise ValueError("expected real candidate and published directories")
    if candidate.resolve().parent.parent != live.resolve().parent:
        raise ValueError("candidate must be staged under the published directory's parent")
    index = candidate / "index.html"
    if not stat.S_ISREG(index.lstat().st_mode) or not index.stat().st_size:
        raise ValueError("missing nonempty regular index.html")
    assets = candidate / "index_files"
    if not stat.S_ISDIR(assets.lstat().st_mode):
        raise ValueError("missing actual dependency directory")
    found = False
    for root, dirs, files in os.walk(candidate, onerror=lambda error: _raise(error)):
        for name in dirs:
            if not stat.S_ISDIR(Path(root, name).lstat().st_mode):
                raise ValueError("non-directory or symlink in render")
        for name in files:
            if not stat.S_ISREG(Path(root, name).lstat().st_mode):
                raise ValueError("non-regular file or symlink in render")
            found |= assets in Path(root, name).parents
    if not found:
        raise ValueError("empty dependency directory")

    libc = ctypes.CDLL(None, use_errno=True)
    sources = tuple(map(os.fsencode, (candidate, live)))
    if sys.platform == "linux":
        # AT_FDCWD, RENAME_EXCHANGE; no non-atomic fallback.
        result = libc.renameat2(-100, sources[0], -100, sources[1], 2)
    elif sys.platform == "darwin":
        result = libc.renamex_np(*sources, 2)  # RENAME_SWAP
    else:
        raise ValueError("atomic directory exchange unsupported on this system")
    if result:
        error = ctypes.get_errno()
        raise OSError(error, os.strerror(error))


def _raise(error):
    raise error


if __name__ == "__main__":
    try:
        promote(*sys.argv[1:])
    except (OSError, ValueError, AttributeError) as exc:
        sys.exit(f"Analytics output not promoted: {exc}")
