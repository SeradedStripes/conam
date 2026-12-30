module boards

pub struct Board {
pub:
	slug        string
	name        string
	description string
	// donor_only_threads means only Donors may create threads on this board.
	donor_only_threads bool
}

// initial_boards returns the boards defined for the single Conam instance.
pub fn initial_boards() []Board {
	return [
		Board{
			slug:        'a'
			name:        'Anime & Manga'
			description: 'Anime & Manga'
		},
		Board{
			slug:        'r'
			name:        'Rakugaki'
			description: 'Rakugaki'
		},
		Board{
			slug:        'p'
			name:        'Politics'
			description: 'Politics'
		},
		Board{
			slug:        'b'
			name:        'Random'
			description: 'Random'
		},
		Board{
			slug:        'n'
			name:        'Nature and animals'
			description: 'Nature and animals'
		},
		Board{
			slug:        's'
			name:        'Sports'
			description: 'Sports'
		},
		Board{
			slug:        'v'
			name:        'Video games'
			description: 'Video games'
		},
		Board{
			slug:        'l'
			name:        'Literature'
			description: 'Literature'
		},
		Board{
			slug:        'm'
			name:        'Music'
			description: 'Music'
		},
		Board{
			slug:               'do'
			name:               'Donors'
			description:        'Donor-exclusive thread creation'
			donor_only_threads: true
		},
		Board{
			slug:        'don'
			name:        'Mafia'
			description: 'Mafia-related discussions'
		},
		Board{
			slug:        'cal'
			name:        'Calls'
			description: 'Public voice calls and discussions'
		},
	]
}

// by_slug returns the board with the given slug.
// The slug is matched case-sensitively and without surrounding slashes.
pub fn by_slug(slug string) !Board {
	for board in initial_boards() {
		if board.slug == slug {
			return board
		}
	}
	return error('board not found: ${slug}')
}

// label returns the board address as displayed to users, for example `/a/`.
pub fn (b Board) label() string {
	return '/${b.slug}/'
}
