# frozen_string_literal: true

# Publish a post to a connected social account.
#
#   MODIVA_API_KEY=sk_live_... ruby examples/publish_post.rb
#
# Run from the gem root with: bundle exec ruby examples/publish_post.rb

require "modiva"

begin
  modiva = Modiva::Client.new # reads MODIVA_API_KEY (and MODIVA_BASE_URL)

  # 1. Find a connected account to post from.
  connections = modiva.connections.list
  if connections.empty?
    # Mint a hosted OAuth URL so a user can connect an account, then exit.
    link = modiva.connections.create_url(integration_slug: "instagram")
    puts "No connected accounts. Send a user here to connect one:"
    puts link["url"]
    exit
  end

  connection = connections.first
  puts "Posting from connection #{connection["id"]} (#{connection["integrationSlug"]})"

  # 2. Publish a post (omit scheduled_at to publish immediately).
  post = modiva.social.posts.create(
    connection_id: connection["id"],
    text: "Shipped with the Modiva Ruby SDK 🚀",
    media_urls: ["https://example.com/launch.png"]
  )

  puts "Created post #{post["id"]} — status: #{post["status"]}"

  # 3. Iterate every post across all pages with the auto-pager.
  puts "Recent posts:"
  modiva.social.posts.auto_paging_each.first(5).each do |p|
    puts "  #{p["id"]} → #{p["status"]}"
  end
rescue Modiva::Error => e
  warn "Modiva API error (#{e.status} #{e.code}): #{e.message}"
  warn "request id: #{e.request_id}" if e.request_id
  exit 1
end
