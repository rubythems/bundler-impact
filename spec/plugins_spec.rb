# frozen_string_literal: true

RSpec.describe "plugins.rb" do # rubocop:disable RSpec/DescribeClass
  let(:registered) { [] }

  before do
    allow(Bundler::Plugin).to receive(:add_command) { |name, klass| registered << [name, klass] }
  end

  # Bundler loads the file wrapped in an anonymous module, which breaks any
  # constant reference that is not anchored at the top level.
  it "registers the impact command when loaded the way Bundler loads it" do
    load File.expand_path("../plugins.rb", __dir__), true

    expect(registered.map(&:first)).to eq(["impact"])
    expect(registered.first.last.ancestors).to include(Bundler::Plugin::API)
  end

  it "runs the command line and exits with its status" do
    load File.expand_path("../plugins.rb", __dir__), true
    allow(Bundler::Impact::CLI).to receive(:run).with(["--version"]).and_return(0)

    expect { registered.first.last.new.exec("impact", ["--version"]) }
      .to raise_error(SystemExit) { |error| expect(error.status).to eq(0) }
  end
end
