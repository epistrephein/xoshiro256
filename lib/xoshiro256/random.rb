# frozen_string_literal: true

module Xoshiro256
  # xoshiro256++ 1.0 with SplitMix64 seeding and reproducible raw-state streams.
  #
  # Instances are mutable. Use a separate generator per thread or worker.
  # Freezing an instance makes every sampling and jump method raise FrozenError.
  # This generator is not suitable for cryptographic or security-sensitive use.
  #
  # @example Reproducible sampling
  #   rng = Xoshiro256::Random.new(42)
  #   rng.rand(100) # => an Integer in 0...100
  #   rng.bytes(16) # => 16 binary bytes
  # @see https://prng.di.unimi.it/xoshiro256plusplus.c Reference algorithm
  # @see https://prng.di.unimi.it/splitmix64.c Seed expansion
  class Random
    # Mask for unsigned 64-bit arithmetic.
    MASK_64 = (1 << 64) - 1
    # Scale used to convert 53 random bits to a Float in [0, 1).
    FLOAT_SCALE = 1.0 / (1 << 53)

    # Reference polynomial for a jump of 2**128 generator steps.
    JUMP = [
      0x180ec6d33cfd0aba,
      0xd5a61266f0c9392c,
      0xa9582618e03fc9aa,
      0x39abdc4529b1661c
    ].freeze

    # Reference polynomial for a jump of 2**192 generator steps.
    LONG_JUMP = [
      0x76e15d3efefdcbbf,
      0xc5004e441c522fb3,
      0x77710069854ee241,
      0x39109bb02acbe635
    ].freeze

    private_constant :MASK_64, :FLOAT_SCALE, :JUMP, :LONG_JUMP

    # Original seed, before normalization to its low 64 bits.
    # Raw-state construction has no originating seed.
    # @return [Integer, nil] seed supplied to {#initialize}, or nil for {.from_state}
    attr_reader :seed

    # Builds a generator from four exact unsigned 64-bit state words.
    #
    # Bypasses SplitMix64. Words are preserved in `s[0]` through `s[3]` order.
    # @param state0 [Integer] first state word
    # @param state1 [Integer] second state word
    # @param state2 [Integer] third state word
    # @param state3 [Integer] fourth state word
    # @return [Random] a new generator
    # @raise [TypeError] if a word is not an Integer
    # @raise [RangeError] if a word is outside 0..2**64-1
    # @raise [ArgumentError] if all four words are zero, or the arity is incorrect
    # @example Restore a saved state
    #   rng = Xoshiro256::Random.from_state(1, 2, 3, 4)
    #   rng.next_u64 # => 41943041
    #   restored = Xoshiro256::Random.from_state(*rng.state)
    #   restored.next_u64 == rng.next_u64 # => true
    def self.from_state(state0, state1, state2, state3)
      words = [state0, state1, state2, state3]
      raise TypeError, "state words must be Integers" unless words.all?(Integer)
      unless words.all? { |word| word.between?(0, MASK_64) }
        raise RangeError, "state words must be unsigned 64-bit integers"
      end
      raise ArgumentError, "state must not be all zero" if words.all?(&:zero?)

      allocate.tap do |rng|
        rng.instance_variable_set(:@seed, nil)
        rng.instance_variable_set(:@state, words)
      end
    end

    # Expands the low 64 bits of a seed into four state words using SplitMix64.
    # Negative and arbitrarily large Integer seeds are accepted. Seeds with the
    # same low 64 bits produce the same stream.
    # @param seed [Integer] seed; defaults to Ruby's Random.new_seed
    # @raise [TypeError] if seed is not an Integer
    def initialize(seed = ::Random.new_seed)
      raise TypeError, "seed must be an Integer" unless seed.is_a?(Integer)

      @seed = seed
      splitmix_state = seed & MASK_64
      @state = Array.new(4) do
        splitmix_state, value = splitmix64(splitmix_state)
        value
      end
    end

    # Returns the next xoshiro256++ output and advances the state by one step.
    # @return [Integer] unsigned 64-bit value in 0..2**64-1
    def next_u64
      ensure_not_frozen
      step
    end

    alias next next_u64

    # Samples a Float, bounded Integer, or numeric range.
    #
    # Integer bounds use rejection sampling, including bounds larger than 64 bits.
    # As with Ruby's Random#rand, other non-Float Numeric limits (such as
    # Rational) are truncated with +to_int+ and sampled as Integer bounds.
    # Numeric ranges with a non-Integer endpoint are converted to Float; their
    # converted width must be positive and finite. Beginless, endless, empty,
    # and non-numeric ranges are unsupported. Inclusive singleton ranges return
    # their endpoint without advancing the generator.
    # @return [Integer, Float] sampled value, according to the limit's type
    # @overload rand(limit = nil)
    #   @param limit [nil] omitted or nil
    #   @return [Float] value in [0, 1), using 53 random bits
    # @overload rand(limit)
    #   @param limit [Integer] positive exclusive upper bound
    #   @return [Integer] value in 0...limit
    # @overload rand(limit)
    #   @param limit [Float] positive, finite exclusive upper bound
    #   @return [Float] value in [0, limit)
    # @overload rand(limit)
    #   @param limit [Numeric] non-Float bound whose +to_int+ is positive
    #   @return [Integer] value in 0...limit.to_int
    # @overload rand(limit)
    #   @param limit [Range<Integer>] bounded Integer range
    #   @return [Integer] value respecting the range's inclusive or exclusive end
    # @overload rand(limit)
    #   @param limit [Range<Numeric>] bounded numeric range with a non-Integer endpoint
    #   @return [Float] value in the range
    # @raise [ArgumentError] if the bound or range is invalid or unsupported
    def rand(limit = nil)
      ensure_not_frozen

      case limit
      when nil then float
      when Float then float_below(limit)
      when Range then rand_range(limit)
      when Numeric then integer_limit(limit)
      else raise invalid_argument(limit)
      end
    end

    # Generates a binary string by packing outputs in little-endian byte order.
    # A partial final word consumes one full output and discards unused bytes;
    # splitting a request into smaller calls can therefore change the byte stream.
    # A zero-length request does not advance the generator.
    # @param length [Integer] nonnegative number of bytes
    # @return [String] exactly length bytes, with Encoding::BINARY encoding
    # @raise [TypeError] if length is not an Integer
    # @raise [ArgumentError] if length is negative
    def bytes(length)
      ensure_not_frozen
      raise TypeError, "length must be an Integer" unless length.is_a?(Integer)
      raise ArgumentError, "negative string size" if length.negative?

      output = String.new(capacity: length, encoding: Encoding::BINARY)
      remaining = length

      while remaining >= 8
        output << [step].pack("Q<")
        remaining -= 8
      end

      output << [step].pack("Q<").byteslice(0, remaining) if remaining.positive?
      output
    end

    # Advances the state by the equivalent of 2**128 calls to {#next_u64}.
    # Spaced starting states can be used for streams of at most 2**128 outputs.
    # @return [self] this generator, mutated in place
    # @example Create a second stream
    #   first = Xoshiro256::Random.new(42)
    #   second = first.dup.jump
    def jump
      ensure_not_frozen
      apply_jump(JUMP)
      self
    end

    # Advances the state by the equivalent of 2**192 calls to {#next_u64}.
    # Within each resulting stream, {#jump} can partition work further.
    # @return [self] this generator, mutated in place
    def long_jump
      ensure_not_frozen
      apply_jump(LONG_JUMP)
      self
    end

    # Returns a frozen copy of the current four state words, in `s[0]`..`s[3]` order.
    # The snapshot remains unchanged as this generator advances. Pass its words
    # to {.from_state} to resume the stream from this point.
    # @return [Array<Integer>] four unsigned 64-bit words
    def state
      @state.dup.freeze
    end

    # Compares generators by their current state, like Ruby's `Random#==`.
    #
    # Generators of the same class are equal when they will produce the same
    # stream from this point. {#seed} is ignored, so a generator restored with
    # {.from_state} equals the seeded one it was saved from. Equality holds
    # only until one of them advances. `eql?` and `hash` keep their identity
    # semantics, because the state changes on every draw.
    # @param other [Object] object to compare
    # @return [Boolean] true if other is a generator of the same class with the same state
    # @example
    #   a = Xoshiro256::Random.new(42)
    #   b = Xoshiro256::Random.new(42)
    #   a == b # => true
    #   b.next_u64
    #   a == b # => false
    def ==(other)
      other.instance_of?(self.class) && other.state == @state
    end

    private

    # Gives dup and clone their own state array, so copies advance independently.
    def initialize_copy(other)
      super
      @state = @state.dup
    end

    # Advances the state by one step without the frozen check.
    def step
      s0, s1, s2, s3 = @state
      result = (rotate_left((s0 + s3) & MASK_64, 23) + s0) & MASK_64
      t = (s1 << 17) & MASK_64

      s2 ^= s0
      s3 ^= s1
      s1 ^= s2
      s0 ^= s3
      s2 ^= t
      s3 = rotate_left(s3, 45)

      # XOR and rotate_left keep every word within 64 bits, so no masking is needed.
      @state[0] = s0
      @state[1] = s1
      @state[2] = s2
      @state[3] = s3

      result
    end

    # Rejects any call that could advance a frozen generator, even one that consumes no output.
    def ensure_not_frozen
      raise FrozenError.new("can't modify frozen #{self.class}: #{inspect}", receiver: self) if frozen?
    end

    # Builds the ArgumentError raised for unsupported sampling limits.
    def invalid_argument(limit)
      ArgumentError.new("invalid argument - #{limit.inspect}")
    end

    # Converts the high 53 bits of one output into a unit-interval Float.
    def float
      (step >> 11) * FLOAT_SCALE
    end

    # Scales a unit-interval Float, keeping the result below the limit.
    def float_below(limit)
      raise invalid_argument(limit) unless limit.positive? && limit.finite?

      # Multiplication can round up to the limit for subnormal bounds.
      value = float * limit
      value < limit ? value : limit.prev_float
    end

    # Samples below a non-Float Numeric limit truncated with to_int.
    def integer_limit(limit)
      raise invalid_argument(limit) unless limit.real? && limit.respond_to?(:to_int)

      bound = limit.to_int
      raise invalid_argument(limit) unless bound.positive?

      integer_below(bound)
    end

    # Uses rejection sampling to avoid modulo bias; a limit of one consumes no output.
    def integer_below(limit)
      return 0 if limit == 1

      bits = (limit - 1).bit_length
      words = (bits + 63) / 64
      mask = (1 << bits) - 1

      loop do
        value = 0
        words.times { |index| value |= step << (index * 64) }
        value &= mask
        return value if value < limit
      end
    end

    # Dispatches Integer ranges or ranges converted to Float.
    def rand_range(range)
      first = range.begin
      last = range.end

      if first.is_a?(Integer) && last.is_a?(Integer)
        integer_range(first, last, range)
      elsif numeric_real?(first) && numeric_real?(last)
        float_range(first.to_f, last.to_f, range)
      else
        raise invalid_argument(range)
      end
    end

    # Samples a bounded Integer range.
    def integer_range(first, last, range)
      width = last - first
      width += 1 unless range.exclude_end?
      raise invalid_argument(range) unless width.positive?

      first + integer_below(width)
    end

    # Samples a range converted to Float; an inclusive singleton consumes no output.
    def float_range(first, last, range)
      width = last - first
      return first if width.zero? && !range.exclude_end?
      raise invalid_argument(range) unless width.positive? && width.finite?

      value = first + (float * width)
      range.exclude_end? && value >= last ? last.prev_float : value
    end

    # Checks whether a range endpoint can be converted to Float.
    def numeric_real?(value)
      value.is_a?(Numeric) && value.respond_to?(:to_f)
    end

    # Rotates an unsigned 64-bit word, masking the result to 64 bits.
    def rotate_left(value, count)
      ((value << count) | (value >> (64 - count))) & MASK_64
    end

    # Performs one reference SplitMix64 step using unsigned 64-bit arithmetic.
    def splitmix64(state)
      state = (state + 0x9e3779b97f4a7c15) & MASK_64
      z = state
      z = ((z ^ (z >> 30)) * 0xbf58476d1ce4e5b9) & MASK_64
      z = ((z ^ (z >> 27)) * 0x94d049bb133111eb) & MASK_64
      [state, (z ^ (z >> 31)) & MASK_64]
    end

    # Applies a reference jump polynomial to the current state.
    def apply_jump(polynomial)
      jumped = [0, 0, 0, 0]

      polynomial.each do |word|
        64.times do |bit|
          if word[bit] == 1
            4.times { |index| jumped[index] ^= @state[index] }
          end
          step
        end
      end

      @state = jumped
    end
  end
end
