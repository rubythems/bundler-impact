# frozen_string_literal: true

RSpec.describe Bundler::Impact::Shell do
  it "returns output, error output and exit status" do
    out, err, status = described_class.capture(Gem.ruby, "-e", "puts 1; warn 2; exit 3")

    expect([out, err, status]).to eq(["1\n", "2\n", 3])
  end

  it "runs in the given directory" do
    Dir.mktmpdir do |dir|
      out, = described_class.capture(Gem.ruby, "-e", "print Dir.pwd", chdir: dir)

      expect(File.realpath(out)).to eq(File.realpath(dir))
    end
  end

  it "reports a missing program as a failure instead of raising" do
    _out, err, status = described_class.capture("bundler-impact-no-such-program")

    expect(status).to eq(127)
    expect(err).to include("No such file")
  end
end
