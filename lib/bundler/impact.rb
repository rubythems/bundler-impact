# frozen_string_literal: true

require "version_gem"
require_relative "impact/version"

module Bundler
  # `bundle impact`: for each gem upgrade, ask `smorg impact` whether the
  # change reaches code this project calls.
  module Impact
    class Error < StandardError; end

    # Order doubles as the exit status, as in `smorg impact`.
    VERDICTS = %w[SAFE BEHAVIORAL BREAKING UNKNOWN].freeze
    USAGE_ERROR = 4

    # One gem moving from one version to another.
    # `remote` is the gem server to fetch from; `skip` says why it cannot be analyzed.
    Upgrade = Data.define(:name, :before, :after, :remote, :skip) do
      def initialize(name:, before:, after:, remote: nil, skip: nil, **)
        super(name: name, before: before.to_s, after: after.to_s, remote: remote, skip: skip)
      end
    end

    autoload :CLI, "bundler/impact/cli"
    autoload :GemSource, "bundler/impact/gem_source"
    autoload :Lockfile, "bundler/impact/lockfile"
    autoload :Outdated, "bundler/impact/outdated"
    autoload :Report, "bundler/impact/report"
    autoload :Shell, "bundler/impact/shell"
    autoload :Smorg, "bundler/impact/smorg"
  end
end

Bundler::Impact::Version.class_eval do
  extend VersionGem::Basic
end
