# Changelog

All notable changes to the `modiva` gem are documented here. This project
follows [Semantic Versioning](https://semver.org).

## [Unreleased]

## [0.1.0] - 2026-06-25

### Added

- Initial release of the hand-written Modiva Ruby SDK.
- `Modiva::Client` with `connections`, `social` (`posts`, `comments`,
  `messages`, `analytics`), `tools`, and `webhooks`.
- Bearer auth with `MODIVA_API_KEY` / `MODIVA_BASE_URL` env fallbacks.
- Typed error taxonomy (`Modiva::Error` and subclasses) carrying `status`,
  `code`, `message`, `details`, and `request_id`.
- Automatic retries on 429/5xx and connection errors with exponential backoff,
  honoring `Retry-After`.
- `Idempotency-Key` header on create calls (`posts.create`,
  `connections.create_url`, `tools.execute`).
- Auto-pager (`auto_paging_each`) returning an `Enumerator`.
- Webhook verification (`Modiva::Webhooks.verify` / `construct_event`) with
  constant-time comparison and replay protection.
- Built on the Ruby standard library only (`Net::HTTP`, `OpenSSL`, `JSON`).
