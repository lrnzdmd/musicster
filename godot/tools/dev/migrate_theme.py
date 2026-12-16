#!/usr/bin/env python3
"""Migrate .tscn scenes from inline theme overrides to semantic theme variations.

For every node in the mapping it strips the whole `theme_override_*` block and
replaces it with a single `theme_type_variation`. Afterwards it prunes any
`[sub_resource]` that is no longer referenced.

Run:  python3 tools/migrate_theme.py <scene.tscn> <mapping.json>
The mapping is {"<node name>": "<Variation>", ...}. Nodes not listed keep their
overrides untouched, so a scene can be migrated in passes.
"""
import json
import re
import sys

SUB_RE = re.compile(r'^\[sub_resource ([^\]]+)\]$')
NODE_RE = re.compile(r'^\[node name="([^"]*)"(.*)\]$')
OVERRIDE_RE = re.compile(r'^theme_override_')
# Layout metrics stay inline in the scene: they describe a specific container's
# spacing, not the design system. Everything else (shadow_offset_*, outline_size)
# is styling and must move to the theme.
LAYOUT_CONST_RE = re.compile(
    r'^theme_override_constants/(margin_(left|top|right|bottom)|[hv]_separation|separation)\b')
EXT_RE = re.compile(r'ExtResource\("([^"]+)"\)')
SUBUSE_RE = re.compile(r'SubResource\("([^"]+)"\)')
ID_RE = re.compile(r'id="([^"]+)"')


class Block:
    __slots__ = ("kind", "header", "body")

    def __init__(self, kind, header, body):
        self.kind = kind      # "sub" | "node" | "other"
        self.header = header  # the verbatim header line
        self.body = body


def parse(lines):
    blocks, cur = [], None
    for line in lines:
        if line.startswith("["):
            if cur is not None:
                blocks.append(cur)
            if SUB_RE.match(line):
                cur = Block("sub", line, [])
            elif NODE_RE.match(line):
                cur = Block("node", line, [])
            else:
                cur = Block("other", line, [])
        elif cur is not None:
            cur.body.append(line)
    if cur is not None:
        blocks.append(cur)
    return blocks


def node_name(header):
    return NODE_RE.match(header).group(1)


def node_path(header):
    """Full path of the node inside the scene, built from parent="...""."""
    name = node_name(header)
    m = re.search(r'parent="([^"]*)"', header)
    return "%s/%s" % (m.group(1), name) if m else name


def build_index(blocks):
    """Index nodes by full path, and by plain name only when that name is unique.

    Scenes reuse names like "Margin" or "HBoxContainer" many times, so a mapping
    key must either be a full path or an unambiguous name.
    """
    by_path, by_name = {}, {}
    for blk in blocks:
        if blk.kind != "node":
            continue
        by_path[node_path(blk.header)] = blk
        by_name.setdefault(node_name(blk.header), []).append(blk)
    unique_name = {n: v[0] for n, v in by_name.items() if len(v) == 1}
    return by_path, unique_name, {n: len(v) for n, v in by_name.items()}


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        return 1
    path, mapping_path = sys.argv[1], sys.argv[2]
    with open(path, encoding="utf-8") as fh:
        lines = fh.read().split("\n")
    with open(mapping_path, encoding="utf-8") as fh:
        mapping = json.load(fh)

    blocks = parse(lines)
    by_path, unique_name, name_counts = build_index(blocks)

    # Resolve every mapping key to a node, refusing ambiguous bare names.
    targets, errors = {}, []
    for key, variation in mapping.items():
        blk = by_path.get(key)
        if blk is None and key in unique_name:
            blk = unique_name[key]
        elif blk is None and key in name_counts:
            errors.append("ambiguous node name %r (%d matches) - use the full path"
                          % (key, name_counts[key]))
            continue
        if blk is None:
            errors.append("node %r not found" % key)
            continue
        targets[id(blk)] = (blk, variation)

    if errors:
        for e in errors:
            print("ERROR: %s" % e, file=sys.stderr)
        return 1

    changed = 0
    newly_themed = []
    for blk in blocks:
        entry = targets.get(id(blk))
        if entry is None:
            continue
        variation = entry[1]
        kept, had_override = [], False
        for line in blk.body:
            if OVERRIDE_RE.match(line):
                if LAYOUT_CONST_RE.match(line):
                    kept.append(line)   # layout metric: keep it in the scene
                else:
                    had_override = True
                continue
            if line.startswith("theme_type_variation"):
                continue
            kept.append(line)
        # An explicit mapping key is an explicit intent: apply the role even when the
        # node carried no overrides (e.g. a ScrollContainer that was relying on the
        # engine default and should adopt ScrollFrame).
        insert_at = 0
        for i, line in enumerate(kept):
            if line.startswith(("custom_minimum_size", "layout_mode", "anchors_preset",
                                "offset_", "anchor_", "grow_", "size_flags")):
                insert_at = i
                break
        kept.insert(insert_at, 'theme_type_variation = "%s"' % variation)
        blk.body = kept
        changed += 1
        if not had_override:
            newly_themed.append(node_path(blk.header))

    used = set()
    for blk in blocks:
        if blk.kind == "sub":
            continue
        for line in blk.body:
            used.update(SUBUSE_RE.findall(line))
            used.update(EXT_RE.findall(line))

    pruned = 0
    out = []
    for blk in blocks:
        if blk.kind == "sub":
            # The id lives on the header line, not in the body.
            m = ID_RE.search(blk.header)
            rid = m.group(1) if m else None
            if rid and rid not in used:
                pruned += 1
                continue
        out.append(blk.header)
        out.extend(blk.body)

    text = "\n".join(out)
    # load_steps lives inside the [gd_scene ...] header, never at the start of a line.
    m = re.search(r'load_steps=(\d+)', text)
    if m:
        ext = len(re.findall(r'^\[ext_resource ', text, re.M))
        sub = len(re.findall(r'^\[sub_resource ', text, re.M))
        text = re.sub(r'load_steps=\d+', 'load_steps=%d' % (ext + sub + 1), text, count=1)

    with open(path, "w", encoding="utf-8") as fh:
        fh.write(text)

    print("%s: %d nodes migrated, %d sub_resources pruned" % (path, changed, pruned))
    return 0


if __name__ == "__main__":
    sys.exit(main())