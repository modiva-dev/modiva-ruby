# frozen_string_literal: true

require "net/http"
require "uri"
require "json"
require "securerandom"

require_relative "errors"

module Modiva
  # Thin Net::HTTP wrapper: builds Bearer-authed requests against +/api/v1+,
  # decodes the +{ data, meta }+ envelope, maps failures to typed errors, and
  # retries 429/5xx with exponential backoff (honoring Retry-After).
  #
  # @api private
  class HTTP
    DEFAULT_BASE_URL = "https://modiva.ai/api/sdk"
    DEFAULT_TIMEOUT = 30
    DEFAULT_MAX_RETRIES = 2
    MAX_BACKOFF = 8.0
    RETRYABLE_METHODS = %w[GET DELETE].freeze

    def initialize(api_key: nil, base_url: nil, timeout: nil, max_retries: nil)
      @api_key = api_key || ENV.fetch("MODIVA_API_KEY", nil)
      if @api_key.nil? || @api_key.empty?
        raise ArgumentError,
              "Missing Modiva API key. Pass api_key: or set the MODIVA_API_KEY env var."
      end

      base = base_url || ENV["MODIVA_BASE_URL"] || DEFAULT_BASE_URL
      @base_url = "#{base.sub(%r{/\z}, "")}/api/v1"
      @timeout = timeout || DEFAULT_TIMEOUT
      @max_retries = max_retries || DEFAULT_MAX_RETRIES
    end

    # Perform a request and return the parsed +data+ field of the envelope.
    def request(method, path, query: nil, body: nil, idempotency_key: nil)
      request_envelope(method, path, query: query, body: body, idempotency_key: idempotency_key)["data"]
    end

    # Perform a request and return the full +{ "data", "meta" }+ envelope.
    def request_envelope(method, path, query: nil, body: nil, idempotency_key: nil)
      uri = build_uri(path, query)
      req = build_request(method, uri, body, idempotency_key)
      retryable = retryable?(method, idempotency_key)

      attempt = 0
      loop do
        begin
          response = perform(uri, req)
        rescue StandardError => e
          # Transport failure (timeout, connection reset, DNS, ...).
          if retryable && attempt < @max_retries
            attempt += 1
            sleep(backoff(attempt))
            next
          end
          raise ConnectionError, "Request to #{method} #{path} failed: #{e.message}"
        end

        request_id = response["x-request-id"]
        status = response.code.to_i

        return parse_envelope(response) if (200..299).cover?(status)

        retry_after = parse_retry_after(response["retry-after"])
        if retryable && retry_status?(status) && attempt < @max_retries
          attempt += 1
          sleep(backoff(attempt, retry_after))
          next
        end

        raise Modiva.error_from_response(
          status, parse_body(response), request_id: request_id, retry_after: retry_after
        )
      end
    end

    private

    def build_uri(path, query)
      uri = URI.parse(@base_url + path)
      if query && !query.empty?
        pairs = query.compact.map { |k, v| [k.to_s, v.to_s] }
        uri.query = URI.encode_www_form(pairs) unless pairs.empty?
      end
      uri
    end

    def build_request(method, uri, body, idempotency_key)
      klass = {
        "GET" => Net::HTTP::Get,
        "POST" => Net::HTTP::Post,
        "DELETE" => Net::HTTP::Delete,
        "PUT" => Net::HTTP::Put,
        "PATCH" => Net::HTTP::Patch
      }.fetch(method.to_s.upcase) { raise ArgumentError, "Unsupported method: #{method}" }

      req = klass.new(uri)
      req["Authorization"] = "Bearer #{@api_key}"
      req["Accept"] = "application/json"
      req["User-Agent"] = "modiva-ruby/#{Modiva::VERSION}"

      unless body.nil?
        req["Content-Type"] = "application/json"
        req.body = JSON.generate(body)
      end

      if idempotency_key
        req["Idempotency-Key"] = idempotency_key == true ? SecureRandom.uuid : idempotency_key
      end

      req
    end

    def perform(uri, req)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = @timeout
      http.read_timeout = @timeout
      http.request(req)
    end

    def parse_envelope(response)
      return { "data" => nil } if response.code.to_i == 204

      body = parse_body(response)
      body.is_a?(Hash) ? body : { "data" => body }
    end

    def parse_body(response)
      raw = response.body
      return nil if raw.nil? || raw.empty?

      JSON.parse(raw)
    rescue JSON::ParserError
      nil
    end

    def retryable?(method, idempotency_key)
      m = method.to_s.upcase
      RETRYABLE_METHODS.include?(m) || (m == "POST" && !idempotency_key.nil?)
    end

    def retry_status?(status)
      status == 429 || status >= 500
    end

    def parse_retry_after(header)
      return nil if header.nil?

      n = Float(header)
      n.finite? ? n : nil
    rescue ArgumentError, TypeError
      nil
    end

    def backoff(attempt, retry_after = nil)
      return retry_after if retry_after

      base = [2.0**(attempt - 1), MAX_BACKOFF].min
      base + (rand * 0.25) # jitter
    end
  end
end
