module dev

import db

fn test_create_and_list_threads_newest_first() {
	mut store := new_store()
	first := store.create_thread('a', 'first', 'body one', db.anonymous_author_name, db.anonymous_author_id)!
	second := store.create_thread('a', 'second', 'body two', db.anonymous_author_name, db.anonymous_author_id)!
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

fn test_replies_order_bump_and_count() {
	mut store := new_store()
	first := store.create_thread('a', 'first thread', 'op one', db.anonymous_author_name, db.anonymous_author_id)!
	second := store.create_thread('a', 'second thread', 'op two', db.anonymous_author_name, db.anonymous_author_id)!
	assert store.threads('a')![0].uid == second.uid

	store.create_reply(first.uid, '', 'reply one', db.anonymous_author_name, db.anonymous_author_id)!
	store.create_reply(first.uid, '', 'reply two', db.anonymous_author_name, db.anonymous_author_id)!

	list := store.replies(first.uid)!
	assert list.len == 2
	assert list[0].body == 'reply one'
	assert list[1].body == 'reply two'

	bumped := store.threads('a')!
	assert bumped[0].uid == first.uid
	assert bumped[0].reply_count == 2

	thread, found := store.thread_by_uid(first.uid)!
	assert found
	assert thread.reply_count == 2

	_, missing := store.thread_by_uid('nope')!
	assert !missing
}

fn test_account_alias_and_session_lifecycle() {
	mut store := new_store()
	account := store.create_account('stored-hash', 'alice')!
	assert account.current_alias == 'alice'
	assert account.author_id.len == 10 && account.author_id != '0000000000'

	by_id, found_id := store.account_by_login(account.author_id)!
	assert found_id && by_id.uid == account.uid
	by_alias, found_alias := store.account_by_login('ALICE')!
	assert found_alias && by_alias.uid == account.uid

	store.rename_alias(account.uid, 'alice2')!
	current, _ := store.account_by_login('alice2')!
	assert current.current_alias == 'alice2'
	_, old_alias := store.account_by_login('alice')!
	assert !old_alias

	store.rename_alias(account.uid, '')!
	cleared, cleared_found := store.account_by_login(account.author_id)!
	assert cleared_found && cleared.current_alias == ''
	store.rename_alias(account.uid, 'alice2')!

	// Duplicate aliases are allowed across accounts.
	other := store.create_account('other-hash', 'othername')!
	store.rename_alias(other.uid, 'alice2')!
	earliest, earliest_found := store.account_by_login('alice2')!
	assert earliest_found && earliest.uid == account.uid
	store.rename_alias(other.uid, '')!

	store.set_password_hash(account.uid, 'new-hash')!
	updated, _ := store.account_by_login('alice2')!
	assert updated.password_hash == 'new-hash'

	store.create_session(account.uid, 'token-hash')!
	session_account, session_found := store.account_by_session('token-hash')!
	assert session_found && session_account.uid == account.uid
	store.delete_session('token-hash')!
	_, after_logout := store.account_by_session('token-hash')!
	assert !after_logout

	// Deletion removes the account and retires its author id forever.
	old_author_id := account.author_id
	store.create_session(account.uid, 'token-hash-2')!
	store.delete_account(account.uid)!
	_, gone_by_id := store.account_by_login(old_author_id)!
	assert !gone_by_id
	_, gone_by_alias := store.account_by_login('alice2')!
	assert !gone_by_alias
	_, gone_session := store.account_by_session('token-hash-2')!
	assert !gone_session
	replacement := store.create_account('hash-2', 'alice2')!
	assert replacement.author_id != old_author_id
}

fn test_threads_prune_to_board_limit() {
	mut store := new_store()
	for i in 0 .. db.max_threads_per_board + 5 {
		store.create_thread('a', 'thread ${i}', 'body', db.anonymous_author_name, db.anonymous_author_id)!
	}
	list := store.threads('a')!
	assert list.len == db.max_threads_per_board
	assert list[0].subject == 'thread ${db.max_threads_per_board + 4}'
	assert list[list.len - 1].subject == 'thread 5'
}
