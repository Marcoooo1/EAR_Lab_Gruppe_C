#!/usr/bin/env bash
# Führt rtabmap-rgbd_dataset (Docker, siehe ../docker-compose.yml) auf den TUM-Sequenzen aus sequences.sh aus.
#
# Varianten:
#   default    Standardparameter. Neuer Graphknoten nur bei Rtabmap/DetectionRate = 1 Hz und
#              Bewegung > 0,1 m bzw. > 0,1 rad -> Trajektorie enthält nur Graphknoten (ähnlich Keyframes).
#   allframes  Jeder Frame wird ein Graphknoten (DetectionRate 0 = kein Ratenlimit,
#              LinearUpdate/AngularUpdate 0 = auch ohne Bewegung einfügen).
#
# Ausgabe pro Sequenz in $OUTPUT_DIR/<variante>/<sequenz>/ (Sequenzen siehe sequences.sh):
#   rtabmap.db, rtabmap_poses.txt (TUM-Format), rtabmap_rmse.txt, run_log.txt, params.ini, runtime.txt
#
# Aufruf: scripts/run_rtabmap.sh [default|allframes] [sequenz ...]   (Standard: alle aus sequences.sh)
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
source scripts/sequences.sh
OUTPUT_DIR="${OUTPUT_DIR:-${HOME}/rtabmap_out}"
export OUTPUT_DIR HOST_UID="$(id -u)" HOST_GID="$(id -g)"

VARIANT="${1:-default}"
shift || true
if [[ $# -gt 0 ]]; then SEQUENCES=("$@"); fi

case "${VARIANT}" in
    default)   PARAMS=() ;;
    allframes) PARAMS=(--Rtabmap/DetectionRate 0 --RGBD/LinearUpdate 0 --RGBD/AngularUpdate 0) ;;
    *) echo "Unbekannte Variante: ${VARIANT}" >&2; exit 1 ;;
esac

for seq in "${SEQUENCES[@]}"; do
    out="${VARIANT}/${seq}"
    mkdir -p "${OUTPUT_DIR}/${out}"
    rm -f "${OUTPUT_DIR}/${out}/rtabmap.db"   # sonst würde an eine alte Datenbank angehängt
    echo "== ${VARIANT} / ${seq}: Parameter ${PARAMS[*]:-(Standard)}"
    start=$(date +%s.%N)
    docker compose run --rm -T rtabmap \
        rtabmap-rgbd_dataset --output "/output/${out}" --output_name rtabmap \
        "${PARAMS[@]}" "/data/$(seq_dir "${seq}")" \
        > "${OUTPUT_DIR}/${out}/run_log.txt" 2>&1
    end=$(date +%s.%N)
    printf "Wanduhrzeit gesamt (inkl. Containerstart): %.1f s\n" "$(echo "${end} - ${start}" | bc)" \
        > "${OUTPUT_DIR}/${out}/runtime.txt"
    # Tatsächlich verwendete Parameter aus der Datenbank (INI-Format)
    docker compose run --rm -T rtabmap rtabmap-rgbd_dataset --params "/output/${out}/rtabmap.db" \
        > "${OUTPUT_DIR}/${out}/params.ini" 2>/dev/null || true
    # Nach einem Odometrie-Reset (mehrere Teilkarten) bricht das Speichern von rtabmap_poses.txt ab
    # ("stamps and poses maps should have the same size"). Dann dieselben Posen aus der Datenbank
    # exportieren: Format 1 = gleiches Format/gleiche Konvention wie rtabmap_poses.txt, --opt 0 =
    # alle Knoten neu optimieren (in der Datenbank sind nur die Posen der letzten Teilkarte gespeichert).
    rm -f "${OUTPUT_DIR}/${out}/rtabmap_poses_export.txt"
    if [[ ! -f "${OUTPUT_DIR}/${out}/rtabmap_poses.txt" ]]; then
        echo "rtabmap_poses.txt fehlt, exportiere rtabmap_poses_export.txt aus der Datenbank"
        docker compose run --rm -T rtabmap rtabmap-export --poses --poses_format 1 --opt 0 \
            --output rtabmap_poses_export --output_dir "/output/${out}" "/output/${out}/rtabmap.db" \
            2>&1 | grep -E "exported"
        mv "${OUTPUT_DIR}/${out}/rtabmap_poses_export_poses.txt" "${OUTPUT_DIR}/${out}/rtabmap_poses_export.txt"
    fi
    cat "${OUTPUT_DIR}/${out}/runtime.txt"
    tail -n 5 "${OUTPUT_DIR}/${out}/run_log.txt"
done
