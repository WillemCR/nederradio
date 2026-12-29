# order.py <log of log.lua> <jingles> <unit>...   Each is a list of file names with
# commas, without extension; a unit is an album or a single track. Checks what an
# own station played: first the end of one unit, then the others in one piece
# with a jingle in between, then the start of the first; after that round upon
# round of whole units. Prints "ok" or what is wrong.
import json
import os
import sys

log, jingles, *units = sys.argv[1:]
jingles = set(jingles.split(",")) - {""}
units = [unit.split(",") for unit in units]
unit_of = {track: unit for unit in units for track in unit}
total = len(unit_of)


def wrong(what):
    print(what, "in", " ".join(played))
    sys.exit()


with open(log, errors="surrogateescape") as lines:
    played = [os.path.splitext(os.path.basename(json.loads(line)[0]))[0] for line in lines]

pieces, gaps = [], [[]]  # what played without a jingle or another unit in between
previous = None
for name in played:
    if name in jingles:
        gaps[-1].append(name)
        previous = None
        continue
    if name not in unit_of:
        wrong(f"stranger {name}")
    unit = unit_of[name]
    if previous and unit is unit_of[previous] and len(unit) > 1 and unit.index(name) == unit.index(previous) + 1:
        pieces[-1].append(name)
    else:
        pieces.append([name])
        gaps.append([])
    previous = name
pieces, gaps = pieces[:-1], gaps[1:-1]  # the last one may be cut off

tracks = [track for piece in pieces for track in piece]
if len(tracks) < 3 * total:
    wrong("too little")
if any(len(gap) != (1 if jingles else 0) for gap in gaps[:-1]):
    wrong("jingles")
if len(units) > 1 and any(unit_of[a[0]] is unit_of[b[0]] for a, b in zip(pieces, pieces[1:])):
    wrong("the same unit twice in a row")

rounds, part = [], []
for piece in pieces:
    part.append(piece)
    size = sum(map(len, part))
    if len(units) == 1:  # one album just goes round
        size = total if piece[-1] == units[0][-1] else 0
    if size > total:
        wrong("a repeat")
    if size == total:
        rounds.append(part)
        part = []
first, *others = rounds
if len(units) > 1:
    unit = unit_of[first[0][0]]
    if len(first[0]) < len(unit):
        first = [first[-1] + first[0]] + first[1:-1]
    others.append(first)
if any(piece != unit_of[piece[0]] for part in others for piece in part):
    wrong("a unit out of order")
if any(sorted(map(tuple, part)) != sorted(map(tuple, units)) for part in others):
    wrong("a round that is not complete")
if len(units) > 3 and len(others) > 3 and len({str(part) for part in others}) == 1:
    wrong("no shuffling")
print("ok")
