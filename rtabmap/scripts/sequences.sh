# Gemeinsame Sequenzliste für alle Skripte (wird per "source" eingebunden).
# Kurzname fr<N>_<name> entspricht dem TUM-Ordner rgbd_dataset_freiburg<N>_<name>.
# Der Ordnername darf nicht geändert werden: rtabmap-rgbd_dataset erkennt daran die Kamera
# (freiburg1/2/3) und damit die Kalibrierung.
SEQUENCES=(fr2_desk fr3_nostructure_texture_far)

seq_dir() { echo "rgbd_dataset_freiburg${1:2:1}_${1:4}"; }
