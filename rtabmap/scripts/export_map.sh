#!/usr/bin/env bash
# Exportiert die dichte Punktwolke aus der RTAB-Map-Datenbank (Variante allframes) als PLY.
# --opt 2: die bereits optimierten Posen aus der Datenbank verwenden (dieselben wie in
#          rtabmap_poses.txt), statt den Graphen neu zu optimieren.
# Übrige Werte = Standard von rtabmap-export: --voxel 0.01 --decimation 4 --max_range 4
#
# Ausgabe: $OUTPUT_DIR/allframes/<seq>/map_cloud.ply (nicht im Repo, *.ply ist ignoriert)
# Aufruf: scripts/export_map.sh
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
OUTPUT_DIR="${OUTPUT_DIR:-${HOME}/rtabmap_out}"
export OUTPUT_DIR HOST_UID="$(id -u)" HOST_GID="$(id -g)"

for seq in fr1_xyz fr1_desk; do
    docker compose run --rm -T rtabmap rtabmap-export --cloud --opt 2 \
        --voxel 0.01 --decimation 4 --max_range 4 \
        --output map --output_dir "/output/allframes/${seq}" \
        "/output/allframes/${seq}/rtabmap.db" 2>&1 | grep -vE "^\s*$" | tail -n 4
done
