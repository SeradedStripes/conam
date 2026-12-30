# Migrations

- One numbered SQL file per migration, statements separated by semicolons.
- Register each file in `migrations()` in `migrations.v`.
- The `version` must match the file prefix and keep increasing.
- Applied versions are recorded in the `schema_migrations` table.
- Pending migrations run in order, each in its own transaction.

## Engine note

- These files are PostgreSQL dialect (for example `TIMESTAMPTZ`, `now()`).
- They live with `postgres.v` as the replaceable engine layer.
- When the in-house database replaces PostgreSQL, re-express these files for the new engine.
- Keep the same version numbers and names so applied state stays comparable.
