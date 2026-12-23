# frozen_string_literal: true

require_relative "../../support/fake_shell"

RSpec.describe Bundler::Impact::Smorg do
  let(:shell) { FakeShell.new }

  describe "choosing the executable" do
    it "prefers the explicit command" do
      expect(described_class.new(command: "/opt/smorg", shell: shell, env: {"SMORG" => "other"}).command).to eq("/opt/smorg")
    end

    it "then the SMORG environment variable" do
      expect(described_class.new(shell: shell, env: {"SMORG" => "smorg-rb"}).command).to eq("smorg-rb")
    end

    it "then the first StructuredMerge CLI on PATH" do
      Dir.mktmpdir do |dir|
        FileUtils.mkdir_p(File.join(dir, "smorg"))
        FileUtils.touch(File.join(dir, "smorg-rb"))
        File.chmod(0o755, File.join(dir, "smorg-rb"))

        expect(described_class.new(shell: shell, env: {"PATH" => dir}).command).to eq("smorg-rb")
      end
    end

    it "raises when there is none" do
      expect { described_class.new(shell: shell, env: {"PATH" => ""}) }.to raise_error(Bundler::Impact::Error, /no smorg executable/)
    end
  end

  describe "#impact" do
    subject(:smorg) { described_class.new(command: "smorg", shell: shell) }

    it "runs smorg impact and parses its report" do
      shell.smorg = [%({"verdict":"BREAKING"}), "", 2]

      expect(smorg.impact(before: "b", after: "a", consumer: "c")).to eq("verdict" => "BREAKING")
      expect(shell.commands).to eq([%w[smorg impact --before b --after a --consumer c --lang ruby --json]])
    end

    it "raises when smorg reports an error" do
      shell.smorg = ["", "smorg impact: path does not exist\n", 4]

      expect { smorg.impact(before: "b", after: "a", consumer: "c") }
        .to raise_error(Bundler::Impact::Error, "smorg impact failed (4): smorg impact: path does not exist")
    end

    it "raises when the output is not JSON" do
      shell.smorg = ["not json", "", 0]

      expect { smorg.impact(before: "b", after: "a", consumer: "c") }.to raise_error(Bundler::Impact::Error, /invalid JSON/)
    end
  end
end
