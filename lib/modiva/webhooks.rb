# frozen_string_literal: true

require "openssl"
require "json"

module Modiva
  # Stateless helpers to verify inbound webhook deliveries.
  #
  # The signature header is +t=<unixSeconds>,v1=<hex>+. The signed string is
  # +"{t}.{rawBody}"+ HMAC-SHA256'd with the endpoint secret. Deliveries older
  # than the tolerance window are rejected (replay protection), and digests are
  # compared in constant time.
  module Webhooks
    DEFAULT_TOLERANCE = 300 # seconds (5 minutes)

    module_function

    # Verify a Modiva webhook delivery.
    #
    # @param raw_body [String] the request body exactly as received (do not re-serialize)
    # @param signature_header [String, nil] the value of the Modiva-Signature header
    # @param secret [String] the endpoint signing secret
    # @param tolerance [Integer] max age of the timestamp, in seconds
    # @return [Boolean]
    def verify(raw_body, signature_header, secret, tolerance: DEFAULT_TOLERANCE)
      return false if signature_header.nil? || signature_header.empty?

      parsed = parse_signature(signature_header)
      return false if parsed.nil?

      now = Time.now.to_i
      return false if (now - parsed[:t]).abs > tolerance

      expected = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{parsed[:t]}.#{raw_body}")
      secure_compare(expected, parsed[:v1])
    end

    # Verify a delivery and parse it into an event hash, raising on an invalid
    # signature — the convenient one-call path for webhook handlers.
    #
    # @return [Hash] the parsed JSON event
    # @raise [Modiva::Error] when the signature is invalid
    def construct_event(raw_body, signature_header, secret, tolerance: DEFAULT_TOLERANCE)
      unless verify(raw_body, signature_header, secret, tolerance: tolerance)
        raise Modiva::Error, "Invalid Modiva webhook signature"
      end

      JSON.parse(raw_body)
    end

    # @api private
    def parse_signature(header)
      parts = {}
      header.split(",").each do |segment|
        key, value = segment.split("=", 2)
        next if key.nil? || value.nil?

        parts[key.strip] = value.strip
      end

      t = parts["t"]
      v1 = parts["v1"]
      return nil if t.nil? || v1.nil? || v1.empty?
      return nil unless t.match?(/\A\d+\z/)

      { t: t.to_i, v1: v1 }
    end

    # Constant-time string comparison. Avoids the Rack dependency.
    # @api private
    def secure_compare(expected, actual)
      return false unless expected.bytesize == actual.bytesize

      OpenSSL.fixed_length_secure_compare(expected, actual)
    rescue NoMethodError, NotImplementedError
      # Fallback for older OpenSSL bindings.
      bytes = expected.unpack("C*")
      diff = 0
      actual.each_byte { |byte| diff |= byte ^ bytes.shift }
      diff.zero?
    end
  end
end
