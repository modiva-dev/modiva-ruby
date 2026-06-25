# frozen_string_literal: true

require_relative "lib/modiva/version"

Gem::Specification.new do |spec|
  spec.name          = "modiva"
  spec.version       = Modiva::VERSION
  spec.authors       = ["Modiva"]
  spec.email         = ["support@modiva.ai"]

  spec.summary       = "Ruby SDK for the Modiva API"
  spec.description   = "A hand-written Ruby client for Modiva — one unified API " \
                       "over 94 social & ads integrations, with typed errors, " \
                       "automatic retries, pagination, and webhook verification."
  spec.homepage      = "https://modiva.ai"
  spec.license       = "MIT"
  spec.required_ruby_version = ">= 2.7"

  spec.metadata = {
    "homepage_uri" => spec.homepage,
    "source_code_uri" => "https://github.com/modiva-ai/modiva-ruby",
    "changelog_uri" => "https://github.com/modiva-ai/modiva-ruby/blob/main/CHANGELOG.md",
    "documentation_uri" => "https://docs.modiva.ai",
    "rubygems_mfa_required" => "true"
  }

  spec.files = Dir.glob("lib/**/*.rb") + %w[README.md LICENSE CHANGELOG.md modiva.gemspec]
  spec.require_paths = ["lib"]

  # Runtime deps: none beyond the Ruby standard library (Net::HTTP, OpenSSL, JSON).

  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.12"
  spec.add_development_dependency "rubocop", "~> 1.50"
  spec.add_development_dependency "webmock", "~> 3.18"
end
