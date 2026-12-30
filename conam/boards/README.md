# Boards

- Static catalogue of the initial boards for the single instance.
- `initial_boards()` returns every board in display order.
- `by_slug(slug)` looks a board up by its slug, for example `a` for `/a/`.
- `Board.label()` renders the address, for example `/a/`.
- Only `/do/` sets `donor_only_threads`, so only Donors may create threads there.
- Anyone may still participate in existing `/do/` threads.
