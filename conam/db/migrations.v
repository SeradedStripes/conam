module db

import strings

// Migration is one versioned schema step.
// The SQL source is engine dialect, so migrations belong to the engine layer.
pub struct Migration {
pub:
	version int
	name    string
	source  string
}

fn migrations() []Migration {
	return [
		Migration{
			version: 1
			name:    'initial'
			source:  $embed_file('migrations/0001_initial.sql').to_string()
		},
		Migration{
			version: 2
			name:    'threads'
			source:  $embed_file('migrations/0002_threads.sql').to_string()
		},
		Migration{
			version: 3
			name:    'posts'
			source:  $embed_file('migrations/0003_posts.sql').to_string()
		},
		Migration{
			version: 4
			name:    'post_parents'
			source:  $embed_file('migrations/0004_post_parents.sql').to_string()
		},
		Migration{
			version: 5
			name:    'accounts'
			source:  $embed_file('migrations/0005_accounts.sql').to_string()
		},
	]
}

// split_sql_statements splits a migration into statements.
// It ignores semicolons inside strings and comments.
fn split_sql_statements(source string) []string {
	mut statements := []string{}
	mut current := strings.new_builder(source.len)
	mut in_string := false
	mut in_line_comment := false
	mut in_block_comment := false
	mut i := 0
	for i < source.len {
		ch := source[i]
		next := if i + 1 < source.len { source[i + 1] } else { u8(0) }
		if in_line_comment {
			if ch == `\n` {
				in_line_comment = false
				current.write_u8(ch)
			}
			i++
			continue
		}
		if in_block_comment {
			if ch == `*` && next == `/` {
				in_block_comment = false
				i += 2
			} else {
				i++
			}
			continue
		}
		if in_string {
			current.write_u8(ch)
			if ch == `'` {
				if next == `'` {
					current.write_u8(next)
					i += 2
					continue
				}
				in_string = false
			}
			i++
			continue
		}
		if ch == `-` && next == `-` {
			in_line_comment = true
			i += 2
			continue
		}
		if ch == `/` && next == `*` {
			in_block_comment = true
			i += 2
			continue
		}
		if ch == `'` {
			in_string = true
			current.write_u8(ch)
			i++
			continue
		}
		if ch == `;` {
			sql_text := current.str().trim_space()
			if sql_text != '' {
				statements << sql_text
			}
			current = strings.new_builder(source.len)
			i++
			continue
		}
		current.write_u8(ch)
		i++
	}
	sql_text := current.str().trim_space()
	if sql_text != '' {
		statements << sql_text
	}
	return statements
}
