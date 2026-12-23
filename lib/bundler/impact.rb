# frozen_string_literal: true

require "version_gem"
require_relative "impact/version"

module Bundler
  module Impact
    class Error < StandardError; end
    # Your code goes here...
  end
end

Bundler::Impact::Version.class_eval do
  extend VersionGem::Basic
end
