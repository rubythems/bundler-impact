# frozen_string_literal: true

require_relative "../../support/fake_shell"

RSpec.describe Bundler::Impact::GemSource do
  let(:shell) { FakeShell.new }

  it "uses the installed gem when there is one" do
    Dir.mktmpdir do |home|
      FileUtils.mkdir_p(File.join(home, "gems", "rack-3.1.0", "lib"))
      source = described_class.new(shell: shell, gem_dirs: [home])

      expect(source.path("rack", "3.1.0")).to eq(File.join(home, "gems", "rack-3.1.0", "lib"))
      expect(shell.commands).to be_empty
    end
  end

  it "scans the gem root when there is no lib directory" do
    Dir.mktmpdir do |home|
      FileUtils.mkdir_p(File.join(home, "gems", "odd-1.0"))

      expect(described_class.new(shell: shell, gem_dirs: [home]).path("odd", "1.0")).to eq(File.join(home, "gems", "odd-1.0"))
    end
  end

  it "fetches and unpacks a gem that is not installed, once" do
    Dir.mktmpdir do |work|
      source = described_class.new(shell: shell, gem_dirs: [], workdir: work)

      2.times { expect(source.path("rack", "3.1.8", remote: "https://gems.test/")).to eq(File.join(work, "rack-3.1.8", "lib")) }
      expect(File.read(File.join(work, "rack-3.1.8", "lib", "rack.rb"))).to eq(%(VERSION = "3.1.8"\n))
      expect(shell.commands).to eq(
        [%w[gem fetch rack --version 3.1.8 --platform ruby --clear-sources --source https://gems.test/]]
      )
    end
  end

  it "leaves a work directory it was given in place" do
    Dir.mktmpdir do |work|
      described_class.new(shell: shell, gem_dirs: [], workdir: work).cleanup

      expect(File.directory?(work)).to be(true)
    end
  end

  it "raises when the gem cannot be fetched" do
    shell.fetchable = false
    source = described_class.new(shell: shell, gem_dirs: [])

    expect { source.path("rack", "9.9.9") }.to raise_error(Bundler::Impact::Error, /could not fetch rack 9.9.9: ERROR/)
  ensure
    source.cleanup
  end

  it "removes its own work directory" do
    source = described_class.new(shell: shell, gem_dirs: [])
    work = File.dirname(source.path("rack", "3.1.8"), 2)

    source.cleanup

    expect(File.directory?(work)).to be(false)
  end

  it "never removes a directory it did not make in the temporary directory" do
    Dir.mktmpdir do |elsewhere|
      precious = File.join(elsewhere, "bundler-impact-looks-right")
      FileUtils.mkdir_p(precious)
      source = described_class.new(shell: shell, gem_dirs: [])
      source.instance_variable_set(:@workdir, precious)

      source.cleanup

      expect(File.directory?(precious)).to be(true)
    end
  end

  it "looks in RubyGems' and Bundler's directories by default" do
    expect(described_class.new(shell: shell).instance_variable_get(:@gem_dirs)).to include(*Gem.path)
  end
end
