# Modiva Ruby SDK

The official Ruby client for the [Modiva API](https://modiva.ai) — one unified
API over 94 social & ads integrations, with an MCP server behind it.

Hand-written, dependency-free (standard library only), and idiomatic Ruby 2.7+.

## Installation

```bash
gem install modiva
```

Or add it to your `Gemfile`:

```ruby
gem "modiva"
```

## Authentication

The client authenticates with a Bearer API key (an MCP key or an OAuth 2.1
access token). Pass it explicitly or set the `MODIVA_API_KEY` environment
variable.

```ruby
require "modiva"

# Reads MODIVA_API_KEY from the environment
modiva = Modiva::Client.new

# Or pass it explicitly
modiva = Modiva::Client.new(api_key: "sk_live_...")
```

| Option        | Default                   | Env var           |
|---------------|---------------------------|-------------------|
| `api_key`     | —                         | `MODIVA_API_KEY`  |
| `base_url`    | `https://modiva.ai/api/sdk`   | `MODIVA_BASE_URL` |
| `timeout`     | `30` (seconds)            | —                 |
| `max_retries` | `2`                       | —                 |

All requests target the versioned `/api/v1` prefix automatically.

## Quickstart

```ruby
modiva = Modiva::Client.new

# Connections — connected social/ads accounts
modiva.connections.list
modiva.connections.get("conn_123")
modiva.connections.delete("conn_123")

# Mint a hosted OAuth URL for one of your users to connect an account
link = modiva.connections.create_url(integration_slug: "instagram",
                                     redirect_uri: "https://app.example.com/done")
puts link["url"]

# Posts — publish now, or schedule with scheduled_at
post = modiva.social.posts.create(
  connection_id: "conn_123",
  text: "Hello from Ruby!",
  media_urls: ["https://example.com/image.png"]
)
modiva.social.posts.list
modiva.social.posts.get(post["id"])
modiva.social.posts.delete(post["id"])

# Comments, messages, analytics
modiva.social.comments.list(integration_slug: "instagram")
modiva.social.comments.reply("comment_1", text: "Thanks!")
modiva.social.messages.list(integration_slug: "instagram")
modiva.social.messages.send(thread_id: "t_1", text: "Hi there",
                            integration_slug: "instagram")
modiva.social.analytics.account(integration_slug: "instagram")

# Tools — the full per-integration tool surface
modiva.tools.list
modiva.tools.execute("instagram", "get_profile",
                     connection_id: "conn_123", params: { user_id: "42" })
```

### Pagination

List endpoints return plain arrays. To walk every page lazily, use the
auto-pager, which returns an `Enumerator`:

```ruby
# Block form
modiva.social.posts.auto_paging_each do |post|
  puts post["id"]
end

# Enumerator form — compose with the usual Enumerable methods
modiva.connections.auto_paging_each.first(10)
modiva.social.posts.auto_paging_each.lazy.select { |p| p["status"] == "published" }
```

### Idempotency

Create calls (`posts.create`, `connections.create_url`, `tools.execute`)
automatically send a generated `Idempotency-Key`, so retries are safe. Override
it when you want to supply your own:

```ruby
modiva.social.posts.create(connection_id: "conn_123", text: "Hi",
                           idempotency_key: "order-4567")
```

## Errors

Every API failure raises a subclass of `Modiva::Error`. Each error carries the
HTTP `status`, the machine-readable `code`, the `message`, any `details`, and
the `request_id` (from the `x-request-id` response header).

```ruby
begin
  modiva.connections.get("nope")
rescue Modiva::NotFoundError => e
  warn "#{e.status} #{e.code}: #{e.message} (request #{e.request_id})"
rescue Modiva::RateLimitError => e
  warn "rate limited; retry after #{e.retry_after}s"
rescue Modiva::Error => e
  warn "Modiva error: #{e.message}"
end
```

| HTTP  | Exception                    |
|-------|------------------------------|
| 400   | `Modiva::BadRequestError`    |
| 401   | `Modiva::AuthenticationError`|
| 403   | `Modiva::PermissionError`    |
| 404   | `Modiva::NotFoundError`      |
| 409   | `Modiva::ConflictError`      |
| 429   | `Modiva::RateLimitError` (`#retry_after`) |
| 5xx   | `Modiva::ServerError`        |
| —     | `Modiva::ConnectionError` (transport failures) |

The client automatically retries `429` and `5xx` responses (and connection
errors) up to `max_retries` with exponential backoff, honoring the
`Retry-After` header. Non-429 `4xx` responses are never retried.

## Webhooks

Verify inbound webhook deliveries before trusting them. The `Modiva-Signature`
header is `t=<unix>,v1=<hex>`; the signed payload is `"{t}.{rawBody}"` HMAC-
SHA256'd with your endpoint secret. Verification rejects deliveries older than
the tolerance window (default 5 minutes) and compares digests in constant time.

```ruby
post "/webhooks/modiva" do
  raw = request.body.read
  signature = request.env["HTTP_MODIVA_SIGNATURE"]
  secret = ENV["MODIVA_WEBHOOK_SECRET"]

  unless Modiva::Webhooks.verify(raw, signature, secret)
    halt 400, "invalid signature"
  end

  event = JSON.parse(raw)
  # handle event["type"], event["data"], ...
  status 200
end
```

`construct_event` verifies and parses in one step, raising `Modiva::Error` on a
bad signature:

```ruby
event = Modiva::Webhooks.construct_event(raw, signature, secret)
event["type"] # => "post.published"
```

## Development

```bash
bundle install
bundle exec rspec      # run the test suite
bundle exec rubocop    # lint
```

## License

[MIT](LICENSE) © 2026 Modiva
