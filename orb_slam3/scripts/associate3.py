#!/usr/bin/env python3
"""Ordnet RGB- und Tiefenbilder einer TUM-RGB-D-Sequenz ueber die Zeitstempel zu.
Aufruf: python3 associate3.py rgb.txt depth.txt > associations.txt
"""
import sys


def read_file_list(filename):
    with open(filename) as handle:
        data = handle.read()
    entries = {}
    for line in data.replace(",", " ").replace("\t", " ").split("\n"):
        if not line or line.startswith("#"):
            continue
        parts = [v.strip() for v in line.split(" ") if v.strip()]
        if len(parts) > 1:
            entries[float(parts[0])] = parts[1:]
    return entries


def associate(first, second, offset=0.0, max_difference=0.02):
    candidates = [
        (abs(a - (b + offset)), a, b)
        for a in first
        for b in second
        if abs(a - (b + offset)) < max_difference
    ]
    candidates.sort()
    free_first = set(first)
    free_second = set(second)
    matches = []
    for _, a, b in candidates:
        if a in free_first and b in free_second:
            free_first.remove(a)
            free_second.remove(b)
            matches.append((a, b))
    matches.sort()
    return matches


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Aufruf: python3 associate3.py rgb.txt depth.txt > associations.txt")
    first = read_file_list(sys.argv[1])
    second = read_file_list(sys.argv[2])
    pairs = associate(first, second)
    for a, b in pairs:
        print("%f %s %f %s" % (a, " ".join(first[a]), b, " ".join(second[b])))
    print("%d Paare erzeugt" % len(pairs), file=sys.stderr)
