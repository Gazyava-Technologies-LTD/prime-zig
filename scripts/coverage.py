"""Produce a source-only Linux report and a badge from kcov's line counts."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile

source = Path(__file__).resolve().parents[1] / "src"
output = Path(sys.argv[1])
with tempfile.TemporaryDirectory() as work:
    reports = []
    for i, binary in enumerate(sys.argv[2:]):
        report = Path(work) / str(i)
        subprocess.run(["kcov", f"--include-path={source}/", report, binary], check=True)
        reports.append(report)
    subprocess.run(["kcov", "--merge", output, *reports], check=True)

summary = json.loads((output / "kcov-merged/coverage.json").read_text())
if not summary["covered_lines"] or not summary["files"]:
    raise SystemExit("kcov did not record source lines")
for entry in summary["files"]:
    if not Path(entry["file"]).resolve().is_relative_to(source):
        raise SystemExit("Unexpected source " + entry["file"])
percent = summary["percent_covered"]
print(f"Source coverage {percent}%")
(output / "badge.svg").write_text(f'''<svg xmlns="http://www.w3.org/2000/svg" width="148" height="22" role="img" aria-label="coverage {percent}%">
<rect width="148" height="22" fill="#24354c"/><rect x="80" width="68" height="22" fill="#116452"/>
<g fill="white" text-anchor="middle" font-family="sans-serif" font-size="12">
<text x="40" y="15">coverage</text><text x="114" y="15">{percent}%</text></g></svg>
''')
