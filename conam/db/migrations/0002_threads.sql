CREATE TABLE threads (
	uid TEXT PRIMARY KEY,
	board_slug TEXT NOT NULL REFERENCES boards(slug) ON DELETE CASCADE,
	subject TEXT NOT NULL DEFAULT '',
	body TEXT NOT NULL,
	author_name TEXT NOT NULL,
	author_id TEXT NOT NULL,
	created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
	last_activity_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_threads_board_activity ON threads (board_slug, last_activity_at DESC, created_at DESC);
