# frozen_string_literal: true

require "spec_helper"

RSpec.describe Modiva::Client do
  let(:api_key) { "sk_test_abc123" }
  let(:base) { "https://modiva.ai/api/sdk/api/v1" }
  let(:client) { described_class.new(api_key: api_key) }

  describe "configuration" do
    it "raises a helpful error when no API key is available" do
      original = ENV.delete("MODIVA_API_KEY")
      expect { described_class.new }.to raise_error(ArgumentError, /MODIVA_API_KEY/)
    ensure
      ENV["MODIVA_API_KEY"] = original if original
    end

    it "reads the API key from the environment" do
      original = ENV.fetch("MODIVA_API_KEY", nil)
      ENV["MODIVA_API_KEY"] = "sk_env_key"
      stub = stub_request(:get, "#{base}/connections")
             .with(headers: { "Authorization" => "Bearer sk_env_key" })
             .to_return(status: 200, body: { data: [] }.to_json)

      described_class.new.connections.list
      expect(stub).to have_been_requested
    ensure
      ENV["MODIVA_API_KEY"] = original
    end

    it "honors MODIVA_BASE_URL and appends the /api/v1 prefix" do
      original = ENV.fetch("MODIVA_BASE_URL", nil)
      ENV["MODIVA_BASE_URL"] = "https://staging.modiva.test/"
      stub = stub_request(:get, "https://staging.modiva.test/api/v1/connections")
             .to_return(status: 200, body: { data: [] }.to_json)

      described_class.new(api_key: api_key).connections.list
      expect(stub).to have_been_requested
    ensure
      ENV["MODIVA_BASE_URL"] = original
    end
  end

  describe "authentication" do
    it "sends a Bearer Authorization header on every request" do
      stub = stub_request(:get, "#{base}/connections")
             .with(headers: { "Authorization" => "Bearer #{api_key}" })
             .to_return(status: 200, body: { data: [{ "id" => "conn_1" }] }.to_json)

      result = client.connections.list
      expect(result).to eq([{ "id" => "conn_1" }])
      expect(stub).to have_been_requested
    end
  end

  describe "idempotency" do
    it "sends an Idempotency-Key header on create calls" do
      stub = stub_request(:post, "#{base}/social/posts")
             .with { |req| req.headers.key?("Idempotency-Key") && !req.headers["Idempotency-Key"].empty? }
             .to_return(status: 200, body: { data: { "id" => "post_1" } }.to_json)

      client.social.posts.create(connection_id: "conn_1", text: "Hi")
      expect(stub).to have_been_requested
    end

    it "lets the caller override the idempotency key" do
      stub = stub_request(:post, "#{base}/connect/url")
             .with(headers: { "Idempotency-Key" => "my-key" })
             .to_return(status: 200, body: { data: { "url" => "https://x" } }.to_json)

      client.connections.create_url(integration_slug: "instagram", idempotency_key: "my-key")
      expect(stub).to have_been_requested
    end

    it "does not send an Idempotency-Key on plain GETs" do
      stub = stub_request(:get, "#{base}/social/posts")
             .with { |req| !req.headers.key?("Idempotency-Key") }
             .to_return(status: 200, body: { data: [] }.to_json)

      client.social.posts.list
      expect(stub).to have_been_requested
    end
  end

  describe "request bodies" do
    it "camelCases create params and drops nils" do
      stub = stub_request(:post, "#{base}/social/posts")
             .with(body: { "connectionId" => "conn_1", "text" => "Hi",
                           "mediaUrls" => ["https://img"] }.to_json)
             .to_return(status: 200, body: { data: { "id" => "post_1" } }.to_json)

      client.social.posts.create(connection_id: "conn_1", text: "Hi", media_urls: ["https://img"])
      expect(stub).to have_been_requested
    end
  end

  describe "errors" do
    it "maps 404 to NotFoundError carrying code, message, and request id" do
      stub_request(:get, "#{base}/connections/missing")
        .to_return(
          status: 404,
          headers: { "x-request-id" => "req_404" },
          body: { error: { code: "NOT_FOUND", message: "No such connection" } }.to_json
        )

      expect { client.connections.get("missing") }.to raise_error(Modiva::NotFoundError) do |err|
        expect(err.status).to eq(404)
        expect(err.code).to eq("NOT_FOUND")
        expect(err.message).to eq("No such connection")
        expect(err.request_id).to eq("req_404")
        expect(err).to be_not_found
      end
    end

    it "maps 401 to AuthenticationError" do
      stub_request(:get, "#{base}/connections")
        .to_return(status: 401, body: { error: { code: "UNAUTHORIZED", message: "bad key" } }.to_json)

      expect { client.connections.list }.to raise_error(Modiva::AuthenticationError)
    end

    it "exposes retry_after on RateLimitError when not retrying" do
      stub_request(:post, "#{base}/social/messages")
        .to_return(status: 429, headers: { "retry-after" => "7" },
                   body: { error: { code: "RATE_LIMITED", message: "slow down" } }.to_json)

      # POST without an idempotency key is not retried.
      expect do
        client.social.messages.send(thread_id: "t1", text: "x", integration_slug: "instagram")
      end.to raise_error(Modiva::RateLimitError) { |err| expect(err.retry_after).to eq(7.0) }
    end
  end

  describe "retries" do
    it "retries a 429 and then succeeds (GET is retryable)" do
      stub = stub_request(:get, "#{base}/connections")
             .to_return(
               { status: 429, headers: { "retry-after" => "0" },
                 body: { error: { code: "RATE_LIMITED", message: "wait" } }.to_json },
               { status: 200, body: { data: [{ "id" => "conn_ok" }] }.to_json }
             )

      result = client.connections.list
      expect(result).to eq([{ "id" => "conn_ok" }])
      expect(stub).to have_been_requested.twice
    end

    it "retries a 5xx on a create call because an Idempotency-Key was sent" do
      stub = stub_request(:post, "#{base}/social/posts")
             .to_return(
               { status: 503, body: { error: { code: "INTERNAL_ERROR", message: "oops" } }.to_json },
               { status: 200, body: { data: { "id" => "post_ok" } }.to_json }
             )

      result = client.social.posts.create(connection_id: "c1", text: "hi")
      expect(result).to eq({ "id" => "post_ok" })
      expect(stub).to have_been_requested.twice
    end

    it "gives up after max_retries and raises" do
      stub = stub_request(:get, "#{base}/connections")
             .to_return(status: 500, body: { error: { code: "INTERNAL_ERROR", message: "boom" } }.to_json)

      cl = described_class.new(api_key: api_key, max_retries: 2)
      expect { cl.connections.list }.to raise_error(Modiva::ServerError)
      # initial try + 2 retries
      expect(stub).to have_been_requested.times(3)
    end
  end

  describe "pagination" do
    it "walks pages with the auto-pager" do
      stub_request(:get, "#{base}/social/posts").with(query: { page: 1 })
                                                .to_return(status: 200, body: {
                                                  data: [{ "id" => "p1" }, { "id" => "p2" }],
                                                  meta: { page: 1, pageSize: 2, total: 3, totalPages: 2 }
                                                }.to_json)
      stub_request(:get, "#{base}/social/posts").with(query: { page: 2 })
                                                .to_return(status: 200, body: {
                                                  data: [{ "id" => "p3" }],
                                                  meta: { page: 2, pageSize: 2, total: 3, totalPages: 2 }
                                                }.to_json)

      ids = client.social.posts.auto_paging_each.map { |p| p["id"] }
      expect(ids).to eq(%w[p1 p2 p3])
    end

    it "yields a single page when there is no meta" do
      stub_request(:get, "#{base}/connections").with(query: { page: 1 })
                                               .to_return(status: 200,
                                                          body: { data: [{ "id" => "c1" }] }.to_json)

      ids = client.connections.auto_paging_each.map { |c| c["id"] }
      expect(ids).to eq(%w[c1])
    end
  end

  describe "tools" do
    it "executes a tool against an integration with an idempotency key" do
      stub = stub_request(:post, "#{base}/tools/instagram/get_profile")
             .with(
               body: { "connectionId" => "conn_1", "params" => { "userId" => "42" } }.to_json,
               headers: { "Authorization" => "Bearer #{api_key}" }
             ) { |req| req.headers.key?("Idempotency-Key") }
             .to_return(status: 200, body: { data: { "success" => true } }.to_json)

      result = client.tools.execute("instagram", "get_profile",
                                    connection_id: "conn_1", params: { userId: "42" })
      expect(result).to eq({ "success" => true })
      expect(stub).to have_been_requested
    end
  end
