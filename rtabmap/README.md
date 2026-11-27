# RTAB-Map auf TUM RGB-D

Graph-basierter RGB-D-SLAM-Algorithmus mit appearance-based Loop Closure und dichter Karte, ausgeführt mit dem Werkzeug `rtabmap-rgbd_dataset` auf den TUM-RGB-D-Sequenzen fr1_xyz und fr1_desk.

## Funktionsprinzip

RTAB-Map (Real-Time Appearance-Based Mapping) ist ein **graph-basiertes SLAM-Verfahren** für RGB-D-Kameras (in anderen Konfigurationen auch Stereo und Lidar).

- **Front-End:** visuelle Odometrie, standardmäßig Frame-to-Map (`Odom/Strategy 0`). Features (GFTT/BRIEF) werden zwischen Bild und lokaler Karte gematcht. Über die Tiefe werden die Features zu 3D-Punkten, die Bewegung wird per PnP geschätzt (`Vis/EstimationType 1`), mit lokalem Bundle Adjustment. Weil die Tiefe bekannt ist, ist der Maßstab metrisch.
- **Graph:** Jeder Knoten speichert eine Pose und die Sensordaten. Kanten sind Odometrie-Constraints zwischen aufeinanderfolgenden Knoten, Loop Closures und Proximity-Links (räumlich nahe Knoten).
- **Loop-Closure-Erkennung:** **appearance-based**, über ein inkrementell aufgebautes Bag-of-Words-Vokabular und einen Bayes-Filter über die Hypothesen. Ein Kandidat wird erst nach geometrischer Verifikation (`Vis/MinInliers 20`) als Kante übernommen.
- **Back-End:** **Pose-Graph-Optimierung** (`Optimizer/Strategy 2` = GTSAM) nach jeder neuen Loop Closure. Kanten mit zu großem Optimierungsfehler werden verworfen (`RGBD/OptimizeMaxError 3`).
- **Speicherverwaltung:** Short-Term, Working und Long-Term Memory (STM/WM/LTM) begrenzen die Rechenzeit im Langzeitbetrieb. Knoten im STM (`Mem/STMSize 10`) sind von der Loop-Suche ausgeschlossen. Auf diesen kurzen Sequenzen greift die Auslagerung ins LTM nicht (`Rtabmap/TimeThr 0`).
- **Karte:** dicht. Die Tiefenbilder aller Knoten werden mit den optimierten Posen zu einer farbigen Punktwolke zusammengesetzt.

Einordnung im Gruppenvergleich: RGB-D, feature-basiertes Front-End, dichte Karte, Loop Closure.

Quellen:
- M. Labbé, F. Michaud, „Appearance-Based Loop Closure Detection for Online Large-Scale and Long-Term Operation“, *IEEE Transactions on Robotics* 29(3), 2013.
- M. Labbé, F. Michaud, „RTAB-Map as an open-source lidar and visual simultaneous localization and mapping library for large-scale and long-term online operation“, *Journal of Field Robotics* 36(2), 2019.

## Umgebung

- Windows mit WSL2, Ubuntu 24.04.4 LTS, 8 Kerne, 6,7 GB RAM, keine GPU
- Docker Engine in WSL (`docker.io`, `docker-compose-v2` aus den Ubuntu-Paketquellen)
- Image `introlab3it/rtabmap:noble`, fixiert per Digest `sha256:c7f7579047772373d5d3979c3df28d7f480de84b5093867d9b36b824879a1c85`
  - darin: RTAB-Map **0.24.2**, Ubuntu 24.04.5, PCL 1.14.0, OpenCV 4.6.0
  - Der Tag allein reicht nicht für Reproduzierbarkeit: Alle Tags werden laufend neu gebaut, und `latest` zeigt inzwischen auf Ubuntu 26.04. Deshalb ist zusätzlich der Digest angegeben.
- Auswertung: Python 3.12 in einer venv, evo 1.37.1 (siehe `requirements.txt`)

## Besonderheiten und Abweichungen

