module db

import boards
import os

fn test_migration_registry_is_ordered() {
	list := migrations()
	assert list.len > 0
	mut previous := 0
	for migration in list {
		assert migration.version > previous
		assert migration.name != ''
		assert migration.source.trim_space() != ''
		previous = migration.version
	}
	assert list[0].version == 1
	assert list[0].name == 'initial'
}

fn test_split_sql_statements_keeps_semicolons_in_strings() {
	statements := split_sql_statements("insert into t values ('a;b');\nselect 'it''s';")
	assert statements.len == 2
	assert statements[0].contains("'a;b'")
	assert statements[1].contains("'it''s'")
}

fn test_split_sql_statements_skips_comments() {
	statements := split_sql_statements('-- lead; comment\nselect 1; /* block; */ select 2;')
	assert statements.len == 2
	assert statements[0].trim_space() == 'select 1'
	assert statements[1].trim_space() == 'select 2'
}

$if conam_pg ? {
	fn test_pg_bool() {
		assert pg_bool('t')
		assert pg_bool('true')
		assert pg_bool('TRUE')
		assert pg_bool('1')
		assert !pg_bool('f')
		assert !pg_bool('false')
		assert !pg_bool('')
	}
}

fn test_new_postgres_rejects_empty_conninfo() {
	new_postgres('  ') or {
		$if conam_pg ? {
			assert err.msg().contains('connection string is empty')
		} $else {
			assert err.msg().contains('not compiled in')
		}
		return
	}
	assert false
}

// test_postgres_live exercises a real server when CONAM_TEST_DATABASE_URL is set.
fn test_postgres_live() {
	conninfo := os.getenv('CONAM_TEST_DATABASE_URL')
	if conninfo.trim_space() == '' {
		return
	}
	mut client := new_postgres(conninfo)!
	defer {
		client.close() or {}
	}
	client.init()!
	// A second init must be a no-op, not a re-run of the seed inserts.
	client.init()!
	assert client.ping()!

	list := client.boards()!
	assert list.len == 12
	assert list[0].slug == 'a'
	assert list[0].name == 'Anime & Manga'
	assert list[11].slug == 'cal'

	board, found := client.board_by_slug('do')!
	assert found
	assert board.donor_only_threads
	assert board.label() == '/do/'

	_, missing_found := client.board_by_slug('nope')!
	assert !missing_found

	// The seeded catalogue must stay in step with the static one.
	assert list.map(it.slug) == boards.initial_boards().map(it.slug)

	// Posting a thread stores it and lists it newest-first.
	subject := 'live test ${new_uid()!}'
	created := client.create_thread('a', subject, 'live test body')!
	assert created.board_slug == 'a'
	assert created.created_at.len == 16
	thread_list := client.threads('a')!
	assert thread_list.len > 0
	assert thread_list[0].uid == created.uid
	assert thread_list[0].subject == subject
	assert thread_list[0].reply_count == 0

	// A reply is stored, listed oldest-first, and bumps the count.
	reply := client.create_reply(created.uid, '', 'live reply body')!
	assert reply.thread_uid == created.uid
	reply_list := client.replies(created.uid)!
	assert reply_list.len == 1
	assert reply_list[0].uid == reply.uid

	targeted := client.create_reply(created.uid, reply.uid, 'targeted reply body')!
	assert targeted.reply_to_uid == reply.uid
	assert client.replies(created.uid)!.len == 2

	fetched, thread_found := client.thread_by_uid(created.uid)!
	assert thread_found
	assert fetched.reply_count == 2

	_, thread_missing := client.thread_by_uid('nope-not-a-thread')!
	assert !thread_missing
}
