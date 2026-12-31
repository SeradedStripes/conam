module db

fn test_new_uid_shape() {
	uid := new_uid()!
	assert uid.len == 26
	for ch in uid {
		assert (ch >= `0` && ch <= `9`) || (ch >= `a` && ch <= `z`)
		assert ch != `i` && ch != `l` && ch != `o` && ch != `u`
	}
}

fn test_new_author_id_is_ten_digits() {
	for _ in 0 .. 20 {
		author_id := new_author_id()!
		assert author_id.len == 10
		assert author_id != '0000000000'
		for ch in author_id {
			assert ch >= `0` && ch <= `9`
		}
	}
}

fn test_new_uid_is_unique() {
	assert new_uid()! != new_uid()!
}