1. **Datensatzvorbereitung:** `rtabmap-rgbd_dataset` erwartet zeitlich zugeordnete Bildpaare in `rgb_sync/` und `depth_sync/`. Diese erzeugt die angepasste `associate.py` von matlabbe ([Gist](https://gist.github.com/matlabbe/484134a2d9da8ad425362c6669824798), im Repo als `scripts/associate.py` abgelegt, sha256 `1290ef13…8433`). Sie ordnet jedem RGB-Bild das zeitlich nächste Tiefenbild zu (max. 0,02 s Differenz).
   - Das Skript **verschiebt** die Bilder, statt sie zu kopieren, und ist daher nicht wiederholbar. `scripts/prepare_dataset.sh` überspringt bereits vorbereitete Sequenzen.
   - Ergebnis: fr1_xyz hat 792 Paare (von 798 RGB / 798 Tiefe), fr1_desk 573 Paare (von 613 RGB / 595 Tiefe).
2. **Kalibrierung ohne Verzeichnungskorrektur:** Das Tool erkennt die Kamera am Ordnernamen (`freiburg1`) und schreibt `rtabmap_calib.yaml` mit fx=517.3, fy=516.5, cx=318.6, cy=255.3, aber **ohne Verzeichnungskoeffizienten**.
   - Die RGB-Bilder von freiburg1 sind laut TUM nicht entzerrt, und TUM gibt für freiburg1 deutliche Verzeichnungskoeffizienten an (u. a. k1 ≈ 0,26). RTAB-Map arbeitet hier also mit einem reinen Lochkameramodell.
   - Andere Systeme im Gruppenvergleich (z. B. ORB-SLAM3 mit `TUM1.yaml`) berücksichtigen die Verzeichnung. Das ist ein methodischer Unterschied, der in die Fehlerwerte eingehen kann. Wie groß sein Einfluss ist, wurde nicht untersucht.
3. **Zwei Parametervarianten.** Alle anderen Parameter sind Standardwerte von RTAB-Map 0.24.2. Die vollständigen, tatsächlich verwendeten Parameter lassen sich mit `rtabmap-rgbd_dataset --params <rtabmap.db>` aus der Datenbank exportieren.
   - **allframes (Hauptergebnis):** `--Rtabmap/DetectionRate 0 --RGBD/LinearUpdate 0 --RGBD/AngularUpdate 0`. Jeder Frame wird ein Graphknoten.
   - **default (Zusatzzeile):** keine Parameter gesetzt. Neue Knoten entstehen höchstens mit `Rtabmap/DetectionRate` = 1 Hz und nur bei Bewegung > 0,1 m bzw. > 0,1 rad (`RGBD/LinearUpdate`, `RGBD/AngularUpdate`). Die Trajektorie enthält nur ~20 Posen.
   - **Begründung der Wahl:** Die dichte Trajektorie liefert belastbarere Statistiken (573 bzw. 792 statt ~20 Posen). Außerdem ist das Frame-zu-Frame-RPE dann mit Systemen vergleichbar, die jeden Frame ausgeben. Der Standardlauf zeigt das vorgesehene Verhalten von RTAB-Map und liefert die sauberen Loop-Closure-Zahlen.
4. **Knoten ohne Pose (Variante default, fr1_xyz):** Die Datenbank enthält 27 Knoten, `rtabmap_poses.txt` aber nur 23 Posen.
   - Die vier Knoten 10, 19, 26 und 27 haben in der Iterationsstatistik `Memory/Small_movement = 1` und `Memory/Signatures_removed = 1`. Die Kamera hatte sich seit dem letzten Knoten weniger als 0,1 m bzw. 0,1 rad bewegt, deshalb wurden die Knoten wieder aus dem Graphen entfernt. In der Datenbank bleibt nur ein Eintrag mit `weight = -9` ohne Kanten.
   - In den anderen drei Läufen tritt das nicht auf.
5. **Loop Closures zählen:** Die `*`-Markierung im Konsolen-Log und die Link-Tabelle zählen jede globale Loop-Closure-Kante (Typ 1).
   - In der Variante allframes verbinden die meisten davon einen Knoten mit einem nur ~10 Frames (≈ 0,3 s) älteren Knoten. Das ist eine Folge von `Mem/STMSize 10`: Ein Knoten wird erst nach dem Verlassen des STM für die Loop-Suche sichtbar und dann sofort zum gerade gesehenen Bild gematcht. Eine Rückkehr an einen früher besuchten Ort ist das nicht.
   - `scripts/loop_stats.py` schlüsselt die Loop Closures daher nach dem Zeitabstand der verbundenen Knoten auf. In der Diskussion sollten nur die Zahlen mit großem Zeitabstand verwendet werden.
6. **Laufzeit, deutlich langsamer als Echtzeit:** `rtabmap-rgbd_dataset` verarbeitet die Bilder sequenziell, Odometrie und SLAM laufen in einem Thread nacheinander. Bei 30 Hz stehen 33 ms pro Frame zur Verfügung.
   - Variante default: Odometrie im Mittel ~45 ms, SLAM ~2 ms pro Frame (SLAM nur bei 1 Hz). Das entspricht etwa dem 1,6- bis 1,7-Fachen der Sequenzdauer.
   - Variante allframes: Weil jeder Frame Loop-Suche und Graphoptimierung auslöst, steigt die SLAM-Zeit im Mittel auf 399 ms (fr1_xyz, max. 1437 ms) bzw. 181 ms (fr1_desk). Das ist das **14- bzw. 7-Fache** der Sequenzdauer. Mit wachsendem Graphen nimmt die SLAM-Zeit pro Frame weiter zu.
   - Die Variante allframes ist damit **kein Echtzeitbetrieb**. Für die Genauigkeit spielt das keine Rolle, weil kein Frame verworfen wird. Bei einem Laufzeitvergleich zwischen Systemen muss es aber berücksichtigt werden.
   - Gemessen wurde unter WSL2 im Docker-Container auf der oben genannten CPU. Die Zeiten stammen aus den Iterationszeilen der Logs (Summe aus camera, odom und slam). Vereinzelte negative Odometriezeiten im Log (Uhrartefakt) sind enthalten.
7. **Koordinatenrahmen:** Die Plausibilitätsprüfung von evo gegen `rtabmap_rmse.txt` ergibt beim Translations-ATE Abweichungen ≤ 0,0003 m in allen vier Läufen. Beim Rotations-ATE liegen die Abweichungen zwischen 0 und 0,5° (allframes fr1_xyz: 1,934° vs. 1,934°). Ein falscher Rahmen (base_link statt optical frame) hätte Fehler im Bereich von 90° erzeugt. Die Trajektorie in `rtabmap_poses.txt` ist also direkt mit der Ground Truth vergleichbar.
   - **Achtung bei der Karte:** `rtabmap_poses.txt` liegt **nicht** im selben Rahmen wie die exportierte Punktwolke. Die Punktwolke liegt im ROS-Kartenrahmen von RTAB-Map. Die Positionen in `rtabmap_poses.txt` sind demgegenüber um 90° um z gedreht (x_Datei = y_Karte, y_Datei = −x_Karte), geprüft durch Vergleich mit `rtabmap-export --poses`. In einer früheren Version von `map.png` war die Trajektorie deshalb gegenüber der Karte verdreht eingezeichnet. Das ist korrigiert.
   - **Karte im Weltrahmen:** `export_map.sh` exportiert zusätzlich die Posen im Kartenrahmen (`map_poses.txt`). `render_map.py` richtet sie wie `evo_ape -va` per Umeyama auf die Ground Truth aus und wendet dieselbe Transformation auf die Punktwolke an. Damit liegen Karte, Schätzung und Ground Truth im Weltrahmen des Motion-Capture-Systems, so wie die evo-Trajektorienplots.
   - **Kontrolle:** Die Ausrichtung reproduziert das evo-ATE exakt (0.0120 / 0.0241 m). Im Weltrahmen liegt die größte horizontale Ebene (Boden) bei z = 0,03 m, die Tischplatte bei z = 0,74–0,78 m, die Ebenennormalen weichen nur 1–3° von der z-Achse ab. Der GT-Rahmen hat also z nach oben und den Ursprung auf Bodenhöhe. Der Schreibtisch liegt in den Karten beider Sequenzen an derselben Stelle (x ≈ 0…1 m, y ≈ 0…1 m).
8. **ROS auf dem Host:** Ein gesetzter `PYTHONPATH` von ROS 2 Jazzy mischt fremde Pakete in die venv. `evaluate.sh` ruft evo deshalb mit `env -u PYTHONPATH` auf.

## Ausführung (von Null)

```bash
# 0) Docker in WSL (einmalig, danach "wsl --shutdown" in Windows)
sudo apt install -y docker.io docker-compose-v2 && sudo usermod -aG docker $USER

# 1) Datensätze nach ~/datasets/tum laden und entpacken (Ordnernamen nicht ändern!)
mkdir -p ~/datasets/tum && cd ~/datasets/tum
for s in xyz desk; do
  wget https://vision.in.tum.de/rgbd/dataset/freiburg1/rgbd_dataset_freiburg1_$s.tgz
  tar xzf rgbd_dataset_freiburg1_$s.tgz
done

# 2) rgb_sync/ und depth_sync/ erzeugen
cd <repo>/rtabmap
scripts/prepare_dataset.sh

# 3) Image laden und RTAB-Map laufen lassen (Rohausgaben nach ~/rtabmap_out, nicht im Repo)
docker compose pull
scripts/run_rtabmap.sh allframes     # Hauptergebnis
scripts/run_rtabmap.sh default       # Zusatzzeile

# 4) Auswertung mit evo (kopiert Trajektorien, Logs und Loop-Statistik nach results/)
python3 -m venv ~/venvs/ear_rtabmap && ~/venvs/ear_rtabmap/bin/pip install -r requirements.txt
scripts/evaluate.sh

# 5) Dichte Karte und Posen im Kartenrahmen exportieren, im GT-Weltrahmen als Draufsicht rendern
scripts/export_map.sh
for s in fr1_xyz fr1_desk; do
  env -u PYTHONPATH ~/venvs/ear_rtabmap/bin/python -I scripts/render_map.py \
    ~/rtabmap_out/allframes/$s/map_cloud.ply ~/rtabmap_out/allframes/$s/map_poses.txt \
    ~/datasets/tum/rgbd_dataset_freiburg1_${s#fr1_}/groundtruth.txt results/$s/map.png "RTAB-Map, $s"
done
```

Pfade lassen sich über die Umgebungsvariablen `DATASET_DIR`, `OUTPUT_DIR` und `VENV` anpassen.

Hinweis: `evaluate.sh` setzt die globale evo-Konfiguration (`~/.evo/settings.json`) auf das Agg-Backend und Serifenschrift.

Die evo-Befehle in `evaluate.sh`. `evo_ape` und `evo_rpe` entsprechen exakt der Gruppenvorgabe, `evo_traj` ist um die Ausrichtung ergänzt (siehe unten):

```bash
evo_ape  tum <groundtruth.txt> rtabmap_poses.txt -va --plot_mode xyz --save_plot ape_plot.pdf --save_results ape.zip
evo_rpe  tum <groundtruth.txt> rtabmap_poses.txt -va --plot_mode xyz --save_plot rpe_plot.pdf --save_results rpe.zip
evo_traj tum rtabmap_poses.txt --ref=<groundtruth.txt> --align --sync --plot_mode xyz --save_plot trajectory_overlay.pdf
evo_traj tum rtabmap_poses.txt --ref=<groundtruth.txt> --align --sync --plot_mode xy  --save_plot trajectory_overlay_xy.pdf
```

`-va` bedeutet SE(3)-Umeyama-Alignment **ohne** Skalierung. Das ist korrekt, weil RTAB-Map über die Tiefe den metrischen Maßstab kennt.

### Ausrichtung bei `evo_traj` (nur für die Darstellung)

RTAB-Map gibt die Trajektorie in einem eigenen Weltrahmen aus: Er beginnt im Ursprung, mit der ersten Kamerapose als Bezug. Die Ground Truth liegt dagegen im Rahmen des Motion-Capture-Systems.

- **Ohne Ausrichtung** (Befehl aus der Gruppenvorgabe) zeichnet `evo_traj` beide Trajektorien gegeneinander verschoben und verdreht. Der Plot ist dann nicht interpretierbar.
- **Mit `--align --sync`** werden die Posen zuerst über die Zeitstempel zugeordnet (max. 0,01 s Differenz, 572 von 573 bzw. 790 von 792 Posen). Danach wird die Schätzung mit derselben SE(3)-Umeyama-Transformation ohne Skalierung in den Rahmen der Ground Truth gelegt, die `evo_ape -va` intern verwendet. Die Ground Truth selbst bleibt vollständig und unverändert.
- **Die ATE-/RPE-Werte ändert das nicht.** `evo_ape` und `evo_rpe` richten mit `-va` ohnehin selbst aus, und `evo_traj` berechnet keine Fehlermetrik. Nach der Neuerzeugung sind alle ATE-Werte identisch geblieben.
- `trajectory_overlay_xy.pdf` ist die 2D-Draufsicht auf die x-y-Ebene der Ground Truth.

**Die Seiten mit roll/pitch/yaw nicht fürs Paper verwenden.** Jedes `evo_traj`-PDF enthält vier Seiten: Trajektorie, x/y/z über die Zeit, roll/pitch/yaw über die Zeit und Geschwindigkeit.

- **Ohne Ausrichtung** passen die roll/pitch/yaw-Kurven nicht zusammen. Ursache ist **nicht** eine andere Konvention der Körperkoordinaten: Nach der Ausrichtung weichen die Kamerarahmen von Schätzung und Ground Truth im Mittel nur um 1,9° (fr1_xyz) bzw. 2,1° (fr1_desk) voneinander ab. Das entspricht dem Rotations-ATE. Bei einer anderen Körperkonvention bliebe ein großer konstanter Versatz übrig. Die Ursache sind die unterschiedlichen **Weltrahmen**: Euler-Winkel werden gegen den Weltrahmen gemessen.
- **Mit Ausrichtung** stimmen die Kurven bis auf wenige Grad überein. Die Werte hängen aber weiterhin von der gewählten Ausrichtung und der Euler-Konvention (`sxyz`) ab. Ein Roll-Winkel um −130° spiegelt zum Beispiel nur die Lage der Kameraachsen im Mocap-Rahmen wider.
- Für einen Vergleich zwischen Systemen sind diese Winkel daher ungeeignet. Den Rotationsfehler beschreibt das Rotations-ATE (`ape_rot.txt`) unabhängig vom Weltrahmen.
- Fürs Paper geeignet sind die erste Seite (Trajektorie) und ggf. die x/y/z-Seite.

Zusätzlich berechnet das Skript ein RPE pro Meter Wegstrecke (`--delta 1 --delta_unit m`, Datei `rpe_1m_*`) und ein Rotations-ATE (`-r angle_deg`, Datei `ape_rot.txt`).

## Ergebnisse: Sequenz fr1_xyz

Hauptergebnis: Variante allframes, 792 Posen, Pfadlänge 8,94 m, Dauer 26,6 s.

| Metrik | ATE | RPE |
| --- | --- | --- |
| RMSE | 0.0120 m | 0.0068 m |
| Mean | 0.0103 m | 0.0056 m |
| Median | 0.0089 m | 0.0047 m |
| Std | 0.0061 m | 0.0038 m |
| Max | 0.0358 m | 0.0300 m |
| Min | 0.0011 m | 0.0004 m |

- **Zusatzzeile default:** 23 Posen, ATE RMSE 0.0148 m, RPE RMSE 0.0198 m. Das RPE bezieht sich hier auf Knotenabstände von ~1 s statt ~33 ms und ist daher nicht direkt mit dem allframes-Wert vergleichbar.
- **Loop Closures:** default 1 (Knoten 13 → 1, Zeitabstand 12,3 s). allframes 451 Kanten, davon 20 mit > 5 s und 11 mit > 10 s Zeitabstand.

Dateien in `results/fr1_xyz/` (Variante default analog in `results/fr1_xyz/default/`):

- `rtabmap_poses.txt`: optimierte Trajektorie im TUM-Format
- `ape_plot.pdf`, `rpe_plot.pdf`, `ape.zip`, `rpe.zip`: evo-Plots und -Ergebnisse (Gruppenvorgabe)
- `trajectory_overlay.pdf` (3D) und `trajectory_overlay_xy.pdf` (Draufsicht): geschätzte Trajektorie SE(3)-ausgerichtet gegen Ground Truth. Seite mit roll/pitch/yaw nicht fürs Paper verwenden (siehe oben).
- `rpe_1m_plot.pdf`, `rpe_1m.zip`: RPE pro Meter (Vorschlag, siehe unten)
- `ape.txt`, `rpe.txt`, `rpe_1m.txt`, `ape_rot.txt`, `traj.txt`: evo-Textausgaben
- `rtabmap_rmse.txt`: RTAB-Maps eigene ATE-Berechnung (nur Plausibilitätsprüfung)
- `run_log.txt`, `loop_stats.txt`: Konsolen-Log und Graphstatistik
- `map.png`: dichte Punktwolke als 2D-Draufsicht im Weltrahmen der Ground Truth, mit geschätzter Trajektorie (schwarz) und Ground Truth (grau gestrichelt), 300 DPI

## Ergebnisse: Sequenz fr1_desk

Längere, komplexere Sequenz mit Rückkehr in die Nähe des Ausgangspunkts (Loop Closure relevant). Hauptergebnis: Variante allframes, 573 Posen, Pfadlänge 10,31 m, Dauer 19,8 s.

| Metrik | ATE | RPE |
| --- | --- | --- |
| RMSE | 0.0241 m | 0.0098 m |
| Mean | 0.0203 m | 0.0077 m |
| Median | 0.0176 m | 0.0060 m |
| Std | 0.0128 m | 0.0061 m |
| Max | 0.0656 m | 0.0423 m |
| Min | 0.0027 m | 0.0006 m |

- **Zusatzzeile default:** 20 Posen, ATE RMSE 0.0292 m, RPE RMSE 0.0389 m.
- **Loop Closures:** default 2 (Knoten 19 → 4 und 20 → 4, Zeitabstand bis 16,3 s). allframes 186 Kanten, davon 30 mit > 5 s und 16 mit > 10 s Zeitabstand (größter Abstand 14,9 s).

Dateien in `results/fr1_desk/`: wie bei fr1_xyz.

## Vergleich der beiden Sequenzen

| Sequenz | Variante | ATE RMSE | RPE RMSE | RPE RMSE (1 m) | Rot.-ATE RMSE | Posen | Pfadlänge | Loop Closures (> 10 s) | Laufzeit |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| fr1_xyz | allframes | 0.0120 m | 0.0068 m | 0.0198 m | 1.93° | 792 | 8.9 m | 11 (von 451) | 383 s |
| fr1_xyz | default | 0.0148 m | 0.0198 m | 0.0199 m | 1.56° | 23 | 6.1 m | 1 (von 1) | 46 s |
| fr1_desk | allframes | 0.0241 m | 0.0098 m | 0.0415 m | 2.31° | 573 | 10.3 m | 16 (von 186) | 141 s |
| fr1_desk | default | 0.0292 m | 0.0389 m | 0.0585 m | 3.55° | 20 | 8.4 m | 2 (von 2) | 33 s |

- **Laufzeit** = Summe der Verarbeitungszeiten pro Frame laut Log. Die Wanduhrzeit inklusive Containerstart beträgt 391 / 50 / 146 / 36 s.
- **Pfadlänge** = Länge der geschätzten Trajektorie. Bei der Variante default ist sie kürzer, weil zwischen den wenigen Knoten Wegstücke abgekürzt werden.

### Hinweis zur Vergleichbarkeit des RPE (Vorschlag für die Gruppe)

Das RPE aus dem Standardbefehl rechnet von Pose zu Pose (`delta = 1` Frame). Bei unterschiedlich dichten Trajektorien hängt der Wert deshalb vor allem vom zeitlichen Abstand der Posen ab, das zeigen allframes (0.0068 m) und default (0.0198 m) auf derselben Sequenz. Zwischen Systemen mit Keyframe-Trajektorien und solchen mit Posen pro Frame ist das RPE so nur eingeschränkt vergleichbar.

Ein RPE pro Meter Wegstrecke (`--delta 1 --delta_unit m`) ist unabhängig von der Posendichte. Für fr1_xyz liefern beide Varianten praktisch denselben Wert (0.0198 / 0.0199 m).

Einschränkung: Mit den standardmäßig nicht überlappenden Paaren beruht der Wert auf nur 5–10 Paaren pro Sequenz. Mit `--all_pairs` wären es deutlich mehr. Das wurde hier nicht geändert, sondern müsste gemeinsam festgelegt werden.

## Beobachtung / Interpretation (ENTWURF, wird noch überarbeitet)

> **Entwurf.** Die endgültige Interpretation folgt. Die folgenden Punkte stützen sich nur auf die eigenen Zahlen oben.

- **fr1_desk hat den größeren Fehler.** Das ATE ist mit 0.0241 m etwa doppelt so groß wie bei fr1_xyz (0.0120 m), das Rotations-ATE ebenfalls höher (2.31° vs. 1.93°). Laut Datensatzbeschreibung hat fr1_desk schnellere Bewegungen und Rotationen, eigene Messungen dazu gibt es nicht. Das passt zu einer schwierigeren Odometrie, bei der sich mehr Drift aufbaut, bevor eine Loop Closure korrigieren kann. Ob die Bewegungsunschärfe der Grund ist, wurde nicht untersucht.
- **Echte Loop Closures gibt es auf beiden Sequenzen.** Im Standardlauf auf fr1_desk schließen die letzten Knoten (19, 20) an Knoten 4 an, also eine Rückkehr in die Nähe des Startbereichs nach ~16 s. Das ist die Situation, für die Graph SLAM mit Loop Closure gedacht ist: Die zusätzliche Kante zwingt die Pose-Graph-Optimierung, den akkumulierten Drift entlang der Schleife zu verteilen. Auch auf fr1_xyz wird eine Loop Closure gefunden (12,3 s Abstand), weil die Kamera dort wiederholt dieselbe Szene vor sich hat.
  - Wie stark die Loop Closures das ATE verbessern, lässt sich aus diesen Läufen nicht beziffern. Dafür wäre ein Vergleichslauf ohne Loop Closure nötig (z. B. reine Odometrie über `rtabmap-export --poses --opt 3`).
- **Dichtere Graphen schneiden etwas besser ab.** Die Variante allframes hat auf beiden Sequenzen ein etwas kleineres ATE als default (0.0120 vs. 0.0148 m, 0.0241 vs. 0.0292 m). Mögliche Gründe: mehr Constraints im Graphen (Proximity-Links und Loop Closures) und eine Bewertung über ~30-mal mehr Posen. Bei 20–23 Posen ist der Unterschied statistisch aber nicht abgesichert.
- **Der Preis ist die Laufzeit.** allframes ist auf fr1_xyz etwa 14-mal langsamer als Echtzeit, weil jeder neue Knoten Loop-Suche und Optimierung des wachsenden Graphen auslöst. Das illustriert, warum RTAB-Map im Normalbetrieb Knoten nur mit begrenzter Rate einfügt und eine Speicherverwaltung (STM/WM/LTM) besitzt.
- **Karten:** Die dichten Punktwolken (`map.png`) zeigen Schreibtisch, Monitore und Umgebung deutlich erkennbar. Eine quantitative Kartenbewertung wurde nicht durchgeführt. Ob Doppelkonturen vorhanden sind, sollte in der vollen Punktwolke geprüft werden (`rtabmap-databaseViewer` oder die `.ply` in einem Viewer). Das Rendering ist dafür zu klein.
