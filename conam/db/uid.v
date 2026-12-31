module db

import crypto.rand
import encoding.base32

const uid_alphabet = '0123456789abcdefghjkmnpqrstvwxyz'
const uid_length = 26

// new_author_id returns a random ten digit numeric author id.
// The value is in the range 0000000001 to 9999999999.
pub fn new_author_id() !string {
	for _ in 0 .. 16 {
		bytes := rand.bytes(8)!
		mut value := u64(0)
		for byte in bytes {
			value = value * 256 + u64(byte)
		}
		number := value % 10000000000
		if number == 0 {
			continue
		}
		digits := number.str()
		if digits.len >= 10 {
			return digits
		}
		return '0'.repeat(10 - digits.len) + digits
	}
	return error('db: could not generate a usable author id')
}

// new_uid returns a 26 character Crockford base32 identifier with 128 bits of randomness.
pub fn new_uid() !string {
	bytes := rand.bytes(16)!
	encoding := base32.new_encoding_with_padding(uid_alphabet.bytes(), base32.no_padding)
	uid := encoding.encode_to_string(bytes)
	if uid.len != uid_length {
		return error('generated uid has length ${uid.len}, expected ${uid_length}')
	}
	return uid
}
