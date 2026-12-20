"""Compare two local source trees with the same compiler on the same host."""
import argparse
import json
from pathlib import Path
import statistics
import subprocess
import tempfile


def measure(tree):
    def run(*args):
        return subprocess.check_output(
            ["zig", "build", "bench", "-j1", *args], cwd=tree, text=True, timeout=180
        )

    if "--json" in (tree / "examples/bench.zig").read_text():
        rows = json.loads(run("--", "--json"))
    else:
        # v0.0.1 checks and warms each workload, then prints one mean.
        rows = {}
        for _ in range(7):
            for line in run().splitlines()[1:]:
                label, _, mean = line.rsplit(None, 2)
                rows.setdefault(label, []).append(int(mean))
    if not rows or any(len(values) != 7 for values in rows.values()):
        raise ValueError("Expected seven samples for each benchmark")
    return rows


def slowdowns(base, candidate):
    old = {key: statistics.median(values) for key, values in base.items()}
    new = {key: statistics.median(values) for key, values in candidate.items()}
    if not old.keys() & new.keys():
        raise ValueError("No matching workloads")
    return {key: new[key] / old[key] - 1 for key in old.keys() & new.keys()
            if old[key] > 0 and 100 * new[key] > 115 * old[key]}


def compare(tree, baseline):
    old = measure(baseline)
    new = measure(tree)
    report = {"baseline": old, "candidate": new}
    suspect = slowdowns(old, new)
    if suspect:
        # Rebuild the sample set in the opposite order to reduce drift.
        new2 = measure(tree)
        old2 = measure(baseline)
        report.update(repeat_baseline=old2, repeat_candidate=new2)
        repeat = slowdowns(old2, new2)
        for key in sorted(suspect):
            print(f"{key} first {suspect[key]:.1%}, reproduced {key in repeat}")
        suspect = {key: repeat[key] for key in suspect if key in repeat}
    return report, suspect


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("base")
    parser.add_argument("--release", action="store_true")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        archive = root / "base.tar"
        subprocess.run(["git", "archive", "-o", archive, args.base], check=True)
        subprocess.run(["tar", "-xf", archive, "-C", root], check=True)
        report, regressions = compare(Path.cwd(), root)
    report["revision"] = args.base
    Path("comparison.json").write_text(json.dumps(report, indent=2))
    for label, delta in regressions.items():
        level = "error" if args.release else "warning"
        print(f"::{level}::{label} slowed by {delta:.1%} on confirmation")
    if regressions and args.release:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
