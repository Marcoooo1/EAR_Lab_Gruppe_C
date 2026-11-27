#!/usr/bin/env bash
# Auswertung der RTAB-Map-Trajektorien mit evo (Befehle identisch zur Gruppenvorgabe in TODO.md).
#
# Hauptergebnis = Variante "allframes" -> results/<seq>/
# Zusatzzeile   = Variante "default"   -> results/<seq>/default/
#
# Pro Ergebnisordner:
#   rtabmap_poses.txt                    Trajektorie (TUM-Format) aus $OUTPUT_DIR, nur Hauptkarte
#   main_map.txt                         Teilkarten/Odometrie-Resets und Abdeckung der Sequenz (main_map.py)
#   rtabmap_rmse.txt, run_log.txt        RTAB-Maps eigene ATE-Berechnung und Konsolen-Log (ohne Farbcodes)
#   ape_scale.txt                        evo_ape mit Sim(3)-Alignment (-as), nur für den Skalierungsfaktor
#   loop_stats.txt                       Knoten/Kanten/Loop Closures aus der Datenbank (loop_stats.py)
#   ape_plot.pdf, ape.zip, ape.txt       evo_ape  (-va: SE(3)-Umeyama ohne Skalierung)
#   rpe_plot.pdf, rpe.zip, rpe.txt       evo_rpe  (delta = 1 Pose, Gruppenvorgabe)
#   rpe_1m_plot.pdf, rpe_1m.zip, ...     evo_rpe  mit --delta 1 --delta_unit m (Vorschlag, s. README)
#   ape_rot.txt                          Rotations-ATE in Grad, nur zur Plausibilitätsprüfung
#   trajectory_overlay.pdf, traj.txt     evo_traj gegen Ground Truth, SE(3)-ausgerichtet, 3D
#   trajectory_overlay_xy.pdf            dasselbe als 2D-Draufsicht (x-y-Ebene der Ground Truth)
#
# Voraussetzung: venv mit requirements.txt, z. B.
#   python3 -m venv ~/venvs/ear_rtabmap && ~/venvs/ear_rtabmap/bin/pip install -r requirements.txt
# Aufruf: scripts/evaluate.sh
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
source scripts/sequences.sh
OUTPUT_DIR="${OUTPUT_DIR:-${HOME}/rtabmap_out}"
DATASET_DIR="${DATASET_DIR:-${HOME}/datasets/tum}"
VENV="${VENV:-${HOME}/venvs/ear_rtabmap}"
# Ein evtl. gesetzter ROS-PYTHONPATH würde fremde Pakete in die venv mischen
evo() { env -u PYTHONPATH "${VENV}/bin/$1" "${@:2}"; }

# Headless und Paper-tauglich: Serifenschrift, alle Abbildungen eines Befehls in einer PDF
evo evo_config set plot_backend Agg plot_fontfamily serif plot_fontscale 1.2 \
    plot_split false plot_seaborn_style whitegrid plot_export_format pdf > /dev/null

for seq in "${SEQUENCES[@]}"; do
    gt="${DATASET_DIR}/$(seq_dir "${seq}")/groundtruth.txt"
    for variant in allframes default; do
        if [[ "${variant}" == allframes ]]; then res="results/${seq}"; else res="results/${seq}/default"; fi
        mkdir -p "${res}"
        raw="${OUTPUT_DIR}/${variant}/${seq}"
        poses_in="${raw}/rtabmap_poses.txt"
        [[ -f "${poses_in}" ]] || poses_in="${raw}/rtabmap_poses_export.txt"
        # Nur Hauptkarte bis zum ersten Odometrie-Reset; ohne Reset unverändert (siehe main_map.py)
        python3 -I scripts/main_map.py "${raw}/rtabmap.db" "${poses_in}" "${res}/rtabmap_poses.txt" \
            "${DATASET_DIR}/$(seq_dir "${seq}")/rgb_sync" > "${res}/main_map.txt"
        cp "${raw}/rtabmap_rmse.txt" "${res}/rtabmap_rmse.txt"
        sed 's/\x1b\[[0-9;]*m//g' "${OUTPUT_DIR}/${variant}/${seq}/run_log.txt" > "${res}/run_log.txt"
        python3 -I scripts/loop_stats.py "${OUTPUT_DIR}/${variant}/${seq}/rtabmap.db" > "${res}/loop_stats.txt"
        # evo fragt sonst interaktiv nach, ob vorhandene Dateien überschrieben werden sollen
        rm -f "${res}"/{ape,rpe,rpe_1m}.zip "${res}"/{ape,rpe,rpe_1m}_plot.pdf "${res}"/trajectory_overlay{,_xy}.pdf
        traj="${res}/rtabmap_poses.txt"
        echo "== ${seq} / ${variant}"

        evo evo_ape tum "${gt}" "${traj}" -va --plot_mode xyz --save_plot "${res}/ape_plot.pdf" \
            --save_results "${res}/ape.zip" > "${res}/ape.txt"
        evo evo_rpe tum "${gt}" "${traj}" -va --plot_mode xyz --save_plot "${res}/rpe_plot.pdf" \
            --save_results "${res}/rpe.zip" > "${res}/rpe.txt"
        evo evo_rpe tum "${gt}" "${traj}" -va --delta 1 --delta_unit m --plot_mode xyz \
            --save_plot "${res}/rpe_1m_plot.pdf" --save_results "${res}/rpe_1m.zip" > "${res}/rpe_1m.txt"
        evo evo_ape tum "${gt}" "${traj}" -va -r angle_deg > "${res}/ape_rot.txt"
        # Mit Skalierung (Sim(3)): der Skalierungsfaktor zeigt einen Maßstabsfehler, z. B. durch die
        # Tiefenskala von freiburg2. Nur Plausibilitätsprüfung, nicht als Ergebnis verwenden.
        evo evo_ape tum "${gt}" "${traj}" -vas > "${res}/ape_scale.txt"
        # --align --sync: Schätzung per SE(3)-Umeyama (ohne Skalierung, wie -va bei evo_ape) in den
        # Rahmen der Ground Truth legen. Nur für die Darstellung, die Metriken oben sind davon unabhängig.
        evo evo_traj tum "${traj}" --ref="${gt}" --align --sync --plot_mode xyz --full_check \
            --save_plot "${res}/trajectory_overlay.pdf" > "${res}/traj.txt"
        evo evo_traj tum "${traj}" --ref="${gt}" --align --sync --plot_mode xy \
            --save_plot "${res}/trajectory_overlay_xy.pdf" > /dev/null

        grep -E "rmse" "${res}/ape.txt" "${res}/rpe.txt" "${res}/rpe_1m.txt" "${res}/ape_rot.txt"
    done
done
