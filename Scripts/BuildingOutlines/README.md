# Building outlines (SOL_MAIN_DATA.GEO.BuildingOutlines)

Our own copy of [Overture Maps](https://overturemaps.org) building outlines, so the public AI quoting server
(`mcp.mysolasta.com`) can measure a home that OpenStreetMap has not drawn. The API serves them at
`GET api/public/building-outlines`, reading SOL_MAIN's `MAC.vwBuildingOutlines`. The table lives in its own database,
`SOL_MAIN_DATA` (`Databases/SOL_MAIN_DATA`), created by `Scripts/deploy/Deploy_20270102_1845_SOL_MAIN_DATA_BuildingOutlines.ps1`.

Overture's buildings combine OpenStreetMap, Esri Community Maps and Microsoft building footprints. They are
licensed ODbL: anything that shows a measurement from them credits
"© OpenStreetMap contributors, Overture Maps Foundation".

## Load or refresh

On a Windows PC with Python 3.11+, after the deploy wrapper has run on that server:

```powershell
cd Scripts\BuildingOutlines
pip install pyarrow shapely requests
python build.py --out out                 # Utah, latest release: about 10 minutes, 1.7 million rows
.\Load-BuildingOutlines.ps1 -Server DESKTOP-GAHBRKG -Folder out                      # Dev, Windows auth
.\Load-BuildingOutlines.ps1 -Server SOLITMDB001 -CredentialName Prod -Folder out    # Prod, saved SQL login
```

- `build.py --bbox=west,south,east,north` builds another area (write `=`, because the values are negative);
  `--release 2026-12-16.0` picks a release instead of the latest.
- `Load-BuildingOutlines.ps1` can be run again after a failure: rows already loaded are skipped. It ends by
  rebuilding the table with page compression, which locks it for under a minute.
- A refresh (Overture publishes about monthly): build a newer release, then load it with
  `-RemoveOtherReleases`, which deletes the older release's rows once the new one is in.
- `out\` is large (about 450 MB for Utah) and is not needed after loading. Never commit it.

## Grid cells

`GridCell = (floor(latitude * 500) + 45000) * 1000000 + floor(longitude * 500) + 90000`. A building is filed in
every cell its bounding box touches, so a lookup reads only the cells around a point. `build.py`
(`CELLS_PER_DEGREE`) and the API (`BuildingOutlineCells`) must agree.
