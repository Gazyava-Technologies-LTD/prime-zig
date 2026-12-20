"""Add optional coverage and benchmark data to an already built site."""
import json
from pathlib import Path
import shutil
import subprocess
import sys

out = Path("zig-out")
site = out / "site"
coverage = out / "coverage"
for asset in ["badge.svg", "kcov-merged/index.html", "kcov-merged/coverage.json"]:
    if not (coverage / asset).stat().st_size:
        raise SystemExit(f"Empty coverage asset {asset}")
shutil.copytree(coverage, site / "coverage", dirs_exist_ok=True)
report = {
    "revision": subprocess.check_output(["git", "rev-parse", "--short=8", "HEAD"], text=True).strip(),
    "comparison": json.loads(Path(sys.argv[1]).read_text()),
    "gmp": json.loads((out / "gmp.json").read_text()),
}
(site / "reports.json").write_text(json.dumps(report))
