#!/usr/bin/env python3
"""Create a verified, disposable AirQuickCore source tree with the zh-Hans patch."""
from __future__ import annotations

import argparse
import hashlib
import json
import plistlib
import sys
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
CORE_COMMIT = "f3392323a2dd6b22b4d3e4a4f4995617486ed374"
ARCHIVE_ROOT = f"AirQuickCore-{CORE_COMMIT}"
ARCHIVE_SHA256 = "b54774be882a45a60efb7e43d8b4eb6426a900a252449ddef9a241154f29af30"
ARCHIVE_URL = f"https://github.com/yyyywaiwai/AirQuickCore/archive/{CORE_COMMIT}.zip"
PATCH = ROOT / "localization/AirQuickCore-zh-Hans.patch"
STRINGS = ROOT / "localization/AirQuickCore-zh-Hans.strings"


def project_path(value: str) -> Path:
    path = (ROOT / value).resolve()
    if path != ROOT and ROOT not in path.parents:
        raise ValueError("input and output paths must stay inside the project")
    return path


def extract_checked(archive: Path, destination: Path) -> Path:
    with zipfile.ZipFile(archive) as source:
        roots = {PurePosixPath(item.filename).parts[0] for item in source.infolist() if item.filename}
        if roots != {ARCHIVE_ROOT}:
            raise ValueError(f"archive root mismatch: {sorted(roots)}")
        for item in source.infolist():
            relative = PurePosixPath(item.filename)
            mode = item.external_attr >> 16
            file_type = mode & 0o170000
            if relative.is_absolute() or ".." in relative.parts or file_type not in (0, 0o040000, 0o100000):
                raise ValueError(f"unsafe archive entry: {item.filename}")
            target = destination.joinpath(*relative.parts)
            if item.is_dir():
                target.mkdir(parents=True, exist_ok=True)
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            with source.open(item) as src, target.open("xb") as dst:
                shutil.copyfileobj(src, dst)
            # 保留归档的可执行标志，但不继承 setuid/setgid 等特殊权限。
            target.chmod(0o755 if mode & 0o111 else 0o644)
    return destination / ARCHIVE_ROOT


def audit_strings(core: Path) -> dict[str, int]:
    bridge = (core / "Sources/AirQuickCore/AQNearbyBridge.swift").read_text(encoding="utf-8")
    section = bridge.split("func AQSafeIncomingError", 1)[1].split("// Linearizes", 1)[0]
    codes = set(re.findall(r'return\s+"([a-z][a-z0-9_]*)"', section))
    text = (core / "Sources/AirQuickCore/Resources/zh-Hans.lproj/AirQuickCore.strings").read_text(encoding="utf-8")
    entries = re.findall(r'^"([^"\n]+)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;', text, re.MULTILINE)
    keys = [key for key, _ in entries]
    duplicates = sorted(key for key in set(keys) if keys.count(key) > 1)
    expected = {f"error.{code}" for code in codes}
    expected.update({"outgoing_invalid_content", "outgoing_device_unavailable"})
    missing = sorted(expected - set(keys))
    empty = sorted(key for key, value in entries if not value.strip())
    if duplicates or missing or empty:
        raise ValueError(f"Strings audit failed: duplicates={duplicates}, missing={missing}, empty={empty}")
    return {"stableErrorCodes": len(codes), "localizedEntries": len(entries)}


def string_table(path: Path) -> dict[str, str]:
    data = path.read_bytes()
    if data.startswith((b"bplist", b"<?xml")):
        values = plistlib.loads(data)
    else:
        text = data.decode("utf-16" if data.startswith((b"\xff\xfe", b"\xfe\xff")) else "utf-8-sig")
        values = dict(re.findall(r'^"([^"\n]+)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;', text, re.MULTILINE))
    if not isinstance(values, dict) or not values:
        raise ValueError("中文字符串表为空或格式无效")
    return values


