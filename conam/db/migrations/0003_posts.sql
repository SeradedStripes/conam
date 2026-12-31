CREATE TABLE posts (
	uid TEXT PRIMARY KEY,
	thread_uid TEXT NOT NULL REFERENCES threads(uid) ON DELETE CASCADE,
	body TEXT NOT NULL,
	author_name TEXT NOT NULL,
	author_id TEXT NOT NULL,
	created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_posts_thread_created ON posts (thread_uid, created_at ASC);
