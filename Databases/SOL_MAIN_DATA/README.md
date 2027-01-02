# SOL_MAIN_DATA

A second database next to SOL_MAIN on the same SQL Server (Dev `DESKTOP-GAHBRKG`, Prod `SOLITMDB001`) for large
reference data that should not grow SOL_MAIN or its backups. Each kind of data gets its own schema:

| Schema | Holds | Loaded by | Read by |
|---|---|---|---|
| `GEO` | `BuildingOutlines`: Overture Maps building outlines for address estimates | `Scripts/BuildingOutlines` | the API, through SOL_MAIN's `MAC.vwBuildingOutlines` |

- `Create_SOL_MAIN_DATA.sql` creates the database and everything in it, and is safe to run again. Add new objects
  there with `IF ... IS NULL` guards, in the constitution's column order.
- The API keeps one connection string (SOL_MAIN). It reads this database through views in SOL_MAIN, which the AGC
  generates like any other view. So the API's login needs a user here with read access to the schema it reads;
  `Create_SOL_MAIN_DATA.sql` grants `GEO` to `solasta-api`.
- The view names the database, so Dev and Prod both use the name `SOL_MAIN_DATA`.
- Recovery model SIMPLE: everything here can be loaded again from its source.
