# frozen_string_literal: true

require "json"

module Bundler
  module Impact
    # Runs `smorg impact`. Any StructuredMerge CLI that implements the shared
    # impact contract will do: the Rust `smorg` or the Ruby `smorg-rb`.
    class Smorg
      CANDIDATES = %w[smorg smorg-rb smorg-rs].freeze

      attr_reader :command

      def initialize(command: nil, shell: Shell, env: ENV, **)
        @shell = shell
        @command = command || env["SMORG"] || self.class.find(env: env)
        raise Error, "no smorg executable found; install smorg or smorg-rb, or set SMORG" if @command.to_s.empty?
      end

      def self.find(env: ENV, **)
        dirs = env.fetch("PATH", "").split(File::PATH_SEPARATOR)
        CANDIDATES.find do |name|
          dirs.any? { |dir| File.executable?(File.join(dir, name)) && !File.directory?(File.join(dir, name)) }
        end
      end

      # @return [Hash] the parsed impact report
      def impact(before:, after:, consumer:, **)
        out, err, status = @shell.capture(
          @command, "impact", "--before", before, "--after", after, "--consumer", consumer, "--lang", "ruby", "--json"
        )
        # 0..3 are verdicts; anything else is a failure, not a result.
        raise Error, "#{@command} impact failed (#{status}): #{err.strip}" unless (0...VERDICTS.size).cover?(status)

        JSON.parse(out)
      rescue JSON::ParserError => error
        raise Error, "#{@command} impact printed invalid JSON: #{error.message}"
      end
    end
  end
end
