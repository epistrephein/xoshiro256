# frozen_string_literal: true

require_relative "xoshiro256/version"
require_relative "xoshiro256/random"

# Pure Ruby xoshiro256++ generators with reproducible state and SplitMix64 seeding.
#
# @see Random
module Xoshiro256
  # Base exception class for gem-specific errors.
  # Argument validation uses Ruby's TypeError, ArgumentError and RangeError.
  class Error < StandardError; end
end
