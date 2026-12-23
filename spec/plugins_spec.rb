# frozen_string_literal: true

require_relative "support/plugin_sandbox"

RSpec.describe "plugins.rb" do # rubocop:disable RSpec/DescribeClass
  let(:plugin_file) { File.join(PluginSandbox::ROOT, "plugins.rb") }
  let(:registered) { [] }
  let(:command) { registered.first.last.new }

  before do
    allow(Bundler::Plugin).to receive(:add_command) { |name, klass| registered << [name, klass] }
    # Bundler loads the file wrapped in an anonymous module, which breaks any
    # constant reference that is not anchored at the top level.
    load plugin_file, true
  end

  it "registers the impact command when loaded the way Bundler loads it" do
    expect(registered.map(&:first)).to eq(["impact"])
    expect(command).to be_a(Bundler::Plugin::API)
  end

  # A load failure makes `bundle plugin install --path DIR` delete DIR.
  it "requires nothing while loading" do
    code = File.readlines(plugin_file).reject { |line| line.start_with?("#") }.join

    expect(code.scan(/^\s*require\b.*/)).to eq(['    require "bundler/impact"'])
    expect(code.index("require")).to be > code.index("def exec")
  end

  it "runs the command line and exits with its status" do
    allow(Bundler::Impact::CLI).to receive(:run).with(["--version"]).and_return(3)

    expect { command.exec("impact", ["--version"]) }.to raise_error(SystemExit) { |error| expect(error.status).to eq(3) }
  end

  it "reports a library that cannot be loaded instead of raising" do
    allow(command).to receive(:require).and_raise(LoadError, "cannot load such file -- version_gem")

    expect { command.exec("impact", []) }
      .to raise_error(SystemExit) { |error| expect(error.status).to eq(4) }
      .and output("bundle impact: could not load bundler-impact: cannot load such file -- version_gem\n").to_stderr
  end

  it "is packaged with the gem, next to the executable" do
    files = Gem::Specification.load(File.join(PluginSandbox::ROOT, "bundler-impact.gemspec")).files

    expect(files).to include("plugins.rb", "exe/bundler-impact", "lib/bundler/impact.rb")
  end

  describe PluginSandbox do
    it "refuses to install from the checkout or anything inside it" do
      expect { described_class.refuse_checkout!(described_class::ROOT) }.to raise_error(ArgumentError, /refusing/)
      expect { described_class.refuse_checkout!(File.join(described_class::ROOT, "lib")) }.to raise_error(ArgumentError, /refusing/)
    end

    it "refuses any git checkout" do
      Dir.mktmpdir do |dir|
        FileUtils.mkdir_p(File.join(dir, ".git"))

        expect { described_class.refuse_checkout!(dir) }.to raise_error(ArgumentError, /refusing/)
      end
    end

    it "installs the plugin from a copy and runs bundle impact", :plugin_install do
      skip "Bundler plugins are exercised on CRuby only" unless RUBY_ENGINE == "ruby"

      sandbox = described_class.new
      begin
        expect(sandbox.install).to eq(["Installed plugin bundler-impact\n", 0]).or(satisfy { |out, status| status.zero? && out.include?("Installed plugin bundler-impact") })
        expect(sandbox.bundle("impact", "--version")).to eq(["bundler-impact #{Bundler::Impact::VERSION}\n", 0])
        expect(File.directory?(sandbox.gem_copy)).to be(true)
      ensure
        sandbox.cleanup
      end
    end
  end
end
