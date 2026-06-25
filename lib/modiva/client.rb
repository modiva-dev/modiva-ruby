# frozen_string_literal: true

require_relative "http"
require_relative "resources/connections"
require_relative "resources/social"
require_relative "resources/tools"
require_relative "webhooks"

module Modiva
  # The Modiva client. One entry point for 94 social & ads integrations.
  #
  #   modiva = Modiva::Client.new            # reads MODIVA_API_KEY
  #   modiva.connections.list
  #   modiva.social.posts.create(connection_id: "conn_123", text: "Hello!")
  #
  class Client
    # @return [Modiva::Resources::Connections]
    attr_reader :connections
    # @return [Modiva::Resources::Social]
    attr_reader :social
    # @return [Modiva::Resources::Tools]
    attr_reader :tools

    # @param api_key [String, nil] falls back to ENV["MODIVA_API_KEY"]
    # @param base_url [String, nil] falls back to ENV["MODIVA_BASE_URL"] then the default
    # @param timeout [Integer, nil] per-request timeout in seconds (default 30)
    # @param max_retries [Integer, nil] retries on 429/5xx/connection errors (default 2)
    def initialize(api_key: nil, base_url: nil, timeout: nil, max_retries: nil)
      @http = HTTP.new(
        api_key: api_key,
        base_url: base_url,
        timeout: timeout,
        max_retries: max_retries
      )
      @connections = Resources::Connections.new(@http)
      @social = Resources::Social.new(@http)
      @tools = Resources::Tools.new(@http)
    end

    # Stateless webhook verification helpers.
    # @return [Module] Modiva::Webhooks
    def webhooks
      Modiva::Webhooks
    end
  end
end
