#!/usr/bin/env bash
# Erzeugt rgb_sync/ und depth_sync/ für rtabmap-rgbd_dataset.
#
# associate.py stammt von matlabbe (angepasste Version des TUM-Skripts):
#   https://gist.github.com/matlabbe/484134a2d9da8ad425362c6669824798
#   sha256 1290ef13e6fb3e2005e5dc23826d689639c73d1cc50e47fb55cfc0fe8f9e8433
# Es ordnet jedem RGB-Bild das zeitlich nächste Tiefenbild zu (max. 0,02 s Differenz) und
# VERSCHIEBT die Bildpaare aus rgb/ und depth/ nach rgb_sync/ und depth_sync/ relativ zum
# aktuellen Arbeitsverzeichnis. Deshalb wird pro Sequenz in den Sequenzordner gewechselt und
# ein bereits vorbereiteter Ordner übersprungen.
#
# Aufruf: scripts/prepare_dataset.sh [DATASET_DIR]   (Standard: ~/datasets/tum)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATASET_DIR="${1:-${HOME}/datasets/tum}"
SEQUENCES=(rgbd_dataset_freiburg1_xyz rgbd_dataset_freiburg1_desk)

for seq in "${SEQUENCES[@]}"; do
    dir="${DATASET_DIR}/${seq}"
    if [[ ! -f "${dir}/rgb.txt" || ! -f "${dir}/depth.txt" ]]; then
        echo "FEHLER: ${dir} unvollständig (rgb.txt/depth.txt fehlt)" >&2
        exit 1
    fi
    if [[ -d "${dir}/rgb_sync" ]]; then
        echo "${seq}: rgb_sync/ existiert bereits, übersprungen"
    else
        # -I: keine Module aus dem Datensatzordner laden
        (cd "${dir}" && python3 -I "${SCRIPT_DIR}/associate.py" rgb.txt depth.txt > associate.log)
    fi
    echo "${seq}: rgb.txt $(grep -vc '^#' "${dir}/rgb.txt") Zeilen," \
         "depth.txt $(grep -vc '^#' "${dir}/depth.txt") Zeilen," \
         "rgb_sync $(ls "${dir}/rgb_sync" | wc -l), depth_sync $(ls "${dir}/depth_sync" | wc -l) Bilder"
done
