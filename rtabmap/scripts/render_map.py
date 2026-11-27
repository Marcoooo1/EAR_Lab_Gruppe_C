#!/usr/bin/env python3
"""Rendert die dichte RTAB-Map-Punktwolke als 2D-Draufsicht im Weltrahmen der Ground Truth.

Die Punktwolke (map_cloud.ply) und die Posen map_poses.txt (beide aus scripts/export_map.sh)
liegen im Kartenrahmen von RTAB-Map. Die Posen werden wie bei evo_ape -va zeitlich zugeordnet
und per SE(3)-Umeyama ohne Skalierung auf die Ground Truth ausgerichtet. Dieselbe Transformation
wird auf die Punktwolke angewendet. Damit liegen Karte, geschätzte Trajektorie und Ground Truth
im Weltrahmen des Motion-Capture-Systems (z nach oben, Ursprung auf Bodenhöhe), wie die
Trajektorien-Plots von evo und die Ergebnisse der anderen Systeme.

Für das Paper: Serifenschrift, 300 DPI, Trajektorien schwarz (Schätzung) und grau gestrichelt
(Ground Truth) mit weißem Rand, damit sie in Graustufen lesbar bleiben.

Aufruf: python3 -I scripts/render_map.py <map_cloud.ply> <map_poses.txt> <groundtruth.txt> <map.png> [Titel]
"""
import sys

import matplotlib

matplotlib.use("Agg")
import matplotlib.patheffects as pe
import matplotlib.pyplot as plt
import numpy as np
import open3d as o3d
from evo.core import sync
from evo.tools import file_interface

MAX_POINTS = 400_000  # Unterabtastung nur für die Darstellung
SEED = 0


def load_cloud(path):
    pcd = o3d.io.read_point_cloud(path)
    pts, cols = np.asarray(pcd.points), np.asarray(pcd.colors)
    if len(pts) > MAX_POINTS:
        idx = np.random.default_rng(SEED).choice(len(pts), MAX_POINTS, replace=False)
        pts, cols = pts[idx], cols[idx]
    return pts, cols


def align_to_gt(poses, groundtruth):
    """Umeyama-Ausrichtung (ohne Skalierung) der Kartenposen auf die Ground Truth, wie evo -va."""
    gt = file_interface.read_tum_trajectory_file(groundtruth)
    est = file_interface.read_tum_trajectory_file(poses)
    gt_sync, est_sync = sync.associate_trajectories(gt, est)
    rot, trans, _ = est_sync.align(gt_sync)
    return rot, trans, est_sync.positions_xyz, gt.positions_xyz


def main(ply, poses, groundtruth, out, title=None):
    plt.rcParams.update({"font.family": "serif", "font.size": 10, "axes.titlesize": 10})
    pts, cols = load_cloud(ply)
    rot, trans, est_xyz, gt_xyz = align_to_gt(poses, groundtruth)
    pts = pts @ rot.T + trans

    fig, ax = plt.subplots(figsize=(3.5, 3.9))
    order = np.argsort(pts[:, 2])  # höhere Punkte zuletzt zeichnen (Draufsicht)
    ax.scatter(pts[order, 0], pts[order, 1], c=cols[order], s=0.6, marker=".", linewidths=0,
               rasterized=True)
    halo = [pe.Stroke(linewidth=2.6, foreground="white"), pe.Normal()]
    # Ground Truth gestrichelt über der Schätzung, sonst verdeckt die (sehr nahe) Schätzung sie
    ax.plot(est_xyz[:, 0], est_xyz[:, 1], color="black", linewidth=1.6, path_effects=halo,
            label="RTAB-Map")
    ax.plot(gt_xyz[:, 0], gt_xyz[:, 1], color="0.7", linestyle=(0, (3, 2)), linewidth=1.0,
            label="Ground Truth")
    ax.set_aspect("equal")
    ax.set_xlabel("x [m]"), ax.set_ylabel("y [m]")
    if title:
        ax.set_title(title)
    fig.legend(*ax.get_legend_handles_labels(), loc="lower center", ncol=2, frameon=False)
    fig.tight_layout(rect=(0, 0.06, 1, 1))
    fig.savefig(out, dpi=300)
    print(f"{out}: {len(pts)} Punkte dargestellt, Trajektorie {len(est_xyz)} Posen")


if __name__ == "__main__":
    main(*sys.argv[1:])
