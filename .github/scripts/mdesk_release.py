"""Prepare a public MDesk release from Git objects and verified Actions packages."""
import gzip
import hashlib
import io
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import zipfile

REPO = "MAXHONG/mdesk"
WEB = f"https://github.com/{REPO}"
PREFIX = "mdesk-v"
REVIEW = Path(".github/mdesk/reuse-builds.json")
SOURCE_DIR = Path("selected-source")
DESKTOP = {
    f"mdesk-{platform}-{cpu}": ".deb" if platform == "linux" else ".zip"
    for platform in ("macos", "windows", "linux") for cpu in ("arm64", "x64")
}
MOBILE = {
    "mdesk-android-arm64-v8a-debug-signed": ".apk",
    "mdesk-android-armeabi-v7a-debug-signed": ".apk",
    "mdesk-android-x86_64-debug-signed": ".apk",
    "mdesk-ios-arm64-unsigned": ".xcarchive.zip",
}
PACKAGES = {**DESKTOP, **MOBILE}


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def git(root, *args):
    return subprocess.check_output(["git", "-C", str(root), *args])


def sha(data):
    return hashlib.sha256(data).hexdigest()


def review():
    if os.environ["GITHUB_REF_TYPE"] == "tag":
        return None
    require(os.environ["GITHUB_REF"] == "refs/heads/feature/mdesk-1.0", "Unexpected branch")
    data = json.loads(REVIEW.read_text())
    require(data["tag_target"] == "release-commit", "Expected a release metadata commit")
    require(set(data["archives"]) == set(PACKAGES), "Pin every public package")
    require(all(re.fullmatch(r"sha256:[0-9a-f]{64}", d) for d in data["archives"].values()),
            "Invalid artifact digest")
    require(all(type(data[k]) is int and data[k] > 0 for k in ("desktop", "mobile")),
            "Invalid build number")
    return data


def check_release_delta(source, head):
    # A reviewed build may be tagged at a newer release metadata commit only.
    allowed = {
        ".github/mdesk/reuse-builds.json", ".github/mdesk/notes.md",
        ".github/mdesk/notarize.sh",
        ".github/scripts/mdesk_release.py", ".github/workflows/mdesk-release.yml",
        ".github/workflows/mdesk-desktop.yml", ".github/workflows/mdesk-mobile.yml",
        "docs/mdesk-releases.md", "docs/mdesk-1.0.md",
    }
    changed = git(".", "diff", "--no-renames", "--name-only", "-z", source, head).decode()
    for path in changed.split("\0"):
        if path and path not in allowed and not re.fullmatch(r"docs/releases/mdesk-v[0-9a-z.-]+\.md", path):
            raise SystemExit("Application tree differs from the reviewed build. Publish a fresh tag.")


def plan():
    data = review()
    head = git(".", "rev-parse", "HEAD").decode().strip()
    if data:
        tag, source = PREFIX + data["version"], data["source"]
    else:
        tag, source = os.environ["GITHUB_REF_NAME"], head
    require(re.fullmatch(r"mdesk-v(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)"
                         r"(?:-(?:preview|alpha|beta|rc)\.[1-9]\d*)?", tag, re.ASCII),
            "Expected mdesk-vX.Y.Z or mdesk-vX.Y.Z-preview.N (also alpha, beta, rc)")
    require(re.fullmatch("[0-9a-f]{40}", source), "Invalid source commit")
    subprocess.run([sys.executable, "tool/mdesk_compliance.py", "release"], check=True)
    if "-" not in tag[len(PREFIX):]:
        require(not any("debug-signed" in n or "unsigned" in n for n in MOBILE),
                "A stable release requires distribution-signed mobile packages")
    git(".", "merge-base", "--is-ancestor", source, head)
    if data:
        check_release_delta(source, head)
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as output:
        print(f"source={source}\ntag={tag}\nreuse={str(bool(data)).lower()}", file=output)


