module config

import os

fn test_load_applies_file_and_env() {
	path := os.join_path(os.temp_dir(), 'conam-config-test-${os.getpid()}.json')
	os.write_file(path, '{"web_addr":":9000","flags":{"ads":true}}')!
	defer {
		os.rm(path) or {}
	}
	old_config := os.getenv('CONAM_CONFIG')
	old_addr := os.getenv('CONAM_WEB_ADDR')
	old_db := os.getenv('CONAM_DATABASE_URL')
	defer {
		restore_env('CONAM_CONFIG', old_config)
		restore_env('CONAM_WEB_ADDR', old_addr)
		restore_env('CONAM_DATABASE_URL', old_db)
	}
	os.setenv('CONAM_CONFIG', path, true)
	os.setenv('CONAM_WEB_ADDR', ':9090', true)
	os.setenv('CONAM_DATABASE_URL', 'postgres://localhost/conam', true)
	cfg := load()!
	assert cfg.web_addr == ':9090'
	assert cfg.database_url == 'postgres://localhost/conam'
	assert cfg.enabled('ads')
	assert !cfg.enabled('missing')
}

fn test_load_rejects_missing_named_file() {
	old_config := os.getenv('CONAM_CONFIG')
	defer {
		restore_env('CONAM_CONFIG', old_config)
	}
	path := os.join_path(os.temp_dir(), 'conam-config-missing-${os.getpid()}.json')
	os.setenv('CONAM_CONFIG', path, true)
	load() or {
		assert err.msg().contains('config file not found')
		return
	}
	assert false
}

fn test_defaults_without_file() {
	old_config := os.getenv('CONAM_CONFIG')
	old_addr := os.getenv('CONAM_WEB_ADDR')
	defer {
		restore_env('CONAM_CONFIG', old_config)
		restore_env('CONAM_WEB_ADDR', old_addr)
	}
	os.setenv('CONAM_CONFIG', '', true)
	os.setenv('CONAM_WEB_ADDR', '', true)
	cfg := Config{}
	assert cfg.web_addr == ':8080'
	assert cfg.data_dir == '/var/lib/conam'
	assert !cfg.enabled('ads')
}

fn restore_env(name string, value string) {
	if value == '' {
		os.unsetenv(name)
	} else {
		os.setenv(name, value, true)
	}
}
