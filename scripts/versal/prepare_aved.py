#!/usr/bin/env python3
"""Export upstream AVED firmware/packaging sources and apply local patches."""

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile


MARKER = ".esnet-aved-stage.json"


def git(source, *args, **kwargs):
    return subprocess.run(["git", "-C", str(source), *args], check=True, **kwargs)


def prepare(source, output, patches, design):
    source, output, patches = (Path(p).absolute() for p in (source, output, patches))
    if Path(design).name != design or design in ("", ".", ".."):
        raise ValueError("design must be a directory name")
    if output.is_symlink() or (output.exists() and not (output / MARKER).is_file()):
        raise ValueError(f"refusing to replace an unrecognized staging directory: {output}")
    if output == source or source in output.parents or output in source.parents:
        raise ValueError("staging directory must be separate from the AVED source tree")
    inputs = ["fw/AMC", f"hw/{design}/build_all.sh", f"hw/{design}/fpt"]
    # Never silently build a different firmware source than the developer edited.
    git(source, "diff", "--exit-code", "HEAD", "--", *inputs, stdout=subprocess.DEVNULL)
    revision = git(source, "rev-parse", "HEAD", capture_output=True, text=True).stdout.strip()
    git_dir = git(source, "rev-parse", "--absolute-git-dir", capture_output=True, text=True).stdout.strip()
    series = [line.split("#", 1)[0].strip() for line in (patches / "series").read_text().splitlines()]
    series = [name for name in series if name]
    if not series or len(series) != len(set(series)):
        raise ValueError("patch series must contain unique patch names")
    for name in series:
        if Path(name).name != name or not name.endswith(".patch"):
            raise ValueError(f"invalid patch name: {name}")

    output.parent.mkdir(parents=True, exist_ok=True)
    # Prepare completely before replacing a previous successful staging tree.
    with tempfile.TemporaryDirectory(prefix=".aved-prepare-", dir=output.parent) as temp:
        temp = Path(temp)
        stage = temp / "aved"
        stage.mkdir()
        archive = temp / "upstream.tar"
        with archive.open("wb") as stream:
            git(source, "archive", "--format=tar", "HEAD", *inputs, stdout=stream)
        subprocess.run(["tar", "-xf", str(archive), "-C", str(stage)], check=True)
        manifest = {"upstream_revision": revision, "patches": []}
        for name in series:
            patch = patches / name
            # Explicit work-tree/root avoids discovering the enclosing parent repo.
            command = ["git", f"--git-dir={git_dir}", f"--work-tree={stage}", "apply"]
            subprocess.run([*command, "--check", str(patch)], cwd=stage, check=True)
            subprocess.run([*command, str(patch)], cwd=stage, check=True)
            manifest["patches"].append({"name": name, "sha256": hashlib.sha256(patch.read_bytes()).hexdigest()})
            print(f"Applied AVED patch: {name}", flush=True)
        (stage / MARKER).write_text(json.dumps(manifest, indent=2) + "\n")
        if output.exists():
            shutil.rmtree(output)
        stage.rename(output)
    print(f"Prepared AVED {revision} at {output}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--patches", required=True, type=Path)
    parser.add_argument("--design", required=True)
    args = parser.parse_args()
    try:
        prepare(args.source, args.output, args.patches, args.design)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"ERROR: AVED preparation failed: {error}\n")


if __name__ == "__main__":
    main()
