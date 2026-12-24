# frozen_string_literal: true

require_relative "../../support/fake_shell"

RSpec.describe Bundler::Impact::CLI do
  subject(:status) { described_class.run(argv, stdout: stdout, stderr: stderr, shell: shell, env: {"SMORG" => "smorg"}) }

  let(:shell) { FakeShell.new }
  let(:stdout) { StringIO.new }
  let(:stderr) { StringIO.new }
  let(:dir) { Dir.mktmpdir }
  let(:lock) { write_lock("Gemfile.lock", "3.1.8") }
  let(:argv) { ["--lockfile", lock, "--consumer", dir] }

  after { FileUtils.remove_entry(dir) }

  def write_lock(name, rack)
    File.join(dir, name).tap do |path|
      File.write(path, <<~LOCK)
        GEM
          remote: https://gems.test/
          specs:
            rack (#{rack})

        PLATFORMS
          ruby

        DEPENDENCIES
          rack

        BUNDLED WITH
           2.5.0
      LOCK
    end
  end

  it "prints help" do
    argv.replace(["--help"])

    expect(status).to eq(0)
    expect(stdout.string).to include("Usage: bundle impact", "--lockfile-before")
  end

  it "prints the version" do
    argv.replace(["--version"])

    expect(status).to eq(0)
    expect(stdout.string).to eq("bundler-impact #{Bundler::Impact::VERSION}\n")
  end

  it "rejects unknown options" do
    argv.replace(["--nope"])

    expect(status).to eq(4)
    expect(stderr.string).to eq("bundle impact: invalid option: --nope\n")
  end

  it "fails when no smorg is available" do
    expect(described_class.run(argv, stdout: stdout, stderr: stderr, shell: shell, env: {"PATH" => ""})).to eq(4)
    expect(stderr.string).to include("no smorg executable found")
  end

  it "analyzes what bundle outdated reports" do
    shell.outdated = ["rack (newest 3.2.0, installed 3.1.8)\n", "", 1]
    shell.smorg = [JSON.generate("verdict" => "BEHAVIORAL", "affected_calls" => [], "uncertainties" => []), "", 1]

    expect(status).to eq(1)
    expect(stdout.string).to include("rack  3.1.8 -> 3.2.0  0       0        0          ⚠️ BEHAVIOR CHANGED", "Overall: BEHAVIORAL")
    expect(stderr.string).to eq("Analyzing rack 3.1.8 -> 3.2.0\n")
    smorg = shell.commands.last
    expect(smorg.values_at(0, 1, 6, 7)).to eq(["smorg", "impact", "--consumer", dir])
    expect(smorg[3]).to end_with("rack-3.1.8/lib")
    expect(smorg[5]).to end_with("rack-3.2.0/lib")
  end

  it "passes gem names and --latest to bundle outdated" do
    argv.push("--latest", "rack")

    expect(status).to eq(0)
    expect(shell.commands.first).to eq(%w[bundle outdated --parseable rack])
  end

  it "compares two lockfiles without asking bundler" do
    argv.push("--lockfile-before", write_lock("before.lock", "3.1.0"), "--json", "rack")

    expect(status).to eq(0)
    expect(JSON.parse(stdout.string)["upgrades"].map { |upgrade| upgrade.values_at("name", "before", "after", "verdict") })
      .to eq([%w[rack 3.1.0 3.1.8 SAFE]])
    expect(stderr.string).to be_empty
    expect(shell.commands.map { |command| command.first(2) }).to eq([%w[gem fetch], %w[gem fetch], %w[smorg impact]])
  end

  it "filters lockfile changes by gem name" do
    argv.push("--lockfile-before", write_lock("before.lock", "3.1.0"), "thor")

    expect(status).to eq(0)
    expect(stdout.string).to eq("No gem upgrades to analyze.\n")
  end

  it "keeps going when one gem cannot be analyzed" do
    shell.fetchable = false
    argv.push("--lockfile-before", write_lock("before.lock", "3.1.0"))

    expect(status).to eq(3)
    expect(stdout.string).to include("❓ COULD NOT CHECK (1)\n    could not fetch rack 3.1.0")
  end

  it "exits 3 for anything unchecked only with --strict" do
    report = {
      "verdict" => "SAFE", "strict_verdict" => "UNKNOWN",
      "findings" => [{"level" => "unchecked", "message" => "load-time code of Rack changed (rack.rb)", "sites" => []}]
    }
    shell.outdated = ["rack (newest 3.2.0, installed 3.1.8)\n", "", 1]
    shell.smorg = [JSON.generate(report), "", 0]

    expect(described_class.run(argv.dup, stdout: stdout, stderr: stderr, shell: shell, env: {"SMORG" => "smorg"})).to eq(0)
    expect(described_class.run([*argv, "--strict"], stdout: stdout, stderr: stderr, shell: shell, env: {"SMORG" => "smorg"})).to eq(3)
  end

  it "reports a missing lockfile" do
    argv.replace(["--lockfile", File.join(dir, "missing.lock")])

    expect(status).to eq(4)
    expect(stderr.string).to include("lockfile not found")
  end
end
