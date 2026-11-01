#!/usr/bin/env python3
"""Rendert die dichte RTAB-Map-Punktwolke (PLY aus scripts/export_map.sh) als statisches Bild.

Zwei Ansichten: Schrägansicht und Draufsicht, jeweils mit der geschätzten Kameratrajektorie
(rtabmap_poses.txt) als Linie. Die Positionen in rtabmap_poses.txt liegen im selben Kartenrahmen
wie die Punktwolke, da die lokale Transformation Kamera -> Basis keine Translation hat.
Für das Paper: Serifenschrift, 300 DPI, Trajektorie schwarz mit weißem Rand (in Graustufen lesbar).

Aufruf: python3 -I scripts/render_map.py <map_cloud.ply> <rtabmap_poses.txt> <map.png> [Titel]
"""
import sys

import matplotlib

matplotlib.use("Agg")
import matplotlib.patheffects as pe
import matplotlib.pyplot as plt
import numpy as np
import open3d as o3d

MAX_POINTS = 400_000  # Unterabtastung nur für die Darstellung
SEED = 0


def load_cloud(path):
    pcd = o3d.io.read_point_cloud(path)
    pts, cols = np.asarray(pcd.points), np.asarray(pcd.colors)
    if len(pts) > MAX_POINTS:
        idx = np.random.default_rng(SEED).choice(len(pts), MAX_POINTS, replace=False)
        pts, cols = pts[idx], cols[idx]
    return pts, cols


def set_equal_3d(ax, pts):
    lo, hi = pts.min(axis=0), pts.max(axis=0)
    ax.set_box_aspect(hi - lo)
    ax.set_xlim(lo[0], hi[0]), ax.set_ylim(lo[1], hi[1]), ax.set_zlim(lo[2], hi[2])


def main(ply, poses, out, title=None):
    plt.rcParams.update({"font.family": "serif", "font.size": 10, "axes.titlesize": 10})
    pts, cols = load_cloud(ply)
    traj = np.loadtxt(poses, comments="#")[:, 1:4]
    line_fx = [pe.Stroke(linewidth=2.6, foreground="white"), pe.Normal()]

    fig = plt.figure(figsize=(7.0, 3.4))
    ax3 = fig.add_subplot(1, 2, 1, projection="3d")
    ax3.scatter(*pts.T, c=cols, s=0.6, marker=".", linewidths=0, rasterized=True)
    ax3.plot(*traj.T, color="black", linewidth=1.2, path_effects=line_fx)
    set_equal_3d(ax3, pts)
    ax3.view_init(elev=30, azim=-165)  # hinter/über dem Startpunkt, Blick in +x
    ax3.set_xlabel("x [m]"), ax3.set_ylabel("y [m]"), ax3.set_zlabel("z [m]")
    ax3.set_title("Schrägansicht")

    ax2 = fig.add_subplot(1, 2, 2)
    order = np.argsort(pts[:, 2])  # höhere Punkte zuletzt zeichnen (Draufsicht)
    ax2.scatter(pts[order, 0], pts[order, 1], c=cols[order], s=0.6, marker=".", linewidths=0,
                rasterized=True)
    ax2.plot(traj[:, 0], traj[:, 1], color="black", linewidth=1.2, path_effects=line_fx,
             label="Kameratrajektorie")
    ax2.set_aspect("equal")
    ax2.set_xlabel("x [m]"), ax2.set_ylabel("y [m]")
    ax2.set_title("Draufsicht")

    if title:
        fig.suptitle(title)
    fig.legend(*ax2.get_legend_handles_labels(), loc="lower center", frameon=False)
    fig.tight_layout(rect=(0, 0.06, 1, 1))
    fig.savefig(out, dpi=300)
    print(f"{out}: {len(pts)} Punkte dargestellt, Trajektorie {len(traj)} Posen")


if __name__ == "__main__":
    main(*sys.argv[1:])
