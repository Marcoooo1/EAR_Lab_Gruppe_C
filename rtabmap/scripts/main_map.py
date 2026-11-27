#!/usr/bin/env python3
"""Beschränkt eine RTAB-Map-Trajektorie auf die Hauptkarte.

Verliert die visuelle Odometrie das Tracking, setzt rtabmap-rgbd_dataset sie zurück und beginnt
eine neue Teilkarte (map_id + 1). Knoten verschiedener Teilkarten liegen in eigenen, nicht
miteinander verbundenen Koordinatenrahmen, solange keine Loop Closure sie verknüpft. Eine
gemeinsame Auswertung gegen die Ground Truth wäre dann falsch.

Hauptkarte = zusammenhängende Komponente des Graphen (alle Kantentypen), die den ersten Knoten
enthält. Teilkarten, die per Loop Closure angebunden wurden, gehören also dazu. Nur deren Posen
werden behalten und die Abdeckung der Sequenz protokolliert. Ohne Tracking-Verlust (nur eine
Karte) bleibt die Trajektorie unverändert.

Aufruf: python3 -I scripts/main_map.py <rtabmap.db> <posen_in.txt> <posen_out.txt> <rgb_sync-Ordner>
Ausgabe auf stdout: Zusammenfassung (wird von evaluate.sh als main_map.txt abgelegt)
"""
import os
import sqlite3
import sys

STAMP_TOL = 1e-4  # s, Zeitstempel in Posendatei und Datenbank stammen aus denselben Bildnamen


def main(db_path, poses_in, poses_out, rgb_dir):
    con = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
    # weight -9 = wegen zu kleiner Bewegung wieder entfernte Knoten (siehe README)
    nodes = con.execute("SELECT id, map_id, stamp FROM Node WHERE weight > -9 ORDER BY id").fetchall()
    maps = sorted({m for _, m, _ in nodes})
    adj = {i: set() for i, _, _ in nodes}
    for a, b in con.execute("SELECT from_id, to_id FROM Link"):
        if a in adj and b in adj:
            adj[a].add(b), adj[b].add(a)
    component, todo = {nodes[0][0]}, [nodes[0][0]]
    while todo:
        for n in adj[todo.pop()] - component:
            component.add(n), todo.append(n)
    main_stamps = [s for i, _, s in nodes if i in component]
    main_maps = sorted({m for i, m, _ in nodes if i in component})

    with open(poses_in) as f:
        lines = f.read().splitlines()
    header = [l for l in lines if l.startswith("#")]
    poses = [l for l in lines if l.strip() and not l.startswith("#")]
    kept = [l for l in poses if any(abs(float(l.split()[0]) - s) < STAMP_TOL for s in main_stamps)]
    with open(poses_out, "w") as f:
        f.write("\n".join(header + kept) + "\n")

    frames = sorted(float(os.path.splitext(n)[0]) for n in os.listdir(rgb_dir))
    seq_dur = frames[-1] - frames[0]
    covered = max(main_stamps) - frames[0]
    print(f"Teilkarten (map_id): {len(maps)} -> Odometrie-Resets: {len(maps) - 1}")
    print(f"Knoten gesamt: {len(nodes)}, davon Hauptkarte (Teilkarten {main_maps}): {len(main_stamps)}")
    print(f"Posen in {os.path.basename(poses_in)}: {len(poses)}, behalten: {len(kept)}")
    print(f"Sequenzdauer: {seq_dur:.1f} s, abgedeckt durch Hauptkarte: {covered:.1f} s "
          f"({100 * covered / seq_dur:.0f} %)")


if __name__ == "__main__":
    main(*sys.argv[1:])
