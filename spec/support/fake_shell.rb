# frozen_string_literal: true

require "rubygems/package"

# Stands in for Bundler::Impact::Shell: answers `bundle outdated`, `gem fetch`
# and `smorg impact` without starting a process or touching the network.
class FakeShell
  attr_reader :commands
  attr_accessor :outdated, :smorg, :fetchable

  def initialize
    @commands = []
    @outdated = ["", "", 0]
    @smorg = [JSON.generate("verdict" => "SAFE", "affected_calls" => [], "uncertainties" => []), "", 0]
    @fetchable = true
  end

  def self.build_gem(dir, name, version)
    Dir.mktmpdir do |source|
      FileUtils.mkdir_p(File.join(source, "lib"))
      File.write(File.join(source, "lib", "#{name}.rb"), "VERSION = #{version.inspect}\n")
      spec = Gem::Specification.new do |s|
        s.name = name
        s.version = version
        s.summary = "fixture"
        s.authors = ["spec"]
        s.files = ["lib/#{name}.rb"]
      end
      # Gem::Package.build reads the files relative to the working directory.
      target = File.join(dir, "#{name}-#{version}.gem")
      Dir.chdir(source) { Gem::Package.build(spec, false, false, target) } # rubocop:disable ThreadSafety/DirChdir
    end
  end

  def capture(*command, chdir: nil, **)
    @commands << command
    case command.first(2)
    when %w[bundle outdated] then outdated
    when %w[gem fetch] then fetch(command, chdir)
    else smorg
    end
  end

  private

  def fetch(command, dir)
    return ["", "ERROR: could not find gem", 1] unless fetchable

    name = command[2]
    version = command[command.index("--version") + 1]
    self.class.build_gem(dir, name, version)
    ["Downloaded #{name}-#{version}", "", 0]
  end
end
