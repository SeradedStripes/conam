module db

// max_threads_per_board is the active thread slot limit for each board.
pub const max_threads_per_board = 120

// Anonymous posting identity shown until accounts land.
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
