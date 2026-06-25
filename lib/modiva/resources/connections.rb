# frozen_string_literal: true

module Modiva
  module Resources
    # Connected accounts: list, fetch, disconnect, and mint hosted OAuth URLs.
    class Connections
      def initialize(http)
        @http = http
      end

      # List connected accounts.
      # @return [Array<Hash>]
      def list
        @http.request("GET", "/connections")
      end

      # Lazily iterate every connection across all pages.
      # @return [Enumerator]
      def auto_paging_each(&block)
        Modiva.auto_paginate(@http, "/connections", &block)
      end
      alias list_auto_paging auto_paging_each

      # Get a single connection by id.
      # @param id [String]
      # @return [Hash]
      def get(id)
        @http.request("GET", "/connections/#{Modiva.escape(id)}")
      end

      # Disconnect an account.
      # @param id [String]
      # @return [Hash] { "id" => ..., "deleted" => true }
      def delete(id)
        @http.request("DELETE", "/connections/#{Modiva.escape(id)}")
      end

      # Generate a hosted OAuth connect URL for one of your users. Idempotent.
      #
      # @param integration_slug [String]
      # @param redirect_uri [String, nil]
      # @param idempotency_key [String, nil] override the generated key
      # @return [Hash] { "url" => ... }
      def create_url(integration_slug:, redirect_uri: nil, idempotency_key: true)
        body = compact(integrationSlug: integration_slug, redirectUri: redirect_uri)
        @http.request("POST", "/connect/url", body: body, idempotency_key: idempotency_key)
      end

      private

      def compact(hash)
        hash.compact
      end
    end
  end
end
