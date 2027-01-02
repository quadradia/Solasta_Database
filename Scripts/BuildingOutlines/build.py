"""Writes tab-separated files of Overture Maps building outlines for an area, for MAC.BuildingOutlines.

    python build.py --out out                      # Utah, the latest release
    python build.py --bbox=-111.74,40.18,-111.56,40.33 --out out-provo

Reads Overture's public GeoParquet files over HTTPS (ranged reads, only the row groups inside the box), keeps each
building's outer ring, and files it under every grid cell its box touches. Output: outlines-0001.tsv, ... (GridCell,
SourceId, Source, Points) and release.txt. Load them with Load-BuildingOutlines.ps1 (see README.md).
Needs: pip install pyarrow shapely requests
"""

import argparse
import concurrent.futures
import io
import csv
import json
import math
import re
from pathlib import Path

import pyarrow.parquet as pq
import requests
from shapely import wkb

BASE = "https://overturemaps-us-west-2.s3.us-west-2.amazonaws.com/"
UTAH = (-114.06, 36.99, -109.03, 42.01)
CELLS_PER_DEGREE = 500  # keep in step with MAC.BuildingOutlines.GridCell and the API (BuildingOutlineCells)
ROWS_PER_FILE = 250_000
MIN_PERIMETER_M, MAX_PERIMETER_M = 15, 700  # sheds and malls are left out; the Worker checks again in feet

session = requests.Session()


class RangeFile(io.RawIOBase):
    """A remote file read with HTTP Range requests, so only the footer and the row groups needed are fetched."""

    def __init__(self, url: str):
        self.url, self.pos = url, 0
        self.size = int(session.head(url, timeout=60).headers["Content-Length"])

    def seekable(self): return True
    def readable(self): return True
    def tell(self): return self.pos

    def seek(self, offset, whence=0):
        self.pos = {0: offset, 1: self.pos + offset, 2: self.size + offset}[whence]
        return self.pos

    def readinto(self, buffer):
        n = min(len(buffer), self.size - self.pos)
        if n <= 0:
            return 0
        data = session.get(self.url, headers={"Range": f"bytes={self.pos}-{self.pos + n - 1}"}, timeout=300).content
        buffer[:len(data)] = data
        self.pos += len(data)
        return len(data)


def open_parquet(key: str) -> pq.ParquetFile:
    return pq.ParquetFile(io.BufferedReader(RangeFile(BASE + key), buffer_size=1 << 22))


def latest_release() -> str:
    text = session.get(BASE, params={"list-type": "2", "prefix": "release/", "delimiter": "/"}, timeout=60).text
    return sorted(re.findall(r"<Prefix>release/([^<]+)/</Prefix>", text))[-1]


def building_files(release: str) -> list[str]:
    prefix = f"release/{release}/theme=buildings/type=building/"
    text = session.get(BASE, params={"list-type": "2", "prefix": prefix}, timeout=60).text
    return re.findall(r"<Key>([^<]+\.parquet)</Key>", text)


def row_groups_in(key: str, box) -> tuple[str, list[int]]:
    meta = open_parquet(key).metadata
    found = []
    for i in range(meta.num_row_groups):
        group, stats = meta.row_group(i), {}
        for j in range(group.num_columns):
            column = group.column(j)
            if column.path_in_schema.startswith("bbox.") and column.statistics and column.statistics.has_min_max:
                stats[column.path_in_schema] = (column.statistics.min, column.statistics.max)
        if len(stats) == 4 and stats["bbox.xmax"][1] >= box[0] and stats["bbox.xmin"][0] <= box[2] \
                and stats["bbox.ymax"][1] >= box[1] and stats["bbox.ymin"][0] <= box[3]:
            found.append(i)
    return key, found


def cell_of(lat: float, lon: float) -> int:
    return (math.floor(lat * CELLS_PER_DEGREE) + 90 * CELLS_PER_DEGREE) * 1_000_000 \
        + (math.floor(lon * CELLS_PER_DEGREE) + 180 * CELLS_PER_DEGREE)


def meters(a, b) -> float:
    dlat = (b[1] - a[1]) * 111_132
    dlon = (b[0] - a[0]) * 111_320 * math.cos(math.radians(a[1]))
    return math.hypot(dlat, dlon)


def rows_for(record) -> list[tuple[int, str, str, str]]:
    box = record["bbox"]
    if not (BOX[0] <= (box["xmin"] + box["xmax"]) / 2 <= BOX[2] and BOX[1] <= (box["ymin"] + box["ymax"]) / 2 <= BOX[3]):
        return []
    shape = wkb.loads(record["geometry"])
    if shape.geom_type == "MultiPolygon":
        shape = max(shape.geoms, key=lambda g: g.area)
    if shape.geom_type != "Polygon":
        return []
    ring = list(shape.exterior.coords)
    perimeter = sum(meters(ring[i - 1], ring[i]) for i in range(1, len(ring)))
    if not MIN_PERIMETER_M <= perimeter <= MAX_PERIMETER_M:
        return []
    points = json.dumps([[round(lat, 7), round(lon, 7)] for lon, lat in ring], separators=(",", ":"))
    source = ((record["sources"] or [{}])[0] or {}).get("dataset") or "Overture"
    cells = {cell_of(lat, lon) for lat in (box["ymin"], box["ymax"]) for lon in (box["xmin"], box["xmax"])}
    return [(cell, record["id"], source, points) for cell in cells]


def main() -> None:
    global BOX
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--release", help="Overture release, such as 2026-12-16.0 (default: the latest)")
    parser.add_argument("--bbox", help="west,south,east,north in degrees (default: Utah)")
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    BOX = tuple(float(v) for v in args.bbox.split(",")) if args.bbox else UTAH
    release = args.release or latest_release()
    args.out.mkdir(parents=True, exist_ok=True)
    for old in args.out.glob("outlines-*.tsv"):
        old.unlink()

    files = building_files(release)
    print(f"Release {release}: reading the footers of {len(files)} files...")
    with concurrent.futures.ThreadPoolExecutor(16) as pool:
        wanted = [(k, g) for k, g in pool.map(lambda k: row_groups_in(k, BOX), files) if g]
    print(f"{sum(len(g) for _, g in wanted)} row groups in {len(wanted)} files cover the box.")

    total, buildings, part, out, writer = 0, 0, 0, None, None
    for key, groups in wanted:
        for group in groups:
            for record in open_parquet(key).read_row_group(group, columns=["id", "bbox", "geometry", "sources"]).to_pylist():
                rows = rows_for(record)
                if not rows:
                    continue
                buildings += 1
                for cell, source_id, source, points in rows:
                    if total % ROWS_PER_FILE == 0:
                        if out:
                            out.close()
                        part += 1
                        out = open(args.out / f"outlines-{part:04d}.tsv", "w", encoding="utf-8", newline="")
                        writer = csv.writer(out, delimiter="\t", lineterminator="\n", quoting=csv.QUOTE_NONE)
                    writer.writerow((cell, source_id, source.replace("\t", " "), points))
                    total += 1
        print(f"  {buildings:,} buildings so far")
    if out:
        out.close()
    (args.out / "release.txt").write_text(release + "\n", encoding="utf-8")
    print(f"Done: {buildings:,} buildings, {total:,} rows in {part} files under {args.out}.")
    print("Next: .\\Load-BuildingOutlines.ps1 -Server <server> -Folder " + str(args.out))


if __name__ == "__main__":
    main()
