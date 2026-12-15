"""Write CHANGELOG-LATEST.md: the CurseForge changelog for a release, the CHANGES.md sections newer than the last
version that went out on CurseForge (a version never released rides along with the next).
The last release is found by itself: CurseForge makes a Release of each vX.Y.Z tag pushed to GitHub, so it's the newest
such tag on the `github` remote. Give a version to override that (offline, or to rebuild an old changelog).
Usage: python -I tools/changelog_latest.py [last CurseForge release, e.g. 0.11.0]"""
import pathlib, re, subprocess, sys

root = pathlib.Path(__file__).resolve().parent.parent
text = (root / "CHANGES.md").read_text(encoding="utf-8").replace("\r\n", "\n")
parts = re.split(r"(?m)^(?=## )", text)
sections = [p.rstrip("\n") for p in parts if p.startswith("## ")]
versions = [re.match(r"## (\S+)", s).group(1) for s in sections]


def last_release():
    out = subprocess.run(["git", "ls-remote", "--tags", "github"], cwd=root, capture_output=True, text=True, check=True).stdout
    released = set(re.findall(r"refs/tags/v(\d+\.\d+\.\d+)$", out, re.M))
    # newest released version older than the one being written (after it goes out, the next run starts from it)
    return next(v for v in versions[1:] if v in released)


since = sys.argv[1] if len(sys.argv) > 1 else last_release()
assert since in versions, f"{since} isn't a version in CHANGES.md: {versions}"
keep = sections[:versions.index(since)]
assert keep, f"nothing newer than {since}"
out = f"# SoI - Trailblazer {versions[0]}\n\nWhat's new since {since}. The full history is in CHANGES.md on GitHub.\n\n" + "\n\n".join(keep) + "\n"
(root / "CHANGELOG-LATEST.md").write_text(out, encoding="utf-8", newline="\n")
print(f"CHANGELOG-LATEST.md since {since}: {', '.join(versions[:len(keep)])}")
