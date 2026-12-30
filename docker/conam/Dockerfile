FROM alpine:3.25.0

RUN apk add --no-cache ca-certificates curl libpq \
	&& mkdir -p /etc/conam /var/lib/conam

COPY dist/conam /usr/local/bin/conam
COPY docker/conam/entrypoint.sh /usr/local/bin/conam-entrypoint

RUN chmod 0755 /usr/local/bin/conam /usr/local/bin/conam-entrypoint

ENV CONAM_CONFIG=/etc/conam/config.json

EXPOSE 8080
VOLUME ["/var/lib/conam"]
ENTRYPOINT ["/usr/local/bin/conam-entrypoint"]

HEALTHCHECK --interval=10s --timeout=3s --start-period=10s --retries=6 \
	CMD addr="${CONAM_WEB_ADDR:-:8080}"; curl -fsS "http://127.0.0.1:${addr#:}/" >/dev/null || exit 1
