#!/usr/bin/env python3
"""Sync local repo docs, git commits, and lore JSON with the Feishu Base.

Usage:
  python tools/sync_feishu.py push-docs   # Sync docs/*.md -> Feishu Base Docx blocks
  python tools/sync_feishu.py push-git    # Append new git commits -> Git 提交与同步日志
  python tools/sync_feishu.py push-lore   # Upsert data/lore/fragments.json -> 魂系碎片叙事表
  python tools/sync_feishu.py pull-lore   # Pull 魂系碎片叙事表 -> data/lore/fragments.json
  python tools/sync_feishu.py all         # Run push-docs + push-lore + push-git
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
CONFIG_PATH = REPO_ROOT / "tools" / "feishu_config.json"
ARTIFACTS_DIR = REPO_ROOT / "artifacts"


def load_config() -> dict:
    return json.loads(CONFIG_PATH.read_text(encoding="utf-8"))


def run_lark(profile: str, args: list[str], extra_cwd: Path = REPO_ROOT) -> dict:
    env = os.environ.copy()
    env["LARKSUITE_CLI_NO_UPDATE_NOTIFIER"] = "1"
    env["LARKSUITE_CLI_NO_SKILLS_NOTIFIER"] = "1"
    cli = shutil.which("lark-cli.cmd") or shutil.which("lark-cli")
    if not cli:
        raise RuntimeError("lark-cli not found in PATH")
    cmd = [cli, "--profile", profile] + args + ["--as", "user", "--format", "json"]
    res = subprocess.run(cmd, cwd=str(extra_cwd), env=env, capture_output=True, text=True, encoding="utf-8")
    if res.returncode != 0:
        raise RuntimeError(f"lark-cli failed (exit {res.returncode}): {' '.join(args)}\nSTDOUT: {res.stdout}\nSTDERR: {res.stderr}")
    data = json.loads(res.stdout)
    if not data.get("ok", False):
        raise RuntimeError(f"lark-cli API error: {json.dumps(data, ensure_ascii=False)}")
    return data


def sanitize_markdown_for_feishu(md_text: str) -> str:
    """Escape bare '<' outside fenced code blocks and inline code so Feishu markdown parser does not treat them as XML."""
    out_lines: list[str] = []
    in_fence = False
    for line in md_text.splitlines():
        if line.lstrip().startswith("```"):
            in_fence = not in_fence
            out_lines.append(line)
            continue
        if in_fence:
            out_lines.append(line)
            continue
        # Preserve inline code spans, escape bare '<' outside them.
        parts = re.split(r"(`[^`]*`)", line)
        for i in range(0, len(parts), 2):
            parts[i] = parts[i].replace("<", r"\<")
        out_lines.append("".join(parts))
    return "\n".join(out_lines) + "\n"


def push_docs(cfg: dict) -> None:
    ARTIFACTS_DIR.mkdir(parents=True, exist_ok=True)
    profile = cfg["profile"]
    targets = list(cfg.get("wiki_docs", [])) + list(cfg.get("docs", []))
    for idx, doc in enumerate(targets):
        src = REPO_ROOT / doc["source_path"]
        if not src.exists():
            print(f"[SKIP] Missing {doc['source_path']}")
            continue
        raw = src.read_text(encoding="utf-8")
        cleaned = sanitize_markdown_for_feishu(raw)
        tmp_rel = f"./artifacts/_sync_{idx}_{doc['key']}.md"
        (REPO_ROOT / tmp_rel).write_text(cleaned, encoding="utf-8")
        run_lark(
            profile,
            [
                "docs",
                "+update",
                "--doc",
                doc["docx_token"],
                "--command",
                "overwrite",
                "--doc-format",
                "markdown",
                "--content",
                f"@{tmp_rel}",
            ],
        )
        print(f"[OK] Synced {doc['source_path']} -> {doc['title']} ({doc['docx_token']})")


def list_all_records(cfg: dict, table_key: str, fields: list[str]) -> list[dict]:
    ARTIFACTS_DIR.mkdir(parents=True, exist_ok=True)
    out_rel = f"./artifacts/_dump_{table_key}.ndjson"
    args = [
        "base",
        "+record-list",
        "--base-token",
        cfg["base_token"],
        "--table-id",
        cfg["tables"][table_key],
        "--format",
        "ndjson",
        "--output",
        out_rel,
        "--overwrite",
    ]
    for f in fields:
        args.extend(["--field-id", f])
    # Note: --format ndjson overrides default json in run_lark, so invoke directly.
    env = os.environ.copy()
    env["LARKSUITE_CLI_NO_UPDATE_NOTIFIER"] = "1"
    env["LARKSUITE_CLI_NO_SKILLS_NOTIFIER"] = "1"
    cli = shutil.which("lark-cli.cmd") or shutil.which("lark-cli")
    cmd = [cli, "--profile", cfg["profile"]] + args + ["--as", "user"]
    res = subprocess.run(cmd, cwd=str(REPO_ROOT), env=env, capture_output=True, text=True, encoding="utf-8")
    if res.returncode != 0:
        raise RuntimeError(f"record-list failed: {res.stdout}\n{res.stderr}")
    rows: list[dict] = []
    out_file = REPO_ROOT / out_rel
    if out_file.exists():
        for line in out_file.read_text(encoding="utf-8").splitlines():
            if line.strip():
                rows.append(json.loads(line))
    return rows


def batch_create(cfg: dict, table_key: str, records: list[dict]) -> None:
    if not records:
        return
    ARTIFACTS_DIR.mkdir(parents=True, exist_ok=True)
    tmp_rel = f"./artifacts/_create_{table_key}.json"
    (REPO_ROOT / tmp_rel).write_text(
        json.dumps({"create_records": records}, ensure_ascii=False), encoding="utf-8"
    )
    run_lark(
        cfg["profile"],
        [
            "base",
            "+record-batch-create",
            "--base-token",
            cfg["base_token"],
            "--table-id",
            cfg["tables"][table_key],
            "--json",
            f"@{tmp_rel}",
        ],
    )


def batch_update(cfg: dict, table_key: str, updates: dict[str, dict]) -> None:
    if not updates:
        return
    ARTIFACTS_DIR.mkdir(parents=True, exist_ok=True)
    tmp_rel = f"./artifacts/_update_{table_key}.json"
    (REPO_ROOT / tmp_rel).write_text(
        json.dumps({"update_records": updates}, ensure_ascii=False), encoding="utf-8"
    )
    run_lark(
        cfg["profile"],
        [
            "base",
            "+record-batch-update",
            "--base-token",
            cfg["base_token"],
            "--table-id",
            cfg["tables"][table_key],
            "--json",
            f"@{tmp_rel}",
        ],
    )


def push_git(cfg: dict, limit: int = 20) -> None:
    existing = list_all_records(cfg, "git_log", ["Commit"])
    seen = {str(r.get("Commit", "")).strip() for r in existing}
    git_res = subprocess.run(
        ["git", "log", f"-n{limit}", "--reverse", "--pretty=format:%h|%ci|%s"],
        cwd=str(REPO_ROOT),
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    if git_res.returncode != 0:
        raise RuntimeError(git_res.stderr)
    to_create: list[dict] = []
    for line in git_res.stdout.splitlines():
        if not line.strip():
            continue
        short_hash, commit_time, subject = line.split("|", 2)
        if short_hash in seen:
            continue
        stat = subprocess.run(
            ["git", "show", "--stat", "--format=", short_hash],
            cwd=str(REPO_ROOT),
            capture_output=True,
            text=True,
            encoding="utf-8",
        ).stdout
        files_changed = max(0, len([ln for ln in stat.splitlines() if "|" in ln]))
        stage_match = re.search(r"\(([^)]+)\)", subject)
        stage_tag = stage_match.group(1) if stage_match else "repo"
        to_create.append(
            {
                "Commit": short_hash,
                "提交时间": commit_time,
                "阶段标签": stage_tag,
                "提交摘要": subject,
                "改动文件数": files_changed,
                "同步说明": "由 tools/sync_feishu.py 自动同步",
            }
        )
    if to_create:
        batch_create(cfg, "git_log", to_create)
        print(f"[OK] Pushed {len(to_create)} git commits to 飞书 Git 提交与同步日志")
    else:
        print("[OK] Git 提交与同步日志已是最新")


def flatten_lore_json(data: dict) -> list[dict]:
    rows: list[dict] = []
    for s in data.get("scrolls", []):
        rows.append(
            {
                "碎片ID": s["id"],
                "分类": ["残卷物语"],
                "关联角色或能力": s.get("bind_ability", ""),
                "标题或表层名号": s.get("title", ""),
                "表层古武文案": s.get("surface_text", ""),
                "暗线裂隙提示": s.get("crack_hint", ""),
                "裂隙真名": "",
            }
        )
    for st in data.get("steles", []):
        rows.append(
            {
                "碎片ID": st["id"],
                "分类": ["古碑铭文"],
                "关联角色或能力": "战场古碑",
                "标题或表层名号": st.get("title", ""),
                "表层古武文案": st.get("surface_text", ""),
                "暗线裂隙提示": st.get("crack_hint", ""),
                "裂隙真名": "",
            }
        )
    for w in data.get("whispers", []):
        rows.append(
            {
                "碎片ID": w["id"],
                "分类": ["敌妖低语"],
                "关联角色或能力": w.get("speaker_tag", ""),
                "标题或表层名号": w.get("speaker_tag", ""),
                "表层古武文案": w.get("text", ""),
                "暗线裂隙提示": "",
                "裂隙真名": "",
            }
        )
    for b in data.get("boss_cracks", []):
        rows.append(
            {
                "碎片ID": b["id"],
                "分类": ["Boss认知裂隙"],
                "关联角色或能力": f"{b.get('boss_id', '')}:phase{b.get('phase', 1)}",
                "标题或表层名号": b.get("surface_name", ""),
                "表层古武文案": b.get("surface_name", ""),
                "暗线裂隙提示": b.get("whisper", ""),
                "裂隙真名": b.get("glitch_true_name", ""),
            }
        )
    return rows


def push_lore(cfg: dict) -> None:
    lore_path = REPO_ROOT / "data" / "lore" / "fragments.json"
    data = json.loads(lore_path.read_text(encoding="utf-8"))
    desired = flatten_lore_json(data)
    existing = list_all_records(cfg, "lore", ["碎片ID"])
    by_id = {str(r.get("碎片ID", "")).strip(): r["record_id"] for r in existing if r.get("碎片ID")}

    to_create: list[dict] = []
    to_update: dict[str, dict] = {}
    for row in desired:
        fid = row["碎片ID"]
        if fid in by_id:
            to_update[by_id[fid]] = row
        else:
            row["审校状态"] = ["待制作人审核"]
            to_create.append(row)
    batch_create(cfg, "lore", to_create)
    batch_update(cfg, "lore", to_update)
    print(f"[OK] Lore synced: created={len(to_create)}, updated={len(to_update)}")


def pull_lore(cfg: dict) -> None:
    fields = ["碎片ID", "分类", "关联角色或能力", "标题或表层名号", "表层古武文案", "暗线裂隙提示", "裂隙真名"]
    rows = list_all_records(cfg, "lore", fields)
    out = {
        "schema_version": 1,
        "guidelines": "WP-B 魂系碎片叙事主数据。表层为苍凉古武江湖，末尾暗藏细思极恐的幻想乡认知异变线索。单条不超过 90 字。",
        "scrolls": [],
        "steles": [],
        "whispers": [],
        "boss_cracks": [],
    }
    for r in rows:
        fid = (r.get("碎片ID") or "").strip()
        if not fid:
            continue
        cat_list = r.get("分类") or []
        cat = cat_list[0] if isinstance(cat_list, list) and cat_list else ""
        if cat == "残卷物语":
            out["scrolls"].append(
                {
                    "id": fid,
                    "bind_ability": r.get("关联角色或能力") or "",
                    "title": r.get("标题或表层名号") or "",
                    "surface_text": r.get("表层古武文案") or "",
                    "crack_hint": r.get("暗线裂隙提示") or "",
                }
            )
        elif cat == "古碑铭文":
            out["steles"].append(
                {
                    "id": fid,
                    "title": r.get("标题或表层名号") or "",
                    "surface_text": r.get("表层古武文案") or "",
                    "crack_hint": r.get("暗线裂隙提示") or "",
                }
            )
        elif cat == "敌妖低语":
            out["whispers"].append(
                {
                    "id": fid,
                    "speaker_tag": r.get("关联角色或能力") or r.get("标题或表层名号") or "",
                    "text": r.get("表层古武文案") or "",
                }
            )
        elif cat == "Boss认知裂隙":
            bind = (r.get("关联角色或能力") or ":phase1").split(":phase")
            boss_id = bind[0]
            phase = int(bind[1]) if len(bind) > 1 and bind[1].isdigit() else 1
            out["boss_cracks"].append(
                {
                    "id": fid,
                    "boss_id": boss_id,
                    "phase": phase,
                    "surface_name": r.get("标题或表层名号") or "",
                    "glitch_true_name": r.get("裂隙真名") or "",
                    "whisper": r.get("暗线裂隙提示") or "",
                }
            )
    lore_path = REPO_ROOT / "data" / "lore" / "fragments.json"
    lore_path.write_text(json.dumps(out, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[OK] Pulled {len(rows)} rows from 飞书 -> data/lore/fragments.json")


def main() -> None:
    parser = argparse.ArgumentParser(description="Sync Touhou Wuxia Survivor repo with Feishu Base")
    parser.add_argument("action", choices=["push-docs", "push-git", "push-lore", "pull-lore", "all"])
    args = parser.parse_args()
    cfg = load_config()
    if args.action == "push-docs":
        push_docs(cfg)
    elif args.action == "push-git":
        push_git(cfg)
    elif args.action == "push-lore":
        push_lore(cfg)
    elif args.action == "pull-lore":
        pull_lore(cfg)
    elif args.action == "all":
        push_docs(cfg)
        push_lore(cfg)
        push_git(cfg)


if __name__ == "__main__":
    main()
