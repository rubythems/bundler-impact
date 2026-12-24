# frozen_string_literal: true

require "open3"

module Bundler
  module Impact
    # The one place that starts other programs. Never goes through a shell.
    module Shell
      module_function

      # @return [Array(String, String, Integer)] stdout, stderr, exit status
      def capture(*command, chdir: nil, **)
        spawn_options = chdir ? {chdir: chdir.to_s} : {}
        out, err, status = Open3.capture3(*command.map(&:to_s), **spawn_options)
        [out, err, status.exitstatus || USAGE_ERROR]
      rescue SystemCallError => error
        ["", error.message, 127]
      end
    end
  end
end