end

RSpec.describe Modiva::Webhooks do
  let(:secret) { "whsec_test" }
  let(:body) { '{"id":"evt_1","type":"post.published","data":{}}' }

  def sign(timestamp, payload, key = secret)
    digest = OpenSSL::HMAC.hexdigest("SHA256", key, "#{timestamp}.#{payload}")
    "t=#{timestamp},v1=#{digest}"
  end

  it "verifies a valid signature" do
    header = sign(Time.now.to_i, body)
    expect(described_class.verify(body, header, secret)).to be(true)
  end

  it "rejects a tampered body" do
    header = sign(Time.now.to_i, body)
    expect(described_class.verify("#{body}x", header, secret)).to be(false)
  end

  it "rejects a tampered signature" do
    header = sign(Time.now.to_i, body)
    bad = header.sub(/v1=.*/, "v1=deadbeef")
    expect(described_class.verify(body, bad, secret)).to be(false)
  end

  it "rejects a signature older than the tolerance" do
    header = sign(Time.now.to_i - 600, body)
    expect(described_class.verify(body, header, secret)).to be(false)
  end

  it "honors a custom tolerance" do
    header = sign(Time.now.to_i - 120, body)
    expect(described_class.verify(body, header, secret, tolerance: 300)).to be(true)
    expect(described_class.verify(body, header, secret, tolerance: 60)).to be(false)
  end

  it "rejects a malformed header" do
    expect(described_class.verify(body, "garbage", secret)).to be(false)
    expect(described_class.verify(body, nil, secret)).to be(false)
  end

  it "construct_event parses a valid delivery" do
    header = sign(Time.now.to_i, body)
    event = described_class.construct_event(body, header, secret)
    expect(event["type"]).to eq("post.published")
  end

  it "construct_event raises on an invalid signature" do
    expect do
      described_class.construct_event(body, "t=1,v1=bad", secret)
    end.to raise_error(Modiva::Error, /Invalid Modiva webhook signature/)
  end
end
