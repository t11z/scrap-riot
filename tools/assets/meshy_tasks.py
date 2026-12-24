"""Writes assets/meshy/tasks.tsv: one line for every generation whose result
is kept in assets/meshy, taken from the result records the Meshy tool left
beside the files (not in the repository because they hold short-lived
download links). No link goes into the table.

A picture has one record, meta.json. A detailed model is made in two steps
and has two: meta_mesh.json for its shape and meta_skin.json for its
textures.

    python -I tools/assets/meshy_tasks.py
"""
import datetime
import glob
import json
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "meshy")
COLUMNS = ["folder", "kind", "task", "made", "credits", "model", "texture_model", "faces", "from_task", "prompt"]


def record(folder: str, name: str) -> dict:
    path = os.path.join(ROOT, folder, name)
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        found = json.load(f)
    found = found.get("result", found)
    return found.get("task", found)


def line(folder: str, task: dict, source: str = "") -> list:
    given = task.get("input") or {}
    out = task.get("output") or {}
    made = datetime.datetime.fromtimestamp(task["created_at"] / 1000, datetime.timezone.utc)
    return [
        folder,
        task["type"],
        task["id"],
        made.strftime("%Y-%m-%d %H:%M"),
        str(task.get("consumed_credits") or 0),
        given.get("ai_model") or "",
        given.get("texture_model") or "",
        str(out.get("face_count") or ""),
        source or given.get("input_task_id") or given.get("rig_task_id") or "",
        " ".join((given.get("prompt") or "").split()),
    ]


def main() -> None:
    rows = []
    for path in sorted(glob.glob(os.path.join(ROOT, "*", ""))):
        folder = os.path.basename(os.path.dirname(path))
        whole = record(folder, "meta.json")
        mesh = record(folder, "meta_mesh.json")
        skin = record(folder, "meta_skin.json")
        if whole:
            rows.append(line(folder, whole))
        if mesh:
            rows.append(line(folder, mesh))
        if skin:
            rows.append(line(folder, skin, mesh["id"]))
        if not whole and not mesh:
            print(f"no record: {folder}")
    with open(os.path.join(ROOT, "tasks.tsv"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\t".join(COLUMNS) + "\n")
        for row in rows:
            f.write("\t".join(row) + "\n")
    print(f"{len(rows)} generations, {sum(int(r[4]) for r in rows)} credits")


main()
