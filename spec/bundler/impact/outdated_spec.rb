# frozen_string_literal: true

require_relative "../../support/fake_shell"

RSpec.describe Bundler::Impact::Outdated do
  subject(:outdated) { described_class.new(shell: shell) }

  let(:shell) { FakeShell.new }
  let(:lockfile) { {"rack" => Bundler::Impact::Lockfile::Entry.new(version: "3.1.0", remote: "https://gems.test/", skip: nil)} }

  describe ".parse" do
    it "reads name, installed and newest versions" do
      output = <<~TEXT

        rack (newest 3.1.8, installed 3.1.0, requested ~> 3.1)
        faraday (newest 2.16.0, installed 2.15.0)
        thor (newest 1.4.0, installed 1.3.2, released 2026-01-01, in cooldown for 2 more days)
      TEXT

      expect(described_class.parse(output)).to eq(
        [%w[rack 3.1.0 3.1.8], %w[faraday 2.15.0 2.16.0], %w[thor 1.3.2 1.4.0]]
      )
    end

    it "ignores lines that are not gems, and git gems" do
      expect(described_class.parse("Resolving dependencies...\nmine (newest 1.0 abc123, installed 1.0 def456)\n")).to be_empty
    end
  end

  describe "#upgrades" do
    it "asks for upgrades the Gemfile allows" do
      shell.outdated = ["rack (newest 3.1.8, installed 3.1.0)\n", "", 1]

      upgrades = outdated.upgrades(lockfile: lockfile, gems: ["rack"])

      expect(shell.commands).to eq([%w[bundle outdated --parseable --filter-strict rack]])
      expect(upgrades.map(&:to_h)).to eq([{name: "rack", before: "3.1.0", after: "3.1.8", remote: "https://gems.test/", skip: nil}])
    end

    it "can consider the newest release" do
      outdated.upgrades(lockfile: lockfile, strict: false)

      expect(shell.commands).to eq([%w[bundle outdated --parseable]])
    end

    it "returns nothing when nothing is outdated" do
      expect(outdated.upgrades(lockfile: lockfile)).to be_empty
    end

    it "raises when bundler fails" do
      shell.outdated = ["", "Could not locate Gemfile", 10]

      expect { outdated.upgrades(lockfile: lockfile) }.to raise_error(Bundler::Impact::Error, /Could not locate Gemfile/)
    end

    it "reports bundler's output when it fails silently" do
      shell.outdated = ["boom", "", 7]

      expect { outdated.upgrades(lockfile: lockfile) }.to raise_error(Bundler::Impact::Error, /boom/)
    end
  end
end
