module db

fn test_new_uid_shape() {
	uid := new_uid()!
	assert uid.len == 26
	for ch in uid {
		assert (ch >= `0` && ch <= `9`) || (ch >= `a` && ch <= `z`)
		assert ch != `i` && ch != `l` && ch != `o` && ch != `u`
	}
}

fn test_new_uid_is_unique() {
	assert new_uid()! != new_uid()!
}
