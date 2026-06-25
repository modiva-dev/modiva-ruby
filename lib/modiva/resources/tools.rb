# frozen_string_literal: true

module Modiva
  module Resources
    # Generic access to the full per-integration tool surface (100+ tools across
    # every connected integration) without hand-typing each one.
    class Tools
      def initialize(http)
        @http = http
      end

      # List every tool available to your connected integrations.
      # @return [Array<Hash>]
      def list
        @http.request("GET", "/tools")
      end

      # Execute a tool against a connected integration. Idempotent.
      #
      # @param integration [String]
      # @param tool [String]
      # @param connection_id [String, nil]
      # @param params [Hash, nil] tool-specific parameters
      # @param idempotency_key [String, nil] override the generated key
      # @return [Hash] ToolResult
      def execute(integration, tool, connection_id: nil, params: nil, idempotency_key: true)
        body = { connectionId: connection_id, params: params }.compact
        @http.request(
          "POST",
          "/tools/#{Modiva.escape(integration)}/#{Modiva.escape(tool)}",
          body: body,
          idempotency_key: idempotency_key
        )
      end
    end
  end
end
