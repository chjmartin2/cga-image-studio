"""Record and check local Marty builds against the sole active source checkout."""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tomllib

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "external/martypc"


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def paths(kind: str) -> tuple[Path, Path | None]:
    if kind == "desktop":
        return SOURCE / "target/release/martypc.exe", None
    folder = ROOT / "external/research" / f"{kind}-validation"
    return folder / f"target/release/validate_{kind}.exe", folder


def inputs(kind: str) -> dict:
    source_files = [SOURCE / name for name in ("Cargo.toml", "Cargo.lock", "rust-toolchain.toml")]
    for crate in ("marty_core", "marty_common"):
        directory = SOURCE / "crates/lib" / crate
        source_files += list(directory.rglob("*.rs")) + list(directory.rglob("Cargo.toml"))
    _, folder = paths(kind)
    script = ROOT / "tools" / ("build_martypc.cmd" if kind == "desktop" else f"validate_{kind}.cmd")
    if script.exists():
        source_files.append(script)
    if folder:
        manifest = tomllib.loads((folder / "Cargo.toml").read_text(encoding="utf-8"))
        for crate in ("marty_core", "marty_common"):
            dependency = (folder / manifest["dependencies"][crate]["path"]).resolve()
            if dependency != (SOURCE / "crates/lib" / crate).resolve():
                raise RuntimeError(f"{crate} must come from external/martypc: {dependency}")
        source_files += [folder / "Cargo.toml", folder / "Cargo.lock", folder / "src/main.rs"]
        for suffix in (".rs", ".Cargo.toml"):
            tracked = ROOT / "tools" / f"validate_{kind}{suffix}"
            if tracked.exists():
                source_files.append(tracked)
    records = {path.relative_to(ROOT).as_posix(): sha(path)
               for path in sorted(set(source_files))}
    revision = None
    modifications = {}
    if (SOURCE / ".git").exists():
        revision = subprocess.check_output(
            ["git", "-C", str(SOURCE), "rev-parse", "HEAD"], text=True).strip()
        changed = subprocess.check_output(
            ["git", "-C", str(SOURCE), "diff", "--name-only", "-z", "HEAD", "--"]
        ).decode("utf-8").split("\0")
        modifications = {name: sha(SOURCE / name) if (SOURCE / name).is_file() else None
                         for name in changed if name}
    return {"source": str(SOURCE), "revision": revision,
            "tracked_modifications": modifications, "files": records}


def prepare(kind: str) -> None:
    """Seed a new validator lock from upstream; preserve any superseded lock."""
    _, folder = paths(kind)
    if folder is None:
        return
    for original, copied in (
        (ROOT / "tools" / f"validate_{kind}.rs", folder / "src/main.rs"),
        (ROOT / "tools" / f"validate_{kind}.Cargo.toml", folder / "Cargo.toml"),
    ):
        if original.exists() and sha(original) != sha(copied):
            raise RuntimeError(f"Validator source copy is stale: {copied}")
    upstream = SOURCE / "Cargo.lock"
    stamp = folder / "upstream-lock.sha256"
    current = sha(upstream)
    if not stamp.exists() or stamp.read_text().strip() != current:
        lock = folder / "Cargo.lock"
        if lock.exists():
            saved = folder / f"Cargo.lock.previous-{sha(lock)[:16]}"
            if not saved.exists():
                shutil.copy2(lock, saved)
        shutil.copy2(upstream, lock)
        stamp.write_text(current + "\n")


def require_current_build(kind: str = "imagelock") -> Path:
    exe, _ = paths(kind)
    record = exe.with_suffix(".build.json")
    hint = "tools/build_martypc.cmd" if kind == "desktop" else f"tools/validate_{kind}.cmd --build-only"
    if not exe.is_file() or not record.is_file():
        raise RuntimeError(f"Current Marty build is missing; run {hint}")
    saved = json.loads(record.read_text(encoding="utf-8"))
    if saved["executable_sha256"] != sha(exe) or saved["inputs"] != inputs(kind):
        raise RuntimeError(f"Marty build does not match external/martypc; run {hint}")
    return exe


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("prepare", "record", "check"))
    parser.add_argument("kind", choices=("desktop", "imagelock", "startlock", "vram_read"))
    args = parser.parse_args()
    if args.action == "prepare":
        prepare(args.kind)
    elif args.action == "check":
        print(require_current_build(args.kind))
    else:
        exe, _ = paths(args.kind)
        record = {"built_at_utc": datetime.now(timezone.utc).isoformat(),
                  "executable": str(exe), "executable_sha256": sha(exe),
                  "inputs": inputs(args.kind),
                  "rustc": subprocess.check_output(["rustc", "--version"], text=True).strip()}
        installation = SOURCE / "INSTALLATION.json"
        if installation.exists():
            record["installation"] = json.loads(installation.read_text(encoding="utf-8-sig"))
        exe.with_suffix(".build.json").write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
        print(f"Recorded current Marty build: {exe}")


if __name__ == "__main__":
    main()
