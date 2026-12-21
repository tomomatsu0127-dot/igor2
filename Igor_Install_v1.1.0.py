# -*- coding: utf-8 -*-
"""Igor collection installer 1.1.0. Uses the current saved experiments."""
import argparse
import ctypes
import datetime
import hashlib
import os
import shutil
import stat
import struct
import subprocess
import sys
from pathlib import Path

BASE = Path(__file__).resolve().parent
LATEST = BASE / "Igor_Latest"
SNAPSHOT = BASE / "IGOR_20261216"
CURRENT = {
    "XRD": ("QS_v1.5.2.pxp", "runtime/xrd_workbench_v1.5.2/xrd_main.ipf"),
    "MT": ("MT_QS_v0.2.4.pxp", "MT_Workbench_v0_2_4.ipf"),
    "MH": ("QS-MH_v2.5.1.pxp", "mh_vsm_analyzer_v2.5.1/MH_VSM_Analyzer_v2_5_1.ipf"),
}

def require(condition, message):
    if not condition:
        raise RuntimeError(message)

def sha(p):
    h = hashlib.sha256()
    with p.open("rb") as f:
        for chunk in iter(lambda: f.read(4 * 1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()

def folder(csidl):
    buf = ctypes.create_unicode_buffer(32768)
    require(ctypes.windll.shell32.SHGetFolderPathW(None, csidl, None, 0, buf) == 0, "Windows folder lookup failed")
    return Path(buf.value).resolve()

def hidden(p):
    k = ctypes.windll.kernel32
    a = k.GetFileAttributesW(str(p))
    require(a != -1 and k.SetFileAttributesW(str(p), a | 2), f"Cannot hide {p}")

def check_closed():
    tasks = subprocess.check_output(["tasklist.exe", "/FO", "CSV", "/NH"]).lower()
    require(b'"igor64.exe"' not in tasks and b'"igor.exe"' not in tasks, "Igor Pro を閉じてから実行してください。")

def regular_tree(p):
    require(p.exists(), f"Missing {p}")
    children = []
    pending = [p]
    while pending:
        q = pending.pop()
        info = q.lstat()
        require(not q.is_symlink() and not (getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT), f"Reparse point: {q}")
        require(q.is_file() or q.is_dir(), f"Unexpected entry: {q}")
        children.append(q)
        if q.is_dir():
            pending.extend(q.iterdir())
    return children

def manifest(p):
    return {str(q.relative_to(p)): (q.stat().st_size, sha(q)) for q in regular_tree(p) if q.is_file()}

def copy_verified(src, dst):
    before = manifest(src)
    require(not dst.exists(), f"Destination exists: {dst}")
    dst.parent.mkdir(parents=True, exist_ok=True)
    if src.is_dir():
        shutil.copytree(src, dst)
    else:
        shutil.copy2(src, dst)
    require(manifest(dst) == before == manifest(src), f"Copy verification failed: {src}")
    print(f"照合完了: {src.name}", flush=True)
    return before

def validate_current(src):
    for kind, (exp, ipf) in CURRENT.items():
        pxp = src / kind / exp
        require(pxp.is_file() and (src / kind / ipf).is_file(), f"{kind} の最新版が不足")
        data = pxp.read_bytes()
        i = 0
        matches = 0
        while i < len(data):
            require(i+8 <= len(data), f"Invalid PXP {pxp}")
            k, v, n = struct.unpack_from("<Hhi", data, i)
            j = i+8+n
            require(n >= 0 and j <= len(data), f"Invalid PXP record {pxp}")
            if k == 4:
                startup = data[i+8:j]
                target = Path(ipf).name.encode("ascii")
                matches += int(any(target in line and line.startswith(b"OpenProc") for line in startup.split(b"\r")))
            i = j
        require(matches == 1, f"Procedure reference not found: {pxp}")
        require(sorted(p.name for p in pxp.parent.glob("*.pxp")) == [exp], f"Mixed versions: {pxp.parent}")
        print(f"{kind}: {pxp.name} ({pxp.stat().st_size:,} bytes)", flush=True)

def archived_sources(desktop, documents):
    for name in ("Igor2_XRD", "macro_MT", "mh_vsm_analyzer_v2.5.0",
                 "XRD_Wave_Review_v0.2.0", "XRD_Wave_Review_v0.2.0.zip",
                 "mt_workbench_v0.2.2.lnk", "QS-MH.pxp", "IGOR"):
        p = desktop / name
        if p.exists():
            yield p, "Desktop"
    # Only designated generated-program folders. Recovery and measurement folders are left in place.
    for name in ("igor拡張機能", "igor風"):
        p = documents / name
        if p.exists():
            yield p, "Documents"

def preserve_old(stage):
    arc = stage / "旧版と保管"
    arc.mkdir()
    hidden(arc)
    if SNAPSHOT.exists():
        copy_verified(SNAPSHOT, arc / "20261216_整理済み保管")
    for p in sorted(BASE.glob("mt_workbench_v0.*")):
        if p.is_dir():
            copy_verified(p, arc / "MT_旧配布版" / p.name)
    if (LATEST / "Other").exists():
        copy_verified(LATEST / "Other", arc / "参考資料")
    return arc

def write_guide(stage):
    text = (
        "このフォルダの最新版を利用してください。\n"
        "XRD\\QS_v1.5.2.pxp\nMT\\MT_QS_v0.2.4.pxp\nMH\\QS-MH_v2.5.1.pxp\n"
        "各Experimentの相対参照先を保つため、フォルダごと扱ってください。\n"
        "旧版と資料は隠しフォルダ『旧版と保管』に保存されています。\n"
        "エクスプローラーの表示 > 表示 > 隠しファイルで確認できます。\n"
        "作成時の最新版をコピーし、全ファイルのSHA256を確認しました。\n"
        "移動後のIgorの実機での再読込は未確認です。\n"
    )
    (stage / "START_HERE.txt").write_text(text, encoding="utf-8-sig")

def move_old(src, parent, dst, log):
    # A same-volume rename preserves the complete old path tree; a verified copy
    # is made before moving. Never overwrite or recursively delete.
    require(src.parent.resolve() == parent.resolve() and src.resolve().parent == parent.resolve(), f"Unexpected source: {src}")
    require(dst.resolve().parent == dst.parent.resolve(), f"Unexpected destination: {dst}")
    require(src.drive.lower() == dst.drive.lower(), f"Different drives, left unchanged: {src}")
    before = copy_verified(src, dst)
    require(before == manifest(src), f"Changed source: {src}")
    # Use a second unique archival name for the original. The copy is retained.
    original = dst.with_name(dst.name + ".original")
    require(not original.exists(), f"Archive exists: {original}")
    require(original.resolve().parent == dst.parent.resolve(), f"Unexpected archive: {original}")
    check_closed()
    src.rename(original)
    require(manifest(original) == before, f"Moved verification failed: {original}")
    # The verified copy has the original directory/file name. The renamed original
    # is retained separately so no records are removed.
    log.write(f"{src} -> {original}\n")
    log.flush()
    print(f"退避: {src.name}", flush=True)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", action="store_true")
    parser.add_argument("--test-copy", action="store_true", help="Test copying current files only inside the workspace")
    args = parser.parse_args()
    doc = folder(5)
    desk = folder(16)
    root = doc / "ChatGPT" / "Igor"
    validate_current(LATEST)
    old = list(archived_sources(desk, doc))
    print(f"統合先: {root}")
    for p, area in old:
        print(f"退避対象: {p}")
    if args.preview:
        print("確認のみ。移動・書き込みなし。")
        return
    if args.test_copy:
        stage = BASE / ("Igor_Install_Test_" + datetime.datetime.now().strftime("%Y%m%d_%H%M%S"))
        stage.mkdir()
        for kind in CURRENT:
            copy_verified(LATEST / kind, stage / kind)
        validate_current(stage)
        print("TEST PASS:", stage)
        return
    check_closed()
    require(not root.exists(), f"統合先は既に存在します。上書き防止のため停止: {root}")
    require(root.resolve().is_relative_to(doc.resolve()), root)
    require(not (getattr((doc / "ChatGPT").lstat(), "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT), "ChatGPT folder is a reparse point")
    stage = root.with_name("Igor_準備中_" + datetime.datetime.now().strftime("%Y%m%d_%H%M%S"))
    stage.mkdir()
    try:
        for kind in CURRENT:
            copy_verified(LATEST / kind, stage / kind)
        arc = preserve_old(stage)
        write_guide(stage)
        validate_current(stage)
        check_closed()
        require(not root.exists(), root)
        stage.rename(root)
    except Exception:
        print(f"処理停止。元ファイルは保持されています。確認用: {stage}")
        raise
    arc = root / "旧版と保管"
    issues = []
    with (arc / "退避記録.txt").open("a", encoding="utf-8-sig") as log:
        for src, label in old:
            parent = desk if label == "Desktop" else doc
            try:
                # Old XRD/MH experiment layouts are preserved together under Desktop.
                move_old(src, parent, arc / "元PC" / label / src.name, log)
            except Exception as e:
                issues.append(str(e))
                log.write(f"未退避: {src}: {e}\n");log.flush()
    print(f"最新版配置完了: {root}")
    if issues:
        print("一部の旧版は移動できませんでした。退避記録を確認してください。")
        print("\n".join(issues))
    os.startfile(root)

if __name__ == "__main__":
    try:
        main()
    except Exception:
        import traceback
        traceback.print_exc()
        sys.exit(1)


