# frozen_string_literal: true

module Modiva
  module Resources
    # Helpers shared by the social sub-resources.
    module SocialHelpers
      private

      def compact(hash)
        hash.compact
      end

      # Build the { integrationSlug, connectionId? } target query/body.
      def target(integration_slug, connection_id)
        compact(integrationSlug: integration_slug, connectionId: connection_id)
      end
    end

    # Publish, list, fetch, and delete posts.
    class Posts
      include SocialHelpers

      def initialize(http)
        @http = http
      end

      # Publish now, or schedule when +scheduled_at+ is set. Idempotent.
      #
      # @param connection_id [String]
      # @param text [String, nil]
      # @param link [String, nil]
      # @param media_urls [Array<String>, nil]
      # @param scheduled_at [String, nil] ISO-8601 timestamp
      # @param options [Hash, nil] integration-specific options
      # @param idempotency_key [String, nil] override the generated key
      # @return [Hash]
      def create(connection_id:, text: nil, link: nil, media_urls: nil,
                 scheduled_at: nil, options: nil, idempotency_key: true)
        body = compact(
          connectionId: connection_id,
          text: text,
          link: link,
          mediaUrls: media_urls,
          scheduledAt: scheduled_at,
          options: options
        )
        @http.request("POST", "/social/posts", body: body, idempotency_key: idempotency_key)
      end

      # @return [Array<Hash>]
      def list
        @http.request("GET", "/social/posts")
      end

      # @return [Enumerator]
      def auto_paging_each(&block)
        Modiva.auto_paginate(@http, "/social/posts", &block)
      end
      alias list_auto_paging auto_paging_each

      # @param id [String]
      # @return [Hash]
      def get(id)
        @http.request("GET", "/social/posts/#{Modiva.escape(id)}")
      end

      # @param id [String]
      # @return [Hash]
      def delete(id)
        @http.request("DELETE", "/social/posts/#{Modiva.escape(id)}")
      end
    end

    # Read comments and reply to them.
    class Comments
      include SocialHelpers

      def initialize(http)
        @http = http
      end

      # @return [Hash] ToolResult
      def list(integration_slug:, connection_id: nil)
        @http.request("GET", "/social/comments", query: target(integration_slug, connection_id))
      end

      # @param comment_id [String]
      # @param text [String]
      # @param cid [String, nil]
      # @return [Hash] ToolResult
      def reply(comment_id, text:, cid: nil)
        body = compact(text: text, cid: cid)
        @http.request("POST", "/social/comments/#{Modiva.escape(comment_id)}/reply", body: body)
      end
    end

    # Read direct-message threads and send replies.
    class Messages
      include SocialHelpers

      def initialize(http)
        @http = http
      end

      # @return [Hash] ToolResult
      def list(integration_slug:, connection_id: nil)
        @http.request("GET", "/social/messages", query: target(integration_slug, connection_id))
      end

      # @param thread_id [String]
      # @param text [String]
      # @param integration_slug [String]
      # @param connection_id [String, nil]
      # @return [Hash] ToolResult
      def send(thread_id:, text:, integration_slug:, connection_id: nil)
        body = compact(
          threadId: thread_id,
          text: text,
          integrationSlug: integration_slug,
          connectionId: connection_id
        )
        @http.request("POST", "/social/messages", body: body)
      end
    end

    # Account-level analytics.
    class Analytics
      include SocialHelpers

      def initialize(http)
        @http = http
      end

      # @return [Hash] ToolResult
      def account(integration_slug:, connection_id: nil)
        @http.request("GET", "/social/analytics", query: target(integration_slug, connection_id))
      end
    end

    # Namespace exposing posts / comments / messages / analytics.
    class Social
      attr_reader :posts, :comments, :messages, :analytics

      def initialize(http)
        @posts = Posts.new(http)
        @comments = Comments.new(http)
        @messages = Messages.new(http)
        @analytics = Analytics.new(http)
      end
    end
  end
end
