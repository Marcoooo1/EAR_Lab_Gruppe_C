# RTAB-Map auf TUM RGB-D

Graph-basierter RGB-D-SLAM-Algorithmus mit appearance-based Loop Closure und dichter Karte, ausgeführt mit dem Werkzeug `rtabmap-rgbd_dataset` auf den TUM-RGB-D-Sequenzen **fr2_desk** und **fr3_nostructure_texture_far** (Gruppenentscheidung, ersetzt die früheren Sequenzen fr1_xyz und fr1_desk, siehe [Archiv](#archiv-fr1_xyz-und-fr1_desk)).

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

## Sequenzen

| Kurzname | TUM-Ordner | Inhalt | Bildpaare | Dauer |
| --- | --- | --- | --- | --- |
| fr2_desk | `rgbd_dataset_freiburg2_desk` | Runde um einen Büroschreibtisch, Rückkehr zum Start (Loop Closure relevant) | 2893 (von 2965 RGB / 2964 Tiefe) | 98,8 s |
| fr3_nostructure_texture_far | `rgbd_dataset_freiburg3_nostructure_texture_far` | Fast geradlinige Fahrt über Poster am Boden, aus ~2 m Entfernung: viel Textur, kaum 3D-Struktur | 451 (von 465 RGB / 454 Tiefe) | 15,6 s |

Die Sequenzliste steht an einer Stelle: `scripts/sequences.sh`. Alle Skripte lesen sie von dort.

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
2. **Kalibrierung:** Das Tool erkennt die Kamera am Ordnernamen und schreibt `rtabmap_calib.yaml` in den Sequenzordner.
   - freiburg2: fx=520.9, fy=521.0, cx=325.1, cy=249.7
   - freiburg3: fx=535.4, fy=539.2, cx=320.1, cy=247.6
   - Laut Quellcode des Tools (`tools/RgbdDataset/main.cpp`) werden **keine Verzeichnungskoeffizienten** übergeben.
   - Bei freiburg3 ist das unkritisch, die Bilder sind laut TUM bereits entzerrt (bitte gegen die TUM-Seite prüfen).
   - Bei freiburg2 gibt TUM Verzeichnungskoeffizienten an. RTAB-Map arbeitet hier mit einem reinen Lochkameramodell, andere Systeme (z. B. ORB-SLAM3 mit `TUM2.yaml`) berücksichtigen die Verzeichnung. Der Einfluss wurde nicht untersucht.
3. **Maßstabsfehler bei fr2_desk (Tiefenskala freiburg2):** Das Tool rechnet für alle Kameras mit derselben Tiefenskala, eine freiburg2-spezifische Korrektur gibt es im Quellcode nicht.
   - Mit Sim(3)-Ausrichtung (`evo_ape -as`, Datei `ape_scale.txt`) ergibt sich ein Skalierungsfaktor von **0,936** (allframes) bzw. 0,933 (default). Die geschätzte Trajektorie ist also ~6–7 % zu groß.
   - Der ATE sinkt mit Skalierung von 0.1212 m auf **0.0164 m**. Der Maßstabsfehler macht also fast den gesamten ATE aus, die Form der Trajektorie ist sehr genau.
   - ORB-SLAM2/3 verwenden für freiburg2 nach unserer Kenntnis `DepthMapFactor: 5208` statt 5000, also eine Korrektur um ~4 % (bitte gegen Marcos `TUM2.yaml` prüfen). Der hier beobachtete Faktor ist größer. Weitere Ursachen, z. B. die fehlende Verzeichnungskorrektur, sind nicht ausgeschlossen.
   - **Für den Gruppenvergleich wichtig:** Systeme mit Tiefenkorrektur haben auf fr2_desk einen Vorteil, der nichts mit dem SLAM-Verfahren selbst zu tun hat.
   - Hier wurde bewusst nichts korrigiert, alle Werte gelten mit der Standard-Tiefenskala des Tools. Eine Korrektur wäre nur über vorab skalierte Tiefenbilder möglich und müsste in der Gruppe abgestimmt werden.
4. **Tracking-Verlust bei fr3_nostructure_texture_far:** In beiden Varianten findet die visuelle Odometrie gegen Ende der Sequenz zu wenige übereinstimmende Merkmale („Not enough inliers … /20“, „Too low inliers after bundle adjustment“). Sie wird zurückgesetzt („Odometry is reset … Increment map id!“), und RTAB-Map beginnt jeweils eine neue, unverbundene Teilkarte.
   - **allframes:** 5 Resets, 6 Teilkarten. Mehrere Loop-Closure-Kandidaten in dieser Phase verwirft RTAB-Map nach der Graphoptimierung als fehlerhaft. Eine Verbindung der späteren Teilkarten zur Hauptkarte entsteht nicht.
   - **Hauptkarte = zusammenhängende Komponente mit dem ersten Knoten** (`scripts/main_map.py`). Sie umfasst 404 von 440 Knoten und deckt 14,0 von 15,6 s ab (**89 %**). Bei default deckt sie 97 % ab (15 Knoten, eine angebundene Teilkarte).
   - Ausgewertet wird **nur die Hauptkarte**, denn spätere Teilkarten liegen in eigenen Koordinatenrahmen. Die Abdeckung steht in `main_map.txt`. Bei fr2_desk gibt es keinen Reset, dort ändert `main_map.py` nichts.
   - **Folgefehler im Tool:** Bei allframes/fr3 bricht das Speichern von `rtabmap_poses.txt` ab („stamps and poses maps should have the same size! stamps=440 poses=36“). `run_rtabmap.sh` exportiert die Posen dann mit `rtabmap-export --poses --poses_format 1 --opt 0` aus der Datenbank (`rtabmap_poses_export.txt`).
     - Format 1 ist dasselbe Format und dieselbe Konvention wie `rtabmap_poses.txt`. Geprüft an default/fr3, wo beide Dateien existieren: identische Posen.
     - `--opt 0` ist nötig, weil in der Datenbank nur die optimierten Posen der letzten Teilkarte gespeichert sind.
   - Auch `rtabmap_rmse.txt` bezieht sich bei fr3 nur auf die zuletzt aktive Teilkarte und ist dort **nicht aussagekräftig**.
5. **Rotations-ATE bei fr3 ist ein Ausrichtungsartefakt:** Die fr3-Trajektorie ist fast eine Gerade, die Querstreuung der Positionen beträgt nur 2 % der Längsstreuung.
   - Die positionsbasierte Umeyama-Ausrichtung (`-va`) kann die Drehung um diese Gerade kaum bestimmen. Das Rotations-ATE ist deshalb hoch (13,0° allframes, 20,0° default).
   - Richtet man stattdessen über die Orientierungen aus, beträgt der Rotationsfehler nur **1,5°** bzw. 2,6°. Die geschätzten Orientierungen sind also gut.
   - Den Translations-ATE betrifft das kaum, weil eine Drehung um die Gerade die Positionen auf ihr nicht verschiebt.
   - **Das Rotations-ATE von fr3 sollte im Paper nicht verwendet werden.**
6. **Zwei Parametervarianten.** Alle anderen Parameter sind Standardwerte von RTAB-Map 0.24.2. Die tatsächlich verwendeten Parameter lassen sich mit `rtabmap-rgbd_dataset --params <rtabmap.db>` aus der Datenbank exportieren.
   - **allframes (Hauptergebnis):** `--Rtabmap/DetectionRate 0 --RGBD/LinearUpdate 0 --RGBD/AngularUpdate 0`. Jeder Frame wird ein Graphknoten.
   - **default (Zusatzzeile):** keine Parameter gesetzt. Neue Knoten entstehen höchstens mit 1 Hz und nur bei Bewegung > 0,1 m bzw. > 0,1 rad. Knoten mit zu kleiner Bewegung werden wieder entfernt und bleiben nur mit `weight = -9` ohne Kanten in der Datenbank (fr2_desk: 11 von 98 Knoten).
   - **Begründung:** Die dichte Trajektorie liefert belastbarere Statistiken, und das Frame-zu-Frame-RPE ist dann mit Systemen vergleichbar, die jeden Frame ausgeben. Der Standardlauf zeigt das vorgesehene Verhalten von RTAB-Map und liefert saubere Loop-Closure-Zahlen.
7. **Loop Closures zählen:** Die `*`-Markierung im Konsolen-Log und die Link-Tabelle zählen jede globale Loop-Closure-Kante (Typ 1).
   - In der Variante allframes verbinden die meisten davon einen Knoten mit einem nur ~10 Frames älteren Knoten. Das ist eine Folge von `Mem/STMSize 10`: Ein Knoten wird erst nach dem Verlassen des STM für die Loop-Suche sichtbar und dann sofort zum gerade gesehenen Bild gematcht.
   - `scripts/loop_stats.py` schlüsselt die Loop Closures deshalb nach dem Zeitabstand der verbundenen Knoten auf. In der Diskussion sollten nur die Zahlen mit großem Zeitabstand verwendet werden.
8. **Laufzeit, deutlich langsamer als Echtzeit:** `rtabmap-rgbd_dataset` verarbeitet die Bilder sequenziell, Odometrie und SLAM laufen in einem Thread nacheinander. Bei 30 Hz stehen 33 ms pro Frame zur Verfügung.
   - **default:** im Mittel 87 ms (fr2_desk) bzw. 54 ms (fr3) pro Frame, also das 2,6- bzw. 1,6-Fache der Sequenzdauer.
   - **allframes:** Jeder Frame löst Loop-Suche und Graphoptimierung aus. Die SLAM-Zeit wächst mit dem Graphen: im Mittel 1076 ms, maximal 8,7 s pro Frame bei fr2_desk (2893 Knoten), 223 ms bei fr3. Gesamt sind das **3608 s für 98,8 s Sequenz (~36-fach)** bzw. 138 s für 15,6 s (~9-fach).
   - Die Variante allframes ist damit **kein Echtzeitbetrieb**. Für die Genauigkeit spielt das keine Rolle, weil kein Frame verworfen wird, bei einem Laufzeitvergleich muss es aber berücksichtigt werden.
   - Gemessen wurde unter WSL2 im Docker-Container. Die Zeiten sind die Summe aus camera, odom und slam aus den Iterationszeilen der Logs. Während des fr2-allframes-Laufs liefen kurzzeitig einige Sekunden lang andere Exporte; bei 3608 s ist das vernachlässigbar.
9. **Koordinatenrahmen:**
   - **evo-Metriken:** Für fr2_desk stimmt das evo-ATE mit `rtabmap_rmse.txt` überein (0.1212 vs. 0.1206 m). Für fr3 ist `rtabmap_rmse.txt` nicht verwendbar, siehe Punkt 4.
   - **Ground Truth fr2_desk:** Sie hat 55 Lücken > 0,05 s, zusammen 25,6 s, die größte 12,0 s. Deshalb lassen sich nur 2174 von 2893 Posen zuordnen (max. 0,01 s Zeitdifferenz), und die evo-Plots zeigen in den Lücken gerade Verbindungsstücke.
   - **Achtung bei der Karte:** `rtabmap_poses.txt` liegt **nicht** im selben Rahmen wie die exportierte Punktwolke. Die Positionen sind gegenüber dem ROS-Kartenrahmen der Punktwolke um 90° um z gedreht. `export_map.sh` exportiert deshalb zusätzlich die Posen im Kartenrahmen (`map_poses.txt`).
   - **Karte im Weltrahmen:** `render_map.py` richtet diese Posen wie `evo_ape -va` per Umeyama auf die Ground Truth aus und wendet dieselbe Transformation auf die Punktwolke an. Karte, Schätzung und Ground Truth liegen so im Weltrahmen des Motion-Capture-Systems (z nach oben, Ursprung auf Bodenhöhe), wie die evo-Trajektorienplots.
   - Bei fr2_desk ist die Karte durch den Maßstabsfehler ebenfalls ~6 % zu groß.
10. **ROS auf dem Host:** Ein gesetzter `PYTHONPATH` von ROS 2 Jazzy mischt fremde Pakete in die venv. `evaluate.sh` ruft evo deshalb mit `env -u PYTHONPATH` auf.

## Ausführung (von Null)

```bash
# 0) Docker in WSL (einmalig, danach "wsl --shutdown" in Windows)
sudo apt install -y docker.io docker-compose-v2 && sudo usermod -aG docker $USER

# 1) Datensätze nach ~/datasets/tum laden und entpacken (Ordnernamen nicht ändern!)
mkdir -p ~/datasets/tum && cd ~/datasets/tum
for p in freiburg2/rgbd_dataset_freiburg2_desk freiburg3/rgbd_dataset_freiburg3_nostructure_texture_far; do
  wget https://vision.in.tum.de/rgbd/dataset/$p.tgz
  tar xzf $(basename $p).tgz
done

# 2) rgb_sync/ und depth_sync/ erzeugen
cd <repo>/rtabmap
scripts/prepare_dataset.sh

# 3) Image laden und RTAB-Map laufen lassen (Rohausgaben nach ~/rtabmap_out, nicht im Repo)
docker compose pull
scripts/run_rtabmap.sh allframes     # Hauptergebnis (fr2_desk dauert ca. 1 h)
scripts/run_rtabmap.sh default       # Zusatzzeile

# 4) Auswertung mit evo (Hauptkarte, Trajektorien, Logs und Loop-Statistik nach results/)
python3 -m venv ~/venvs/ear_rtabmap && ~/venvs/ear_rtabmap/bin/pip install -r requirements.txt
scripts/evaluate.sh

# 5) Dichte Karte und Posen im Kartenrahmen exportieren, im GT-Weltrahmen als Draufsicht rendern
scripts/export_map.sh
source scripts/sequences.sh
for s in "${SEQUENCES[@]}"; do
  env -u PYTHONPATH ~/venvs/ear_rtabmap/bin/python -I scripts/render_map.py \
    ~/rtabmap_out/allframes/$s/map_cloud.ply ~/rtabmap_out/allframes/$s/map_poses.txt \
    ~/datasets/tum/$(seq_dir $s)/groundtruth.txt results/$s/map.png "RTAB-Map, $s"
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

`-va` bedeutet SE(3)-Umeyama-Alignment **ohne** Skalierung. Das ist der Standard für RGB-D-Systeme, weil sie über die Tiefe den metrischen Maßstab kennen sollten. Ein Maßstabsfehler (siehe fr2_desk) geht damit in den ATE ein.

Zusätzlich berechnet das Skript:
- ein RPE pro Meter Wegstrecke (`--delta 1 --delta_unit m`, Datei `rpe_1m_*`)
- ein Rotations-ATE (`-r angle_deg`, Datei `ape_rot.txt`)
- ein ATE mit Skalierung (`-as`, Datei `ape_scale.txt`), nur für den Skalierungsfaktor

### Ausrichtung bei `evo_traj` (nur für die Darstellung)

RTAB-Map gibt die Trajektorie in einem eigenen Weltrahmen aus: Er beginnt im Ursprung, mit der ersten Kamerapose als Bezug. Die Ground Truth liegt dagegen im Rahmen des Motion-Capture-Systems.

- **Ohne Ausrichtung** (Befehl aus der Gruppenvorgabe) zeichnet `evo_traj` beide Trajektorien gegeneinander verschoben und verdreht. Der Plot ist dann nicht interpretierbar.
- **Mit `--align --sync`** werden die Posen zuerst über die Zeitstempel zugeordnet (max. 0,01 s Differenz). Danach wird die Schätzung mit derselben SE(3)-Umeyama-Transformation ohne Skalierung in den Rahmen der Ground Truth gelegt, die `evo_ape -va` intern verwendet. Die Ground Truth selbst bleibt vollständig und unverändert.
- **Die ATE-/RPE-Werte ändert das nicht.** `evo_ape` und `evo_rpe` richten mit `-va` ohnehin selbst aus, und `evo_traj` berechnet keine Fehlermetrik.
- `trajectory_overlay_xy.pdf` ist die 2D-Draufsicht auf die x-y-Ebene der Ground Truth.

**Die Seiten mit roll/pitch/yaw nicht fürs Paper verwenden.** Jedes `evo_traj`-PDF enthält vier Seiten: Trajektorie, x/y/z über die Zeit, roll/pitch/yaw über die Zeit und Geschwindigkeit.

- Euler-Winkel werden gegen den Weltrahmen gemessen und hängen damit von der gewählten Ausrichtung und der Euler-Konvention (`sxyz`) ab. Eine andere Körperkonvention liegt nicht vor: Nach der Ausrichtung weichen die Kamerarahmen nur um das Rotations-ATE ab (geprüft an den archivierten fr1-Läufen, im Mittel ~2°).
- Bei fr3 ist zudem die Ausrichtung selbst schlecht bestimmt (Punkt 5).
- Für einen Vergleich zwischen Systemen sind diese Winkel daher ungeeignet. Fürs Paper geeignet sind die erste Seite (Trajektorie) und ggf. die x/y/z-Seite.

## Ergebnisse: Sequenz fr2_desk

Hauptergebnis: Variante allframes. 2893 Posen, davon 2174 mit Ground Truth zuordenbar (GT-Lücken, siehe Punkt 9). Pfadlänge 21,5 m über die zugeordneten Posen, Dauer 98,8 s, kein Odometrie-Reset.

| Metrik | ATE | RPE |
| --- | --- | --- |
| RMSE | 0.1212 m | 0.0048 m |
| Mean | 0.1188 m | 0.0038 m |
| Median | 0.1251 m | 0.0034 m |
| Std | 0.0238 m | 0.0029 m |
| Max | 0.1668 m | 0.0985 m |
| Min | 0.0643 m | 0.0002 m |

- **Maßstab:** ATE mit Sim(3)-Ausrichtung 0.0164 m, Skalierungsfaktor 0,936 (siehe Punkt 3).
- **Zusatzzeile default:** 87 Posen (66 zuordenbar), ATE RMSE 0.1263 m (mit Skalierung 0.0189 m), RPE RMSE 0.0252 m. Das RPE bezieht sich hier auf Knotenabstände von ~1 s und ist daher nicht direkt mit dem allframes-Wert vergleichbar.
- **Loop Closures:** default 5, alle mit > 10 s Zeitabstand, der größte 89,4 s (Knoten 89 → 1, Rückkehr zum Start). allframes 1302 Kanten, davon 12 mit > 10 s Zeitabstand (größter 89,2 s).
- **Wirkung der Graph-Optimierung (allframes):** Die reine Odometrie (`rtabmap-export --poses --opt 3`) hat einen ATE von 0.1135 m ohne bzw. **0.0682 m mit Skalierung**. Nach der Optimierung sind es 0.1212 m bzw. **0.0164 m**. Mit herausgerechnetem Maßstab verringern Loop Closures und Optimierung den Fehler also etwa um den Faktor 4. Ohne Skalierung verbessert sich der Wert nicht, weil der Maßstabsfehler dominiert und von der Optimierung nicht korrigiert wird.

Dateien in `results/fr2_desk/` (Variante default analog in `results/fr2_desk/default/`):

- `rtabmap_poses.txt`: optimierte Trajektorie im TUM-Format (nur Hauptkarte)
- `ape_plot.pdf`, `rpe_plot.pdf`, `ape.zip`, `rpe.zip`: evo-Plots und -Ergebnisse (Gruppenvorgabe)
- `trajectory_overlay.pdf` (3D) und `trajectory_overlay_xy.pdf` (Draufsicht): Trajektorie SE(3)-ausgerichtet gegen Ground Truth. Seite mit roll/pitch/yaw nicht fürs Paper verwenden.
- `rpe_1m_plot.pdf`, `rpe_1m.zip`: RPE pro Meter (Vorschlag, siehe unten)
- `ape.txt`, `rpe.txt`, `rpe_1m.txt`, `ape_rot.txt`, `ape_scale.txt`, `traj.txt`: evo-Textausgaben
- `rtabmap_rmse.txt`: RTAB-Maps eigene ATE-Berechnung (nur Plausibilitätsprüfung)
- `run_log.txt`, `loop_stats.txt`, `main_map.txt`: Konsolen-Log, Graphstatistik, Teilkarten und Abdeckung
- `map.png`: dichte Punktwolke als 2D-Draufsicht im Weltrahmen der Ground Truth, mit geschätzter Trajektorie (schwarz) und Ground Truth (grau gestrichelt), 300 DPI

## Ergebnisse: Sequenz fr3_nostructure_texture_far

Hauptergebnis: Variante allframes, **nur Hauptkarte** (Tracking-Verlust gegen Ende, siehe Punkt 4). 404 Posen, davon 400 zuordenbar. Abdeckung 14,0 von 15,6 s (89 %), Dauer der ausgewerteten Trajektorie 13,8 s.

| Metrik | ATE | RPE |
| --- | --- | --- |
| RMSE | 0.0439 m | 0.0472 m |
| Mean | 0.0331 m | 0.0360 m |
| Median | 0.0239 m | 0.0267 m |
| Std | 0.0288 m | 0.0306 m |
| Max | 0.2406 m | 0.2105 m |
| Min | 0.0024 m | 0.0026 m |

- **Maßstab:** ATE mit Sim(3)-Ausrichtung 0.0429 m, Skalierungsfaktor 1,007. Hier gibt es keinen nennenswerten Maßstabsfehler.
- **Unruhige Trajektorie:** Die geschätzte Pfadlänge beträgt 15,1 m, die default-Variante mit nur ~1 Knoten/s kommt auf 4,2 m. Das große Frame-zu-Frame-RPE (Mittel 3,6 cm, max. 21 cm) zeigt, dass die Pose von Bild zu Bild springt.
  - Das Zittern steckt schon in der reinen Odometrie (RPE 0.0491 m, Pfadlänge 15,6 m), ist also ein Front-End-Effekt: wenig 3D-Struktur, Szene in ~2 m Entfernung mit entsprechend verrauschter Kinect-Tiefe.
  - Die Graph-Optimierung senkt den ATE von 0.0725 m (Odometrie) auf 0.0439 m, das lokale Zittern beseitigt sie nicht.
- **Zusatzzeile default:** 15 Posen (14 zuordenbar), Abdeckung 97 %, ATE RMSE 0.1136 m, RPE RMSE 0.1063 m.
- **Loop Closures:** keine mit > 2 s Zeitabstand (allframes 153 Kanten, default 2, alle zu Knoten < 1 s zurück). Bei einer fast geraden Fahrt ist das zu erwarten.
- **Rotations-ATE** (13,0° bzw. 20,0°) ist ein Ausrichtungsartefakt, siehe Punkt 5.

Dateien in `results/fr3_nostructure_texture_far/`: wie bei fr2_desk.

## Vergleich der beiden Sequenzen

| Sequenz | Variante | ATE RMSE | ATE RMSE mit Skalierung (Faktor) | RPE RMSE | RPE RMSE (1 m) | Posen (zuordenbar) | Abdeckung | Loop Closures (> 10 s) | Laufzeit |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| fr2_desk | allframes | 0.1212 m | 0.0164 m (0.936) | 0.0048 m | 0.0526 m | 2893 (2174) | 100 % | 12 (von 1302) | 3608 s |
| fr2_desk | default | 0.1263 m | 0.0189 m (0.933) | 0.0252 m | 0.0742 m | 87 (66) | 97 % | 5 (von 5) | 252 s |
| fr3_ntf | allframes | 0.0439 m | 0.0429 m (1.007) | 0.0472 m | 0.0528 m | 404 (400) | 89 % | 0 (von 153) | 138 s |
| fr3_ntf | default | 0.1136 m | 0.1112 m (1.018) | 0.1063 m | 0.1744 m | 15 (14) | 97 % | 0 (von 2) | 25 s |

- fr3_ntf = fr3_nostructure_texture_far.
- **Laufzeit** = Summe der Verarbeitungszeiten pro Frame laut Log. Die Wanduhrzeit inklusive Containerstart beträgt 3636 / 265 / 145 / 29 s.
- **Abdeckung** = Anteil der Sequenzdauer, den die ausgewertete Hauptkarte abdeckt (`main_map.txt`).
- Das Rotations-ATE (fr2_desk: 1,02° allframes / 1,31° default) steht in `ape_rot.txt`. Für fr3 ist es nicht aussagekräftig.

### Hinweis zur Vergleichbarkeit des RPE (Vorschlag für die Gruppe)

Das RPE aus dem Standardbefehl rechnet von Pose zu Pose (`delta = 1` Frame). Bei unterschiedlich dichten Trajektorien hängt der Wert deshalb vor allem vom zeitlichen Abstand der Posen ab, das zeigen allframes (0.0048 m) und default (0.0252 m) auf fr2_desk. Zwischen Systemen mit Keyframe-Trajektorien und solchen mit Posen pro Frame ist das RPE so nur eingeschränkt vergleichbar.

Ein RPE pro Meter Wegstrecke (`--delta 1 --delta_unit m`) hängt weniger von der Posendichte ab.

Einschränkung: Mit den standardmäßig nicht überlappenden Paaren beruht der Wert nur auf wenigen Paaren pro Sequenz. Mit `--all_pairs` wären es deutlich mehr. Das wurde hier nicht geändert, sondern müsste gemeinsam festgelegt werden.

## Beobachtung / Interpretation (ENTWURF, wird noch überarbeitet)

> **Entwurf.** Die endgültige Interpretation folgt. Die folgenden Punkte stützen sich nur auf die eigenen Zahlen oben.

- **fr2_desk: Loop Closure wirkt, korrigiert aber keinen systematischen Sensorfehler.** Nach der Runde um den Tisch erkennt RTAB-Map die Rückkehr zum Start (Loop Closures mit bis zu 89 s Zeitabstand). Bei herausgerechnetem Maßstab verringert die Pose-Graph-Optimierung den ATE gegenüber der reinen Odometrie etwa um den Faktor 4 (0.068 → 0.016 m). Das ist die Situation, für die Graph SLAM gedacht ist: Die zusätzliche Kante verteilt den akkumulierten Drift entlang der Schleife. Der Maßstabsfehler von ~6 % bleibt dagegen bestehen. Er wirkt überall gleich und erzeugt deshalb keinen Widerspruch im Graphen, den die Optimierung auflösen könnte. Ohne Skalierung dominiert er den ATE (0.121 m).
- **fr3_nostructure_texture_far: Grenzen des Front-Ends.** Die Szene ist texturreich, aber flach und weit entfernt. Die visuelle Odometrie liefert eine stark verrauschte Trajektorie und verliert gegen Ende das Tracking (89 % Abdeckung). Ohne Rückkehr an einen bekannten Ort gibt es keine echte Loop Closure. Die Graph-Optimierung verbessert den ATE trotzdem (0.073 → 0.044 m), vermutlich über die vielen Proximity- und Kurzzeit-Kanten zwischen benachbarten Knoten. Den Tracking-Verlust kann sie nicht verhindern.
- **Dichte vs. dünne Graphen:** allframes hat auf beiden Sequenzen ein kleineres ATE als default. Bei fr3 ist der Unterschied deutlich (0.044 vs. 0.114 m), bei fr2_desk gering (0.121 vs. 0.126 m). Bei 14 bzw. 66 zuordenbaren Posen in der Variante default ist dieser Vergleich aber statistisch schwach.
- **Der Preis ist die Laufzeit:** allframes ist bei fr2_desk ~36-mal langsamer als Echtzeit, weil jeder neue Knoten Loop-Suche und Optimierung des wachsenden Graphen auslöst. Das illustriert, warum RTAB-Map im Normalbetrieb Knoten nur mit begrenzter Rate einfügt und eine Speicherverwaltung (STM/WM/LTM) besitzt.
- **Karten:** Die dichten Punktwolken (`map.png`) zeigen bei fr2_desk den Schreibtisch mit Gegenständen und bei fr3 die Poster am Boden deutlich erkennbar. Eine quantitative Kartenbewertung wurde nicht durchgeführt. Ob Doppelkonturen vorhanden sind, sollte in der vollen Punktwolke geprüft werden (`rtabmap-databaseViewer` oder die `.ply` in einem Viewer).

## Archiv: fr1_xyz und fr1_desk

Die ursprünglich vereinbarten Sequenzen fr1_xyz und fr1_desk wurden durch fr2_desk und fr3_nostructure_texture_far ersetzt. Die damaligen Ergebnisse liegen unverändert in `results/archiv_fr1/` und sind in der Git-Historie dokumentiert (Commits bis `086ff90`, README-Stand dort).

Kurzüberblick, Variante allframes:

| Sequenz | ATE RMSE | RPE RMSE | Posen | Loop Closures (> 10 s) |
| --- | --- | --- | --- | --- |
| fr1_xyz | 0.0120 m | 0.0068 m | 792 | 11 |
| fr1_desk | 0.0241 m | 0.0098 m | 573 | 16 |

Die archivierten Skripte liefen damals mit fest eingetragenen fr1-Pfaden. Mit dem heutigen Stand lassen sich die Läufe reproduzieren, indem man in `scripts/sequences.sh` `SEQUENCES=(fr1_xyz fr1_desk)` setzt.
