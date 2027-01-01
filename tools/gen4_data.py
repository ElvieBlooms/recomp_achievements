#!/usr/bin/env python3
# tools/gen4_data.py
"""Build recomp_achievements/data/gen4_hgss.lua from pret/pokeheartgold.

    python3 tools/gen4_data.py <pokeheartgold dir> [a138.narc]

Gen1Recomp's HeartGold and SoulSilver keep pret's flag numbers (the engine
itself tests FLAG_GAME_CLEAR as 0x964, src/core/game4/HallOfFame.lua), its
species numbers (the National Dex) and its item numbers. HeartGold and
SoulSilver share every flag, so one file serves both. It lists:

  trainerFlagBase  TRAINER_FLAG_BASE (trainer n's flag is base + n)
  flags       FLAG_* name -> number, plus TRAINER_* -> its trainer flag
  trainerIds  trainer number -> TRAINER_* name (battle.started gives the number)
  vars        VAR_* name -> number
  species     SPECIES_* (no prefix) -> National Dex number
  itemIds     ITEM_* (no prefix) -> number
  moves       MOVE_* (no prefix) -> number
  maps        map header number -> MAP_* name without the prefix, the names
              the engine gives mods (src/mods/gen4/MapNames.lua)

  johto       National Dex numbers in the Johto Pokédex, in Johto order (only
              with a138.narc from an imported HeartGold or SoulSilver, the list
              the engine's Pokédex reads: src/core/game4/dex/Data.lua)

Only the headers under include/constants are read, so a sparse checkout of
that folder is enough.
"""
# ------------------
import os
import re
import struct
import sys

DEFINE = re.compile(r"^\s*#define\s+([A-Z0-9_]+)\s+(\(?[A-Za-z0-9_+\s]+\)?)\s*(?://.*)?$")


def read_defines(path, prefix, known=None):
    """name -> number for #define <prefix>... lines, following simple aliases."""
    known = dict(known or {})
    out = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = DEFINE.match(line)
            if not m:
                continue
            name, value = m.group(1), m.group(2).strip().strip("()").strip()
            num = None
            try:
                num = int(value, 0)
            except ValueError:
                parts = [p.strip() for p in value.split("+")]
                total = 0
                for p in parts:
                    if p in known:
                        total += known[p]
                    else:
                        try:
                            total += int(p, 0)
                        except ValueError:
                            total = None
                            break
                num = total
            if num is None:
                continue
            known[name] = num
            if name.startswith(prefix):
                out[name] = num
    return out, known


def narc_member(path, index):
    d = open(path, "rb").read()
    if d[:4] != b"NARC":
        raise SystemExit("%s is not a NARC" % path)
    off = struct.unpack_from("<H", d, 12)[0]
    size, count = struct.unpack_from("<II", d, off + 4)
    start, end = struct.unpack_from("<II", d, off + 12 + 8 * index)
    fntb = off + size
    img = fntb + struct.unpack_from("<I", d, fntb + 4)[0] + 8
    return d[img + start:img + end]


def johto_order(path):
    """National Dex numbers by Johto number, from member 0 of a/1/3/8."""
    m = narc_member(path, 0)
    vals = struct.unpack_from("<%dH" % (len(m) // 2), m)
    by = {v: n for n, v in enumerate(vals) if n >= 1 and v}
    return [by[j] for j in sorted(by)]


def lua_key(k):
    return k if re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", k) else '["%s"]' % k


def emit_map(lines, name, table, strip=""):
    lines.append("  %s = {" % name)
    for k, v in sorted(table.items(), key=lambda kv: (kv[1], kv[0])):
        key = k[len(strip):] if strip and k.startswith(strip) else k
        lines.append("    %s = %d," % (lua_key(key), v))
    lines.append("  },")


def main():
    if len(sys.argv) not in (2, 3):
        raise SystemExit(__doc__)
    repo = sys.argv[1]
    inc = os.path.join(repo, "include", "constants")
    flags, known = read_defines(os.path.join(inc, "flags.h"), "FLAG_")
    base = known.get("TRAINER_FLAG_BASE")
    if base is None:
        raise SystemExit("TRAINER_FLAG_BASE not found")
    vars_, _ = read_defines(os.path.join(inc, "vars.h"), "VAR_")
    trainers, _ = read_defines(os.path.join(inc, "trainers.h"), "TRAINER_")
    species, _ = read_defines(os.path.join(inc, "species.h"), "SPECIES_")
    items, _ = read_defines(os.path.join(inc, "items.h"), "ITEM_")
    moves, _ = read_defines(os.path.join(inc, "moves.h"), "MOVE_")
    maps, _ = read_defines(os.path.join(inc, "maps.h"), "MAP_")

    for k in ("FLAG_ACTION_CLEAR", "FLAG_ACTION_SET", "FLAG_ACTION_CHECK", "FLAG_NOTHING"):
        flags.pop(k, None)
    trainers.pop("TRAINER_NONE", None)
    trainers = {k: v for k, v in trainers.items() if v > 0 and not k.startswith("TRAINER_CLASS")}
    for name, n in trainers.items():
        flags.setdefault(name, base + n)
    species = {k: v for k, v in species.items() if 0 < v <= 493}
    items = {k: v for k, v in items.items() if 0 < v < 1000}
    moves = {k: v for k, v in moves.items() if 0 < v < 1000}

    lines = [
        "-- Generated by tools/gen4_data.py from pret/pokeheartgold -- do not edit by hand.",
        "-- Flag, species, item and trainer numbers for this mod's HeartGold and SoulSilver rules.",
        "return {",
        "  trainerFlagBase = %d," % base,
    ]
    emit_map(lines, "flags", flags)
    lines.append("  trainerIds = {")
    for k, v in sorted(trainers.items(), key=lambda kv: kv[1]):
        lines.append('    [%d] = "%s",' % (v, k))
    lines.append("  },")
    emit_map(lines, "vars", vars_)
    emit_map(lines, "species", species, "SPECIES_")
    emit_map(lines, "itemIds", items, "ITEM_")
    emit_map(lines, "moves", moves, "MOVE_")
    lines.append("  maps = {")
    for k, v in sorted(maps.items(), key=lambda kv: kv[1]):
        lines.append('    [%d] = "%s",' % (v, k[4:]))
    lines.append("  },")
    if len(sys.argv) == 3:
        order = johto_order(sys.argv[2])
        lines.append("  johto = {")
        for i in range(0, len(order), 16):
            lines.append("    " + ", ".join(str(n) for n in order[i:i + 16]) + ",")
        lines.append("  },")
    lines.append("}")
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "recomp_achievements", "data", "gen4_hgss.lua")
    with open(out, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print("wrote %s: %d flags, %d trainers, %d species, %d items, %d moves"
          % (os.path.normpath(out), len(flags), len(trainers), len(species), len(items), len(moves)))


if __name__ == "__main__":
    main()
