# SQL

Files run in numeric order.

| Prefix | Purpose |
|---|---|
| `01_` | schema (tables, keys) |
| `02_` | data quality checks |
| `10_`+ | one file per business question |

Run a file against the Docker database:

```bash
docker compose exec db psql -U analyst -d olist -f /sql/<file>.sql
```

On Windows Git Bash, prefix the command with `MSYS_NO_PATHCONV=1` so `/sql/...` is not
rewritten to a Windows path.

`02_quality_checks.sql` ends with the scope and cleaning decisions (D1 to D15) that every
analysis file follows.
