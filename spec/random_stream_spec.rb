# frozen_string_literal: true

# Pins the values derived from #next_u64 so that sampling streams stay
# reproducible across releases. #next_u64 itself is pinned by the C vectors.
RSpec.describe Xoshiro256::Random do
  subject(:rng) { described_class.new(42) }

  let(:reference) { described_class.new(42) }

  describe "#rand" do
    it "derives floats from the high 53 bits of each output" do
      expected = Array.new(5) { (reference.next_u64 >> 11) * (2.0**-53) }
      expect(Array.new(5) { rng.rand }).to eq(expected)
    end

    {
      nil         => [0.8143051451229099, 0.3188210400616611, 0.9838941681774888, 0.7011355981347556],
      100         => [31, 17, 12, 56, 86, 70, 71, 84, 66, 13],
      2.5         => [2.0357628628072746, 0.7970526001541528, 2.459735420443722, 1.752838995336889],
      (10..20)    => [11, 18, 13, 16, 16, 17, 14, 12, 18, 18],
      (1.0...2.0) => [1.8143051451229097, 1.3188210400616611, 1.9838941681774886, 1.7011355981347556],
      5r          => [1, 4, 0, 3, 4],
      (1 << 130)  => [
        108_489_178_136_377_426_524_146_879_670_963_824_799,
        610_297_952_835_631_449_728_042_364_423_584_101_816,
        1_226_759_599_868_872_150_133_417_189_242_870_314_326
      ]
    }.each do |limit, expected|
      it "produces a stable stream for rand(#{limit.inspect})" do
        expect(Array.new(expected.length) { rng.rand(limit) }).to eq(expected)
      end
    end

    [1, 1r, 1..1, 1...2, 1.5..1.5].each do |limit|
      it "returns the only possible value for rand(#{limit.inspect}) without advancing" do
        expect(rng.rand(limit)).to eq(limit.is_a?(Range) ? limit.begin : 0)
        expect(rng.state).to eq(reference.state)
      end
    end
  end

  describe "#bytes" do
    it "packs whole outputs in little-endian order" do
      expect(rng.bytes(16)).to eq([reference.next_u64, reference.next_u64].pack("Q<2"))
    end

    it "produces a stable stream" do
      expect(rng.bytes(20).unpack1("H*")).to eq("9f6876444f4d76d091376f5774419e518ced240c")
    end

    it "consumes a full output for a partial word and discards the unused bytes" do
      expect(rng.bytes(3)).to eq([reference.next_u64].pack("Q<").byteslice(0, 3))
      expect(rng.state).to eq(reference.state)
    end

    it "changes the byte stream when a partial request is split" do
      packed = [reference.next_u64, reference.next_u64].pack("Q<2")
      expect(rng.bytes(4) + rng.bytes(4)).to eq(packed.byteslice(0, 4) + packed.byteslice(8, 4))
    end

    it "returns an empty binary string for zero bytes without advancing" do
      expect(rng.bytes(0)).to eq("".b)
      expect(rng.state).to eq(reference.state)
    end
  end
end
