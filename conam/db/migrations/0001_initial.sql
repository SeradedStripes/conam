CREATE TABLE boards (
	slug TEXT PRIMARY KEY CHECK (slug ~ '^[a-z]+$'),
	name TEXT NOT NULL,
	description TEXT NOT NULL,
	donor_only_threads BOOLEAN NOT NULL DEFAULT FALSE,
	sort_order INTEGER NOT NULL DEFAULT 0,
	created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO boards (slug, name, description, donor_only_threads, sort_order) VALUES
	('a', 'Anime & Manga', 'Anime & Manga', FALSE, 1),
	('r', 'Rakugaki', 'Rakugaki', FALSE, 2),
	('p', 'Politics', 'Politics', FALSE, 3),
	('b', 'Random', 'Random', FALSE, 4),
	('n', 'Nature and animals', 'Nature and animals', FALSE, 5),
	('s', 'Sports', 'Sports', FALSE, 6),
	('v', 'Video games', 'Video games', FALSE, 7),
	('l', 'Literature', 'Literature', FALSE, 8),
	('m', 'Music', 'Music', FALSE, 9),
	('do', 'Donors', 'Donor-exclusive thread creation', TRUE, 10),
	('don', 'Mafia', 'Mafia-related discussions', FALSE, 11),
	('cal', 'Calls', 'Public voice calls and discussions', FALSE, 12);
