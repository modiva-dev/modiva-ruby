# frozen_string_literal: true

require "cgi"

require_relative "modiva/version"
require_relative "modiva/errors"
require_relative "modiva/client"

# Modiva — the Ruby SDK for the Modiva API.
#
# A unified API over 94 social & ads integrations.
#
#   require "modiva"
#   modiva = Modiva::Client.new(api_key: "sk_live_...")
#   modiva.social.posts.create(connection_id: "conn_123", text: "Shipped!")
#
module Modiva
  # URL-escape a path segment.
  # @api private
  def self.escape(segment)
    CGI.escape(segment.to_s)
  end

  # Auto-pager: lazily walk every page of a list endpoint. Tolerates endpoints
  # that return a bare +{ data }+ (no +meta+) by yielding a single page. Returns
  # an Enumerator when no block is given.
  #
  #   modiva.social.posts.auto_paging_each { |post| puts post["id"] }
  #   enum = modiva.connections.auto_paging_each
  #   enum.first(5)
  #
  # @api private
  def self.auto_paginate(http, path, query = {}, &block)
    return enum_for(:auto_paginate, http, path, query) unless block_given?

    page = 1
    loop do
      env = http.request_envelope("GET", path, query: query.merge(page: page))
      items = env["data"] || []
      items.each(&block)

      meta = env["meta"]
      total_pages = meta && (meta["totalPages"] || meta[:totalPages])
      break if meta.nil? || total_pages.nil? || page >= total_pages || items.empty?

      page += 1
    end
  end
end
