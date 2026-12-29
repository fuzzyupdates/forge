#!/usr/bin/env bash
# Import and asset checks only: launching a browser is not a CI-cheap verify.
set -euo pipefail

: "${IMAGE_REF:?IMAGE_REF is required}"
: "${EXPECTED:?EXPECTED is required}"

docker run --rm -i -e EXPECTED --entrypoint python "$IMAGE_REF" - <<'PY'
import os
from importlib.metadata import version
from pathlib import Path

from harness.main import app

assert app is not None
assert version("camoucat") == os.environ["EXPECTED"]

cache = Path(os.environ.get("XDG_CACHE_HOME", ""))
assert cache == Path("/opt/camoucat"), cache

from camoucore.camoucat.pkgman import PKGMAN
from camoucore.fpgen_model import fpgen_data_dir, is_pinned
from camoucore.geolocation import GEOIP_DIR, get_mmdb_path

assert PKGMAN.install_dir == cache / "camoucat"
browser = PKGMAN.browser_path(download_if_missing=False)
executable = Path(PKGMAN.launch_path(browser))
assert executable.is_file(), executable
assert os.access(executable, os.X_OK), executable

assert GEOIP_DIR == cache / "camoucore" / "geoip"
mmdb = get_mmdb_path()
assert mmdb.is_file(), mmdb

model = fpgen_data_dir()
assert is_pinned(model), model

print(f"app={app.__class__.__name__}")
print(f"browser={executable}")
print(f"geoip={mmdb}")
print(f"fpgen={model}")
PY
