# frozen_string_literal: true

RSpec.describe Xoshiro256::Random do
  subject(:rng) { described_class.new(1) }

  describe ".from_state" do
    it "preserves the exact supplied unsigned 64-bit words without seed expansion" do
      words = [0xffffffffffffffff, 0, 0, 1]
      expect(described_class.from_state(*words).state).to eq(words)
    end

    it "has no originating seed" do
      expect(described_class.from_state(1, 2, 3, 4).seed).to be_nil
    end

    it "constructs independent generators" do
      first = described_class.from_state(1, 2, 3, 4)
      second = described_class.from_state(1, 2, 3, 4)
      first.next_u64
      expect(second.state).to eq([1, 2, 3, 4])
    end

    [0, 3, 5].each do |count|
      it "rejects #{count} state words" do
        expect { described_class.from_state(*Array.new(count, 1)) }.to raise_error(ArgumentError)
      end
    end

    [nil, "1", 1.0, true].each do |word|
      it "rejects non-integer state word #{word.inspect}" do
        expect { described_class.from_state(1, word, 3, 4) }.to raise_error(TypeError)
      end
    end

    [-1, 1 << 64].each do |word|
      4.times do |index|
        it "rejects out-of-range word #{word} at state index #{index}" do
          words = [1, 2, 3, 4]
          words[index] = word
          expect { described_class.from_state(*words) }.to raise_error(RangeError)
        end
      end
    end

    it "rejects the all-zero state" do
      expect { described_class.from_state(0, 0, 0, 0) }.to raise_error(ArgumentError)
    end
  end

  describe "#state" do
    it "returns a frozen snapshot" do
      expect(rng.state).to be_frozen
    end

    it "prevents mutation through the snapshot" do
      expect { rng.state[0] = 0 }.to raise_error(FrozenError)
    end

    it "does not change previous snapshots when advancing" do
      snapshot = rng.state
      original = snapshot.dup
      rng.next_u64
      expect(snapshot).to eq(original)
    end
  end

  describe "#next_u64" do
    it "matches the xoshiro256++ reference sequence for SplitMix64 seed 1" do
      expect(Array.new(10) { rng.next_u64 }).to eq([
        0xcfc5d07f6f03c29b,
        0xbf424132963fe08d,
        0x19a37d5757aaf520,
        0xbf08119f05cd56d6,
        0x2f47184b86186fa4,
        0x97299fcae7202345,
        0xfca3c79508f41507,
        0x85fea5c90363f221,
        0x18bae5b30d334bd0,
        0x226113c9f026ec16
      ])
    end

    it "is deterministic for a seed" do
      other = described_class.new(1)
      expect(Array.new(100) { rng.next_u64 }).to eq(Array.new(100) { other.next_u64 })
    end
  end

  describe "#rand" do
    it "returns floats in [0, 1) without an argument" do
      values = Array.new(1_000) { rng.rand }
      expect(values).to all(be >= 0.0)
      expect(values).to all(be < 1.0)
    end

    it "returns bounded integers" do
      values = Array.new(1_000) { rng.rand(7) }
      expect(values).to all(be_between(0, 6))
    end

    it "returns bounded floats" do
      expect(Array.new(100) { rng.rand(2.5) }).to all(be >= 0.0)
      expect(Array.new(100) { rng.rand(2.5) }).to all(be < 2.5)
    end

    context "when floating-point arithmetic rounds up to the upper bound" do
      # The first output is UINT64_MAX, so the sampled float is the largest below 1.
      subject(:rng) { described_class.from_state(0xffffffffffffffff, 0, 0, 1) }

      [0.0.next_float, 1.0e-320].each do |limit|
        it "keeps the result below the subnormal limit #{limit}" do
          value = rng.rand(limit)
          expect(value).to be >= 0.0
          expect(value).to be < limit
        end
      end

      [1.0...2.0, 1.0...(1.0.next_float), -2.0...-1.0, 0.0...(0.0.next_float)].each do |range|
        it "keeps the result inside the exclusive range #{range}" do
          expect(range).to cover(rng.rand(range))
        end
      end

      it "allows the upper endpoint of an inclusive range" do
        expect(rng.rand(1.0..2.0)).to eq(2.0)
      end

      it "consumes only one output when correcting a rounded result" do
        expected = rng.dup
        expected.next_u64
        rng.rand(0.0.next_float)
        expect(rng.state).to eq(expected.state)
      end
    end

    it "supports integer ranges" do
      expect(Array.new(100) { rng.rand(10..20) }).to all(be_between(10, 20))
      expect(Array.new(100) { rng.rand(10...20) }).to all(be_between(10, 19))
    end

    it "supports integer limits larger than 64 bits" do
      limit = 1 << 130
      expect(Array.new(100) { rng.rand(limit) }).to all(be_between(0, limit - 1))
    end

    [
      0, -1, 0.5r, -1r,
      0.0, -1.0, Float::NAN, Float::INFINITY, -Float::INFINITY,
      (..5), (1..), (5..1), (1...1), (1.0...1.0), (2.0..1.0),
      (1.0..Float::INFINITY), (-Float::INFINITY..0.0), (-Float::MAX..Float::MAX),
      ("a".."b"), "1", :one, Complex(3, 0), Object.new
    ].each do |limit|
      it "rejects rand(#{limit.inspect}) without advancing" do
        expected = rng.state
        expect { rng.rand(limit) }.to raise_error(ArgumentError, /invalid argument/)
        expect(rng.state).to eq(expected)
      end
    end
  end

  describe ".new" do
    [nil, "1", 1.0, 1r].each do |seed|
      it "rejects the non-Integer seed #{seed.inspect}" do
        expect { described_class.new(seed) }.to raise_error(TypeError)
      end
    end

    it "keeps the original seed" do
      expect(described_class.new(-1).seed).to eq(-1)
    end
  end

  describe "#bytes" do
    it "returns binary bytes of the requested size" do
      bytes = rng.bytes(13)
      expect(bytes.bytesize).to eq(13)
      expect(bytes.encoding).to eq(Encoding::BINARY)
    end

    [nil, 1.5, "8"].each do |length|
      it "rejects the non-Integer length #{length.inspect}" do
        expect { rng.bytes(length) }.to raise_error(TypeError)
      end
    end

    it "rejects a negative length" do
      expect { rng.bytes(-1) }.to raise_error(ArgumentError)
    end
  end

  describe "freezing" do
    subject(:frozen) { described_class.new(1).freeze }

    [[:next_u64], [:next], [:rand], [:rand, 1], [:rand, 1..1], [:bytes, 0], [:bytes, 8], [:jump], [:long_jump]]
      .each do |call|
        it "raises FrozenError from #{call.first}(#{call.drop(1).join}) without changing state" do
          expected = frozen.state
          expect { frozen.public_send(*call) }.to raise_error(FrozenError)
          expect(frozen.state).to eq(expected)
        end
      end

    it "still exposes the state and seed" do
      expect([frozen.state, frozen.seed]).to eq([described_class.new(1).state, 1])
    end

    it "returns an unfrozen generator from dup" do
      expect(frozen.dup.next_u64).to eq(described_class.new(1).next_u64)
    end

    it "keeps clones frozen" do
      expect { frozen.clone.next_u64 }.to raise_error(FrozenError)
    end
  end

  describe "copying" do
    it "copies the state independently" do
      copy = rng.dup
      expect(copy.next_u64).to eq(rng.next_u64)
      copy.next_u64
      expect(copy.state).not_to eq(rng.state)
    end
  end

  describe "#==" do
    it "is true for generators with the same seed" do
      expect(rng).to eq(described_class.new(1))
    end

    it "is false once one generator advances" do
      other = described_class.new(1)
      other.next_u64
      expect(rng).not_to eq(other)
    end

    it "ignores the seed when the state matches" do
      expect(described_class.from_state(*rng.state)).to eq(rng)
    end

    it "holds for copies and frozen generators" do
      expect([rng.dup, rng.dup.freeze]).to all(eq(rng))
    end

    it "is false for other classes, subclasses, and Ruby's Random" do
      subclass = Class.new(described_class)
      expect([subclass.new(1), Random.new(1), rng.state]).to all(satisfy { |other| rng != other })
    end

    it "keeps identity-based eql? and hash" do
      other = described_class.new(1)
      expect([rng.eql?(other), rng.hash == other.hash]).to eq([false, false])
    end
  end

  describe "jumping" do
    it "returns self and advances to a deterministic jump state" do
      expect(rng.jump).to equal(rng)
      expect(rng.state).to eq([
        0x53d630076a137ded,
        0xed07f666882edfc6,
        0x963ec9617b0bdbd3,
        0x84b96906e4b2569a
      ])
    end

    it "supports long_jump" do
      expect(rng.long_jump).to equal(rng)
      expect(rng.state).to eq([
        0x7246d2ee04b0ca0d,
        0x9fbe4f237a8bd3ef,
        0x2aed86dc6ea00584,
        0x6742ebbb2f90ff4a
      ])
    end
  end
end