def verify_source(core: Path) -> None:
    manifest = json.loads((core / "AIRQUICKCORE-ZH-HANS-MANIFEST.json").read_text(encoding="utf-8"))
    if manifest.get("commit") != CORE_COMMIT or manifest.get("archiveSHA256") != ARCHIVE_SHA256:
        raise ValueError("Core 源码 manifest 不属于固定归档")
    resource = core / "Sources/AirQuickCore/Resources/zh-Hans.lproj/AirQuickCore.strings"
    if resource.read_bytes() != STRINGS.read_bytes():
        raise ValueError("Core 源码缺失中文资源或与仓库资源不一致")
    subprocess.run(["git", "apply", "--reverse", "--check", "-p1",
                    f"--directory={core.relative_to(ROOT).as_posix()}", PATCH.relative_to(ROOT).as_posix()],
                   cwd=ROOT, check=True, capture_output=True)
    print(f"中文 Core 源码校验通过：{audit_strings(core)}")


def verify_framework(framework: Path) -> None:
    resource = framework / "zh-Hans.lproj/AirQuickCore.strings"
    if string_table(resource) != string_table(STRINGS):
        raise ValueError("framework 缺失中文资源或内容与固定资源不一致")
    if not (framework / "AirQuickCore").is_file() or not (framework / "Info.plist").is_file():
        raise ValueError("framework 二进制或 Info.plist 缺失")
    print("中文 Core framework 资源校验通过")


def main() -> None:
    if len(sys.argv) == 3 and sys.argv[1] == "--verify-strings":
        if string_table(Path(sys.argv[2])) != string_table(STRINGS):
            raise ValueError("安装包 Core 中文资源与仓库不一致")
        print("Core 中文字符串表校验通过")
        return
    if len(sys.argv) == 3 and sys.argv[1] == "--verify-source":
        verify_source(project_path(sys.argv[2]))
        return
    if len(sys.argv) == 3 and sys.argv[1] == "--verify-framework":
        verify_framework(Path(sys.argv[2]))
        return
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", help="project-relative verified source archive")
    parser.add_argument("output", help="new project-relative directory for the prepared source tree")
    args = parser.parse_args()

    archive = project_path(args.archive)
    output = project_path(args.output)
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    if digest != ARCHIVE_SHA256:
        raise SystemExit(f"archive SHA-256 mismatch: expected {ARCHIVE_SHA256}, got {digest}")
    if output.exists():
        raise SystemExit(f"output already exists: {output.relative_to(ROOT)}")
    output.parent.mkdir(parents=True, exist_ok=True)

    stage = Path(tempfile.mkdtemp(prefix=".airquickcore-stage-", dir=output.parent))
    try:
        core = extract_checked(archive, stage)
        relative_stage_core = core.relative_to(ROOT).as_posix()
        patch_path = PATCH.relative_to(ROOT).as_posix()
        subprocess.run(["git", "apply", "--check", "-p1", f"--directory={relative_stage_core}", patch_path], cwd=ROOT, check=True)
        subprocess.run(["git", "apply", "-p1", f"--directory={relative_stage_core}", patch_path], cwd=ROOT, check=True)

        resource = core / "Sources/AirQuickCore/Resources/zh-Hans.lproj/AirQuickCore.strings"
        resource.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(STRINGS, resource)
        audit = audit_strings(core)

        manifest = {
            "repository": "yyyywaiwai/AirQuickCore",
            "commit": CORE_COMMIT,
            "archiveURL": ARCHIVE_URL,
            "archiveSHA256": digest,
            "appliedPatch": "AirQuickCore-zh-Hans.patch",
            "strings": "AirQuickCore-zh-Hans.strings",
            "stringsAudit": audit,
        }
        (core / "AIRQUICKCORE-ZH-HANS-MANIFEST.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )
        core.rename(output)
    except BaseException:
        if stage.exists() and stage.is_dir() and stage.parent == output.parent:
            shutil.rmtree(stage)
        raise
    else:
        if stage.exists() and stage.is_dir() and stage.parent == output.parent:
            shutil.rmtree(stage)
    print(f"Prepared {output.relative_to(ROOT)} at {CORE_COMMIT}; Strings audit: {audit}")


if __name__ == "__main__":
    main()
