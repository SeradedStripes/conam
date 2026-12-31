# DB

- The rest of Conam depends only on the `Store` interface in `store.v`.
- PostgreSQL is the current engine, implemented in `postgres.v` via `db.pg` (libpq).
- `Client.init()` creates the migration table and applies pending migrations.

## Store contract

- `boards()` returns every board in display order.
- `board_by_slug(slug)` returns the board plus `found`.
- `threads(board_slug)` returns a board's threads, most recent activity first.
- `create_thread(board_slug, subject, body, author_name, author_id)` stores a thread.
- `thread_by_uid(uid)` returns the thread plus `found`.
- `replies(thread_uid)` returns a thread's replies, oldest first.
- `create_reply(thread_uid, reply_to_uid, body, author_name, author_id)` stores a reply and bumps the thread.
- A `reply_to_uid` of `''` (or the thread uid) targets the opening post.
- `create_account(password_hash, alias)` registers an account with its one alias.
- Duplicate aliases are allowed across accounts.
- `account_by_login(login)` finds an account by numeric author id or alias.
- Duplicate aliases resolve to the earliest matching account.
- `rename_alias(account_uid, alias)` changes an account's one alias, or clears it with `''`.
- `delete_account(account_uid)` permanently removes an account.
- A deleted account's author id is retired and must never be reused.
- `set_password_hash(account_uid, password_hash)` replaces an account's password hash.
- `create_session(account_uid, token_hash)` stores a hashed session token.
- `account_by_session(token_hash)` finds an account behind a session token.
- `delete_session(token_hash)` forgets a session token.
- Boards keep at most 120 active threads, pruning the least recently active.
- Thread timestamps are display-ready `YYYY-MM-DD HH:MM` strings in UTC.
- Unknown slugs return `found=false` with no error.
- Failed queries return an error.
- Callers must not assume PostgreSQL types, SQL dialect, or `$1` parameters.

## Migrations

- SQL files in `migrations/`, embedded into the binary.
- Add a numbered `.sql` file and register it in `migrations()` in `migrations.v`.
- Each migration runs in one transaction on one pinned connection.
- See `migrations/README.md`.

## Replacing the engine

- PostgreSQL is temporary, pending the in-house V-native database.
- Only `postgres.v`, `migrations/`, and the libpq build dependencies are PostgreSQL-specific.
- To replace it, write a new client implementing `Store` plus an `init` step.
- Re-express the migrations for the new engine, keeping versions and names.
- Swap the constructor call in `main.v`, then drop the libpq dependency.
- `web`, `dev`, and feature modules should not change.

## Running against PostgreSQL

- The PostgreSQL driver is opt-in via the `conam_pg` compile-time flag.
- Plain builds (`just run`, `just test`) need no libpq and use the in-memory `dev` store.
- With `-d conam_pg`, the build requires libpq headers and library (for example `libpq-dev` on Debian/Ubuntu, `postgresql-libs` on Arch).
- Release and OCI builds pass `-d conam_pg`.
- With the flag absent, configuring `CONAM_DATABASE_URL` fails with a clear rebuild hint.

```sh
just run-postgres
CONAM_DATABASE_URL=postgres://conam@127.0.0.1:5432/conam just run-postgres
```

- Set `CONAM_DATABASE_URL` to a libpq connection string, for example `postgres://conam@127.0.0.1:5432/conam`.
- The binary links libpq dynamically until the in-house engine lands.

```sh
CONAM_TEST_DATABASE_URL=postgres://conam@127.0.0.1:5432/conam_test v -cc gcc -d conam_pg test conam/db/
```

- Without `CONAM_TEST_DATABASE_URL`, the live test above is skipped.