def archive_source(root, source, path):
    """Include tracked blobs and the gitlink's exact contents. Ignore all local files."""
    require(git(root, "rev-parse", "HEAD").decode().strip() == source, "Wrong source checkout")
    timestamp = int(git(root, "show", "-s", "--format=%ct", source))
    prefix = path.name.removesuffix(".tar.gz")
    members = {}

    def collect(repo, rev, base=""):
        for line in git(repo, "ls-tree", "-r", "-z", rev).split(b"\0"):
            if not line:
                continue
            meta, name = line.split(b"\t", 1)
            mode, kind, oid = meta.decode().split()
            name = base + name.decode()
            require(not name.startswith("/") and ".." not in name.split("/"), "Bad source path")
            if kind == "commit":
                sub = root / name
                require(name == "libs/hbb_common" and
                        git(sub, "rev-parse", "HEAD").decode().strip() == oid, "Submodule mismatch")
                collect(sub, oid, name + "/")
                continue
            require(kind == "blob" and mode in ("100644", "100755", "120000"), "Unknown Git entry")
            members[name] = (repo, mode, oid)

    collect(root, source)
    require("libs/hbb_common/Cargo.toml" in members and "LICENCE" in members, "Missing source")
    processes = {repo: subprocess.Popen(["git", "-C", str(repo), "cat-file", "--batch"],
                                        stdin=subprocess.PIPE, stdout=subprocess.PIPE)
                 for repo in {m[0] for m in members.values()}}
    try:
        with path.open("xb") as file, gzip.GzipFile(fileobj=file, mode="wb", mtime=timestamp,
                                                    filename="", compresslevel=6) as compressed, \
                tarfile.open(fileobj=compressed, mode="w|", format=tarfile.PAX_FORMAT) as tar:
            for name, (repo, mode, oid) in sorted(members.items()):
                process = processes[repo]
                process.stdin.write((oid + "\n").encode())
                process.stdin.flush()
                actual, kind, length = process.stdout.readline().split()
                require(actual.decode() == oid and kind == b"blob", "Unexpected Git object")
                content = process.stdout.read(int(length))
                require(len(content) == int(length) and process.stdout.read(1) == b"\n", "Truncated blob")
                item = tarfile.TarInfo(f"{prefix}/{name}")
                item.mtime = timestamp
                item.mode = int(mode, 8) & 0o777
                if mode == "120000":
                    item.type = tarfile.SYMTYPE
                    item.linkname = content.decode()
                    target = os.path.normpath(os.path.join(os.path.dirname(name), item.linkname))
                    require(not os.path.isabs(target) and not target.startswith(".."), "Unsafe symlink")
                    tar.addfile(item)
                else:
                    item.size = len(content)
                    tar.addfile(item, io.BytesIO(content))
    finally:
        for process in processes.values():
            process.stdin.close()
            process.wait()


def api(endpoint):
    return subprocess.check_output(["gh", "api", f"repos/{REPO}/actions/{endpoint}"])


def builds(data, source):
    runs = [(data["desktop"], DESKTOP, "desktop"), (data["mobile"], MOBILE, "mobile")] if data else [
        (int(os.environ["GITHUB_RUN_ID"]), PACKAGES, "release")]
    for run_id, packages, workflow in runs:
        run = json.loads(api(f"runs/{run_id}"))
        require(run["head_sha"] == source and run["repository"]["full_name"] == REPO and
                run["path"] == f".github/workflows/mdesk-{workflow}.yml" and run["event"] == "push",
                "Unexpected build origin")
        if data:
            require(run["conclusion"] == "success" and run["head_branch"] == "feature/mdesk-1.0",
                    "Only successful reviewed builds are eligible")
        items = json.loads(api(f"runs/{run_id}/artifacts?per_page=100"))["artifacts"]
        for name in packages:
            found = [a for a in items if a["name"] == name and not a["expired"]]
            require(len(found) == 1, f"Expected one artifact named {name}")
            artifact = found[0]
            if data:
                require(artifact["digest"] == data["archives"][name], "Unreviewed archive")
            buf = api(f"artifacts/{int(artifact['id'])}/zip")
            require("sha256:" + sha(buf) == artifact["digest"], "Download digest mismatch")
            yield name, buf


def write_package(folder, source, name, raw):
    filename = name + PACKAGES[name]
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        allowed = {filename, "SOURCE.txt", "LICENCE", "MDesk.md", "SHA256SUMS"}
        require(set(z.namelist()) == allowed and len(z.namelist()) == len(allowed),
                "Unexpected archive contents")
        require(z.read("SOURCE.txt").decode().strip() in (f"{WEB}/commit/{source}", f"{WEB}/tree/{source}"),
                "Source does not match tag")
        body = z.read(filename)
        require(z.read("SHA256SUMS").decode().split() == [sha(body), filename], "Bad inner checksum")
        (folder / filename).write_bytes(body)


def package():
    source, tag = os.environ["SOURCE"], os.environ["TAG"]
    data = review()
    if data:
        require(source == data["source"] and tag == PREFIX + data["version"], "Release plan changed")
    else:
        require(tag == os.environ["GITHUB_REF_NAME"], "Tag changed")
    stage = Path("staging")
    out = stage / "assets"
    out.mkdir(parents=True)
    archive_source(SOURCE_DIR, source, out / f"mdesk-{source[:12]}.tar.gz")
    (out / "LICENCE").write_bytes(git(SOURCE_DIR, "show", f"{source}:LICENCE"))
    for name, raw in builds(data, source):
        write_package(out, source, name, raw)
    require(len(list(out.iterdir())) == 12, "Incomplete release")
    (out / "SHA256SUMS").write_text("".join(
        f"{sha(p.read_bytes())}  {p.name}\n" for p in sorted(out.iterdir())))
    changes = Path("docs/releases", tag + ".md")
    note = changes.read_text().strip() if changes.is_file() else ""
    template = Path(".github/mdesk/notes.md").read_text()
    if data:
        note += ("\n\n安装包对应的提交为 "
                 f"[`{source[:12]}`]({WEB}/commit/{source})，完整源码请下载 "
                 f"[`mdesk-{source[:12]}.tar.gz`]({WEB}/releases/download/{tag}/mdesk-{source[:12]}.tar.gz)。")
    (stage / "notes.md").write_text(template.replace("{{CHANGES}}", note)
                                    .replace("{{SOURCE}}", source).replace("{{TAG}}", tag))


if __name__ == "__main__":
    {"plan": plan, "package": package}[sys.argv[1]]()
