#!/bin/bash
BASE="$HOME/ORB_SLAM3/results"
DS="$HOME/Datasets"

run_eval () {
  local NAME="$1"
  local GT="$2"
  echo ""
  echo "=============================================="
  echo "  $NAME"
  echo "=============================================="
  cd "$BASE/$NAME" || return
  echo "--- ATE ---"
  evo_ape tum "$GT" KeyFrameTrajectory.txt -va \
      --plot_mode xy --save_plot ape_plot.pdf
  echo "--- RPE, pro Meter ---"
  evo_rpe tum "$GT" KeyFrameTrajectory.txt -va \
      --delta 1 --delta_unit m \
      --plot_mode xy --save_plot rpe_plot.pdf
  echo "--- Orientierungsfehler in Grad ---"
  evo_ape tum "$GT" KeyFrameTrajectory.txt -r angle_deg -va
  echo "--- Overlay-Plot ---"
  evo_traj tum KeyFrameTrajectory.txt --ref="$GT" -a \
      --plot_mode xy --save_plot trajectory_overlay.pdf
}

run_eval "fr1_desk"          "$DS/rgbd_dataset_freiburg1_desk/groundtruth.txt"
run_eval "fr2_desk"          "$DS/rgbd_dataset_freiburg2_desk/groundtruth.txt"
run_eval "fr3_nostr_tex_far" "$DS/rgbd_dataset_freiburg3_nostructure_texture_far/groundtruth.txt"
