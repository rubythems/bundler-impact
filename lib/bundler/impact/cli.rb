# frozen_string_literal: true

require "bundler"
require "optparse"

module Bundler
  module Impact
    # `bundle impact [options] [GEM...]`
    class CLI
      BANNER = <<~TEXT
        Usage: bundle impact [options] [GEM...]

        For each gem upgrade, report whether the change reaches code this project calls.
        Upgrades come from `bundle outdated`, or from the difference between two lockfiles.

        Exit status: 0 SAFE, 1 BEHAVIORAL, 2 BREAKING, 3 UNKNOWN, 4 error.

      TEXT

      def self.run(argv, **options)
        new(**options).run(argv)
      end

      def initialize(stdout: $stdout, stderr: $stderr, shell: Shell, env: ENV, **)
        @stdout = stdout
        @stderr = stderr
        @shell = shell
        @env = env
      end

      def run(argv)
        options = parse(argv.dup)
        return 0 if options.nil?

        smorg = Smorg.new(command: options[:smorg], shell: @shell, env: @env)
        report = Report.new(analyze(upgrades(options), smorg, options), strict: options.fetch(:strict_verdict, false))
        @stdout.puts(options[:json] ? report.to_json : report.to_s)
        report.exit_status
      rescue OptionParser::ParseError, Error, Bundler::BundlerError, SystemCallError => error
        @stderr.puts("bundle impact: #{error.message}")
        USAGE_ERROR
      end

      private

      def parse(argv)
        options = {gems: [], strict: true}
        parser = OptionParser.new do |opts|
          opts.banner = BANNER
          opts.on("--lockfile PATH", "Lockfile holding the upgraded versions (default: this project's)") { |v| options[:lockfile] = v }
          opts.on("--lockfile-before PATH", "Compare against this older lockfile instead of running `bundle outdated`") { |v| options[:lockfile_before] = v }
          opts.on("--latest", "Consider the newest release even when the Gemfile does not allow it") { options[:strict] = false }
          opts.on("--consumer PATH", "Code to check (default: the project root)") { |v| options[:consumer] = v }
          opts.on("--smorg COMMAND", "smorg executable to use (default: $SMORG, then smorg, smorg-rb, smorg-rs)") { |v| options[:smorg] = v }
          opts.on("--json", "Print JSON") { options[:json] = true }
          opts.on("--strict", "Exit 3 when smorg could not check something") { options[:strict_verdict] = true }
          opts.on("-v", "--version", "Print the version") do
            @stdout.puts("bundler-impact #{VERSION}")
            return nil
          end
          opts.on("-h", "--help", "Print this help") do
            @stdout.puts(opts)
            return nil
          end
        end
        options[:gems] = parser.parse!(argv)
        options
      end

      def upgrades(options)
        lockfile = Lockfile.new(options[:lockfile] || Bundler.default_lockfile)
        found =
          if options[:lockfile_before]
            Lockfile.new(options[:lockfile_before]).upgrades_to(lockfile)
          else
            Outdated.new(shell: @shell).upgrades(lockfile: lockfile, gems: options[:gems], strict: options[:strict])
          end
        options[:gems].empty? ? found : found.select { |upgrade| options[:gems].include?(upgrade.name) }
      end

      def analyze(upgrades, smorg, options)
        consumer = (options[:consumer] || Bundler.root).to_s
        source = GemSource.new(shell: @shell)
        upgrades.map do |upgrade|
          @stderr.puts("Analyzing #{upgrade.name} #{upgrade.before} -> #{upgrade.after}") unless options[:json]
          analyze_one(upgrade, smorg, source, consumer)
        end
      ensure
        source&.cleanup
      end

      # One gem failing to fetch or analyze must not hide the others.
      def analyze_one(upgrade, smorg, source, consumer)
        raise Error, upgrade.skip if upgrade.skip

        before = source.path(upgrade.name, upgrade.before, remote: upgrade.remote)
        after = source.path(upgrade.name, upgrade.after, remote: upgrade.remote)
        Report::Result.new(upgrade: upgrade, report: smorg.impact(before: before, after: after, consumer: consumer), error: nil)
      rescue Error, SystemCallError, Gem::Exception => error
        Report::Result.new(upgrade: upgrade, report: nil, error: error.message)
      end
    end
  end
end
