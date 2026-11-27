#!/usr/bin/env bash
# Exportiert die dichte Punktwolke aus der RTAB-Map-Datenbank (Variante allframes) als PLY,
# zusammen mit den Posen im selben Kartenrahmen.
# --opt 0: Graph vollständig neu optimieren. In der Datenbank sind nur die optimierten Posen der
#          letzten Teilkarte gespeichert. Nach einem Odometrie-Reset (fr3_nostructure_texture_far)
#          würde --opt 2 daher nur die letzte Teilkarte liefern, --opt 0 liefert die Hauptkarte
#          (Komponente mit dem ersten Knoten). Ohne Reset entspricht das den gespeicherten Posen.
# --poses --poses_format 10: Posen im ROS-Kartenrahmen der Punktwolke (stamp x y z qx qy qz qw).
#          rtabmap_poses.txt von rtabmap-rgbd_dataset liegt dagegen in einem um 90° um z
#          gedrehten Rahmen und passt daher nicht direkt zur Punktwolke (siehe README).
# Übrige Werte = Standard von rtabmap-export: --voxel 0.01 --decimation 4 --max_range 4
#
# Ausgabe: $OUTPUT_DIR/allframes/<seq>/map_cloud.ply und map_poses.txt (nicht im Repo)
# Aufruf: scripts/export_map.sh
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
source scripts/sequences.sh
OUTPUT_DIR="${OUTPUT_DIR:-${HOME}/rtabmap_out}"
export OUTPUT_DIR HOST_UID="$(id -u)" HOST_GID="$(id -g)"

for seq in "${SEQUENCES[@]}"; do
    docker compose run --rm -T rtabmap rtabmap-export --cloud --poses --poses_format 10 --opt 0 \
        --voxel 0.01 --decimation 4 --max_range 4 \
        --output map --output_dir "/output/allframes/${seq}" \
        "/output/allframes/${seq}/rtabmap.db" 2>&1 | grep -vE "^\s*$" | tail -n 4
done
