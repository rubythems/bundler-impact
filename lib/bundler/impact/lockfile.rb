# frozen_string_literal: true

require "bundler"

module Bundler
  module Impact
    # The gems a lockfile pins, and where each one comes from.
    class Lockfile
      Entry = Data.define(:version, :remote, :skip)

      attr_reader :entries

      def initialize(path, **)
        raise Error, "lockfile not found: #{path}" unless File.file?(path.to_s)

        parser = Bundler::LockfileParser.new(File.read(path.to_s))
        # A gem with platform variants appears once per platform; the ruby one is listed first.
        @entries = parser.specs.each_with_object({}) do |spec, memo|
          memo[spec.name] ||= entry(spec)
        end
      end

      def [](name)
        entries[name]
      end

      # Gems pinned at a different version in `newer`. Added and removed gems
      # have nothing to compare, so they are left out.
      def upgrades_to(newer, **)
        entries.filter_map do |name, before|
          after = newer[name]
          next if after.nil? || after.version == before.version

          Upgrade.new(
            name: name,
            before: before.version,
            after: after.version,
            remote: after.remote,
            skip: before.skip || after.skip
          )
        end
      end

      private

      def entry(spec)
        source = spec.source
        if source.is_a?(Bundler::Source::Rubygems)
          Entry.new(version: spec.version.to_s, remote: source.remotes.first&.to_s, skip: nil)
        else
          kind = source.class.name.to_s.split("::").last.to_s.downcase
          Entry.new(version: spec.version.to_s, remote: nil, skip: "#{kind} source is not supported")
        end
      end
    end
  end
end
