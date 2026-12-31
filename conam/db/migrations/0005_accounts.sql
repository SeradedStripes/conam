CREATE TABLE accounts (
	uid TEXT PRIMARY KEY,
	password_hash TEXT NOT NULL,
	current_alias TEXT NOT NULL DEFAULT '',
	author_id TEXT NOT NULL UNIQUE,
	created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE aliases (
	uid TEXT PRIMARY KEY,
	account_uid TEXT NOT NULL REFERENCES accounts(uid) ON DELETE CASCADE,
	name TEXT NOT NULL,
	created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_aliases_name_lower ON aliases (lower(name));
CREATE UNIQUE INDEX idx_aliases_account_unique ON aliases (account_uid);

CREATE TABLE sessions (
	token_hash TEXT PRIMARY KEY,
	account_uid TEXT NOT NULL REFERENCES accounts(uid) ON DELETE CASCADE,
	created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
	expires_at TIMESTAMPTZ NOT NULL DEFAULT (now() + interval '30 days')
);

CREATE INDEX idx_sessions_account ON sessions (account_uid);

CREATE TABLE used_author_ids (
	author_id TEXT PRIMARY KEY,
	created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
