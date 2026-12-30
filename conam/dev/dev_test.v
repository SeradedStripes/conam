module dev

import db

fn test_create_and_list_threads_newest_first() {
	mut store := new_store()
	first := store.create_thread('a', 'first', 'body one')!
	second := store.create_thread('a', 'second', 'body two')!
	assert first.uid != second.uid
	assert first.author_name == 'Anonymous'
	assert first.author_id == '0000000000'

	list := store.threads('a')!
	assert list.len == 2
	assert list[0].subject == 'second'
	assert list[1].subject == 'first'

	other := store.threads('b')!
	assert other.len == 0
}

fn test_threads_prune_to_board_limit() {
	mut store := new_store()
	for i in 0 .. db.max_threads_per_board + 5 {
		store.create_thread('a', 'thread ${i}', 'body')!
	}
	list := store.threads('a')!
	assert list.len == db.max_threads_per_board
	assert list[0].subject == 'thread ${db.max_threads_per_board + 4}'
	assert list[list.len - 1].subject == 'thread 5'
}
