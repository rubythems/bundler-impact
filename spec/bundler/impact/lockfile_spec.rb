# frozen_string_literal: true

RSpec.describe Bundler::Impact::Lockfile do
  def lockfile(dir, name, rack:, extra: "")
    path = File.join(dir, name)
    File.write(path, <<~LOCK)
      GIT
        remote: https://github.com/example/mine.git
        revision: 0123456789abcdef0123456789abcdef01234567
        specs:
          mine (#{rack})

      GEM
        remote: https://gems.test/
        specs:
          rack (#{rack})
          thor (1.3.2)
      #{extra}
      PLATFORMS
        ruby

      DEPENDENCIES
        mine!
        rack
        thor

      BUNDLED WITH
         2.5.0
    LOCK
    described_class.new(path)
  end

  it "reads versions and remotes" do
    Dir.mktmpdir do |dir|
      entry = lockfile(dir, "a.lock", rack: "3.1.0")["rack"]

      expect(entry.to_h).to eq(version: "3.1.0", remote: "https://gems.test/", skip: nil)
    end
  end

  it "lists gems whose version differs, and why one cannot be analyzed" do
    Dir.mktmpdir do |dir|
      before = lockfile(dir, "a.lock", rack: "3.1.0")
      after = lockfile(dir, "b.lock", rack: "3.1.8", extra: "    zeitwerk (2.7.0)")

      expect(before.upgrades_to(after).map(&:to_h)).to eq(
        [
          {name: "mine", before: "3.1.0", after: "3.1.8", remote: nil, skip: "git source is not supported"},
          {name: "rack", before: "3.1.0", after: "3.1.8", remote: "https://gems.test/", skip: nil}
        ]
      )
    end
  end

  it "raises for a missing file" do
    expect { described_class.new("/no/such/Gemfile.lock") }.to raise_error(Bundler::Impact::Error, /lockfile not found/)
  end
end
