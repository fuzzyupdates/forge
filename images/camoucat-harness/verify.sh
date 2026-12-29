#!/usr/bin/env bash
# Import/asset checks + one live about:blank launch. All under the deploy
# posture (read-only, cap-drop, tmpfs); the launch is ~1 min against a
# multi-GB build, so it stays CI-cheap in relative terms.
set -euo pipefail

: "${IMAGE_REF:?IMAGE_REF is required}"
: "${EXPECTED:?EXPECTED is required}"

docker run --rm --read-only --cap-drop ALL --network=none --shm-size=1g \
	--tmpfs /home/harness:uid=1000,gid=1000 \
	--tmpfs /tmp \
	-i -e EXPECTED --entrypoint python "$IMAGE_REF" - <<'PY'
import os
import shutil
from importlib.metadata import version
from pathlib import Path

from harness.main import app

assert app is not None
assert os.getuid() == 1000, os.getuid()
assert os.getgid() == 1000, os.getgid()
assert version("camoucat") == os.environ["EXPECTED"]

cache = Path(os.environ.get("XDG_CACHE_HOME", ""))
assert cache == Path("/opt/camoucat"), cache

# Vendor telemetry must be off at the image level, not just per-launch kwargs:
# a stray Camoucat() must not phone home from this fleet (self-host-only).
assert os.environ.get("CAMOUCAT_TELEMETRY") == "0", os.environ.get("CAMOUCAT_TELEMETRY")

from camoucore.camoucat.pkgman import PKGMAN
from camoucore.camoucat.utils import get_env_vars
from camoucore.fpgen_model import ensure_fpgen_model, fpgen_data_dir, is_pinned
from camoucore.geolocation import GEOIP_DIR, get_mmdb_path

pw_version = PKGMAN.resolved_playwright_version()
assert pw_version is not None and pw_version < (1, 63), pw_version

assert PKGMAN.install_dir == cache / "camoucat"
browser = PKGMAN.browser_path(download_if_missing=False)
executable = Path(PKGMAN.launch_path(browser))
assert executable.is_file(), executable
assert os.access(executable, os.X_OK), executable

# fontconfig files must be BAKED artifacts: paths under the read-only cache,
# one per OS, byte-different content. An is_file() alone is vacuous - the
# call would regenerate into tmpfs and pass anyway.
fc_paths = {}
fc_blobs = {}
for target_os in ("lin", "mac", "win"):
    fontconfig = Path(get_env_vars({}, target_os, path=executable)["FONTCONFIG_FILE"])
    assert fontconfig.is_relative_to(cache), (target_os, fontconfig)
    assert fontconfig.is_file(), (target_os, fontconfig)
    fc_paths[target_os] = fontconfig
    fc_blobs[target_os] = fontconfig.read_bytes()
assert len(set(fc_paths.values())) == 3, fc_paths
assert len(set(fc_blobs.values())) == 3, {k: len(v) for k, v in fc_blobs.items()}

assert GEOIP_DIR == cache / "camoucore" / "geoip"
mmdb = get_mmdb_path()
assert mmdb.is_file(), mmdb

model = fpgen_data_dir()
assert is_pinned(model), model
ensure_fpgen_model(model)

# Presets must be bundled package data, not a runtime download: the rootfs is
# read-only and a preset fetched at launch would fail closed here.
from camoucore.camoucat import fingerprints as _fp
assert Path(_fp.PRESETS_FILE).is_file(), _fp.PRESETS_FILE

xvfb = shutil.which("Xvfb")
setpriv = shutil.which("setpriv")
assert xvfb and os.access(xvfb, os.X_OK), xvfb
assert setpriv and os.access(setpriv, os.X_OK), setpriv

print(f"app={app.__class__.__name__}")
print(f"browser={executable}")
print(f"geoip={mmdb}")
print(f"fpgen={model}")
print(f"xvfb={xvfb}")
PY

# Live launch smoke: the entire read-only hardening of this image exists for
# this moment; asserting it without launching proves nothing. about:blank
# needs no network; timeout bounds CI. One browser, deploy posture.
# -i is load-bearing: python reads the program from stdin; without it the
# container gets an empty program and "passes" in half a second. The outer
# grep fails closed on that exact empty-run shape.
out=$(
	timeout 180 docker run --rm -i --read-only --cap-drop ALL --network=none \
		--shm-size=1g \
		--tmpfs /home/harness:uid=1000,gid=1000 \
		--tmpfs /tmp \
		--entrypoint python "$IMAGE_REF" - <<'PY'
from camoucat.sync_api import Camoucat

# Same tuned kwargs the harness launches with (telemetry off, humanize,
# real-device preset): fakes cannot prove the real constructor accepts them
# or that preset data resolves on the read-only rootfs - this launch can.
with Camoucat(
    headless="virtual",
    telemetry=False,
    humanize=True,
    fingerprint_preset=True,
) as browser:
    page = browser.new_page()
    page.set_default_timeout(60000)
    page.goto("about:blank")
    assert page.url == "about:blank", page.url
print("smoke=launched")
PY
)
printf '%s\n' "$out"
case $out in
*smoke=launched*) ;;
*)
	echo "FAIL  smoke run produced no marker (empty stdin?)"
	exit 1
	;;
esac
