# frozen_string_literal: true

RSpec.describe Bundler::Impact do
  it "has a version number" do
    expect(described_class::VERSION).not_to be_nil
  end

  it "orders verdicts by exit status" do
    expect(described_class::VERDICTS).to eq(%w[SAFE BEHAVIORAL BREAKING UNKNOWN])
  end

  describe described_class::Upgrade do
    it "stores versions as strings" do
      upgrade = described_class.new(name: "rack", before: Gem::Version.new("3.1.0"), after: "3.1.8")

      expect(upgrade.to_h).to eq(name: "rack", before: "3.1.0", after: "3.1.8", remote: nil, skip: nil)
    end
  end
end
