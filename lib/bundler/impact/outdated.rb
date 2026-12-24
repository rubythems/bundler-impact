# frozen_string_literal: true

module Bundler
  module Impact
    # Asks `bundle outdated` which upgrades are available.
    class Outdated
      LINE = /\A(?<name>\S+) \(newest (?<newest>\S+?),? installed (?<installed>[^,)\s]+)/

      def initialize(shell: Shell, **)
        @shell = shell
      end

      # `strict` keeps to versions the Gemfile's requirements allow, which are
      # the upgrades `bundle update` would actually take.
      def upgrades(lockfile:, gems: [], strict: true, chdir: nil, **)
        command = ["bundle", "outdated", "--parseable"]
        command << "--filter-strict" if strict
        out, err, status = @shell.capture(*command, *gems, chdir: chdir)
        # 0 means nothing is outdated, 1 means the list follows.
        raise Error, "bundle outdated failed: #{err.strip.empty? ? out.strip : err.strip}" unless [0, 1].include?(status)

        self.class.parse(out).map do |name, installed, newest|
          locked = lockfile[name]
          Upgrade.new(name: name, before: installed, after: newest, remote: locked&.remote, skip: locked&.skip)
        end
      end

      # A git gem's version is followed by a revision, which has no released
      # gem to fetch, so those lines do not match.
      #
      # @return [Array<Array(String, String, String)>] name, installed, newest
      def self.parse(output)
        output.to_s.each_line.filter_map do |line|
          match = LINE.match(line.strip)
          [match[:name], match[:installed], match[:newest]] if match
        end
      end
    end
  end
end
