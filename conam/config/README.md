# Config

- Default file: `/etc/conam/config.json` (missing default is fine).
- `CONAM_CONFIG` points at a different file (missing named file is an error).
- Environment variables override file values.

| Variable | Field |
| --- | --- |
| `CONAM_WEB_ADDR` | `web_addr` |
| `CONAM_DATA_DIR` | `data_dir` |
| `CONAM_DATABASE_URL` | `database_url` |

## Flags

- Boolean map in the config file, read with `Config.enabled(name)`.
- Unset means disabled.
- No flags are defined yet.
