# frozen_string_literal: true

module Modiva
  # Base class for every error surfaced by the SDK. Carries the HTTP +status+,
  # the machine-readable +code+ from the error envelope, the human +message+,
  # any +details+, and the +request_id+ (from the +x-request-id+ header).
  class Error < StandardError
    attr_reader :status, :code, :details, :request_id

    def initialize(message = nil, status: nil, code: nil, details: nil, request_id: nil)
      super(message)
      @status = status
      @code = code
      @details = details
      @request_id = request_id
    end

    def rate_limited?
      status == 429
    end

    def auth_error?
      status == 401
    end

    def not_found?
      status == 404
    end
  end

  class BadRequestError < Error; end
  class AuthenticationError < Error; end
  class PermissionError < Error; end
  class NotFoundError < Error; end
  class ConflictError < Error; end

  # Raised on HTTP 429. +retry_after+ holds the seconds to wait before retrying,
  # parsed from the Retry-After header when present.
  class RateLimitError < Error
    attr_reader :retry_after

    def initialize(message = nil, retry_after: nil, **opts)
      super(message, **opts)
      @retry_after = retry_after
    end
  end

  class ServerError < Error; end

  # Raised when the request never reached the API (timeouts, DNS, socket errors).
  class ConnectionError < Error; end

  # Map an HTTP status + parsed error envelope to the right typed exception.
  #
  # @param status [Integer]
  # @param body [Hash, nil] the parsed JSON body, expected as { "error" => {...} }
  # @param request_id [String, nil]
  # @param retry_after [Integer, nil]
  # @return [Modiva::Error]
  def self.error_from_response(status, body, request_id: nil, retry_after: nil)
    err = body.is_a?(Hash) ? (body["error"] || body[:error]) : nil
    err = {} unless err.is_a?(Hash)
    code = err["code"] || err[:code]
    message = err["message"] || err[:message] || "HTTP #{status}"
    details = err["details"] || err[:details]
    opts = { status: status, code: code, details: details, request_id: request_id }

    case status
    when 400 then BadRequestError.new(message, **opts)
    when 401 then AuthenticationError.new(message, **opts)
    when 403 then PermissionError.new(message, **opts)
    when 404 then NotFoundError.new(message, **opts)
    when 409 then ConflictError.new(message, **opts)
    when 429 then RateLimitError.new(message, retry_after: retry_after, **opts)
    else
      status >= 500 ? ServerError.new(message, **opts) : Error.new(message, **opts)
    end
  end
end
