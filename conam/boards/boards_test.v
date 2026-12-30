module boards

fn test_initial_boards_match_spec() {
	list := initial_boards()
	assert list.len == 12
	assert list[0].slug == 'a'
	assert list[0].name == 'Anime & Manga'
	assert list[9].slug == 'do'
	assert list[9].donor_only_threads
	assert list[11].slug == 'cal'
}

fn test_by_slug() {
	board := by_slug('cal')!
	assert board.label() == '/cal/'
	assert board.description == 'Public voice calls and discussions'
}

fn test_by_slug_rejects_unknown() {
	by_slug('nope') or {
		assert err.msg().contains('board not found')
		return
	}
	assert false
}

fn test_slugs_are_unique() {
	mut seen := map[string]bool{}
	for board in initial_boards() {
		assert !seen[board.slug]
		seen[board.slug] = true
	}
}
