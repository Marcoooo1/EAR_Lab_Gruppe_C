#!/usr/bin/env python3
"""Zählt Graphknoten und Kanten nach Typ in einer RTAB-Map-Datenbank.

Globale Loop Closures (Link-Typ 1, Bag-of-Words) werden zusätzlich nach dem zeitlichen Abstand
der beiden Knoten aufgeschlüsselt. Hintergrund: Knoten im Short-Term Memory (Mem/STMSize) sind
von der Loop-Suche ausgeschlossen. Wird jeder Frame ein Knoten, entstehen dadurch viele "Loops"
zu Frames, die nur wenige Zehntelsekunden zurückliegen. Erst große Zeitabstände entsprechen einer
echten Rückkehr an einen früher besuchten Ort.

Aufruf: python3 -I scripts/loop_stats.py <rtabmap.db>
"""
import sqlite3
import sys

LINK_TYPES = {0: "Nachbar (Odometrie)", 1: "globale Loop Closure", 2: "Proximity (räumlich)"}
GAPS_S = (2, 5, 10)


def main(db_path):
    con = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
    stamps = dict(con.execute("SELECT id, stamp FROM Node"))
    print(f"Knoten: {len(stamps)}")

    # Links sind in beide Richtungen gespeichert, daher nur ein Paar je Kante zählen
    links = con.execute("SELECT type, from_id, to_id FROM Link WHERE from_id > to_id").fetchall()
    for t in sorted({t for t, _, _ in links}):
        print(f"Kanten Typ {t} ({LINK_TYPES.get(t, '?')}): {sum(1 for l in links if l[0] == t)}")

    loops = [(a, b, stamps[a] - stamps[b]) for t, a, b in links if t == 1]
    for g in GAPS_S:
        print(f"globale Loop Closures mit Zeitabstand > {g} s: {sum(1 for l in loops if l[2] > g)}")
    if loops:
        a, b, dt = max(loops, key=lambda l: l[2])
        print(f"größter Zeitabstand: Knoten {a} -> {b}, {dt:.1f} s")


if __name__ == "__main__":
    main(sys.argv[1])
