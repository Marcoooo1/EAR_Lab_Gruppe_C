#!/bin/bash
BASE="$HOME/ORB_SLAM3/results"
DS="$HOME/Datasets"

rpe () {
  echo ""
  echo "===== $1 ====="
  cd "$BASE/$1" || return
  evo_rpe tum "$2" KeyFrameTrajectory.txt -va \
      --delta 1 --delta_unit m --all_pairs
}

rpe "fr1_desk"          "$DS/rgbd_dataset_freiburg1_desk/groundtruth.txt"
rpe "fr2_desk"          "$DS/rgbd_dataset_freiburg2_desk/groundtruth.txt"
rpe "fr3_nostr_tex_far" "$DS/rgbd_dataset_freiburg3_nostructure_texture_far/groundtruth.txt"
