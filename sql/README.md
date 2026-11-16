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
