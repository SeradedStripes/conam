module db

// max_threads_per_board is the active thread slot limit for each board.
pub const max_threads_per_board = 120

// Anonymous posting identity used when nobody is logged in.
pub const anonymous_author_name = 'Anonymous'
pub const anonymous_author_id = '0000000000'

// Thread is one discussion thread, holding its opening post.
// Timestamps are display-ready `YYYY-MM-DD HH:MM` strings in UTC.
pub struct Thread {
pub mut:
	uid              string
	board_slug       string
	subject          string
	body             string
	author_name      string
	author_id        string
	reply_count      int
	created_at       string
	last_activity_at string
}

// Account is one registered login.
// One account has exactly one alias and logs in with one password.
pub struct Account {
pub mut:
	uid           string
	password_hash string
	// current_alias is the one alias, or '' to post as Anonymous.
	current_alias string
	// author_id is the permanent ten digit numeric posting id.
	author_id  string
	created_at string
}

// Alias is one posting name owned by an account.
pub struct Alias {
pub:
	uid         string
	account_uid string
	name        string
	created_at  string
}

// Post is one reply inside a thread.
pub struct Post {
pub:
	uid        string
	thread_uid string
	// reply_to_uid is the post this reply targets, or '' for the opening post.
	reply_to_uid string
	body         string
	author_name  string
	author_id    string
	created_at   string
}
