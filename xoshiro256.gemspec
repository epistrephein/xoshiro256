# frozen_string_literal: true

require_relative "lib/xoshiro256/version"

Gem::Specification.new do |spec|
  spec.name        = "xoshiro256"
  spec.version     = Xoshiro256::VERSION
  spec.author      = "Tommaso Barbato"
  spec.email       = "tommasobarbato@gmail.com"
  spec.summary     = "Pure Ruby implementation of xoshiro256++"
  spec.description = "A small, deterministic, dependency-free Ruby implementation " \
                     "of the xoshiro256++ pseudorandom number generator, with " \
                     "SplitMix64 seeding and jump support."
  spec.homepage    = "https://epistrephein.github.io/xoshiro256/"
  spec.license     = "MIT"

  spec.metadata = {
    "homepage_uri"          => "https://epistrephein.github.io/xoshiro256/",
    "changelog_uri"         => "https://github.com/epistrephein/xoshiro256/blob/main/CHANGELOG.md",
    "source_code_uri"       => "https://github.com/epistrephein/xoshiro256",
    "documentation_uri"     => "https://epistrephein.github.io/xoshiro256/docs/",
    "bug_tracker_uri"       => "https://github.com/epistrephein/xoshiro256/issues",
    "rubygems_mfa_required" => "true"
  }

  spec.files            = Dir.glob(%w[lib/**/* sig/**/*])
  spec.extra_rdoc_files = ["README.md", "CHANGELOG.md", "LICENSE.md"]
  spec.require_paths    = ["lib"]

  spec.required_ruby_version = ">= 3.3.0"
end
