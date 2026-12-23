# frozen_string_literal: true

namespace :plugin do
  desc "Install this gem as a Bundler plugin from a throwaway copy and run `bundle impact --version`"
  task :try do
    require_relative "../spec/support/plugin_sandbox"

    sandbox = PluginSandbox.new
    begin
      output, status = sandbox.install
      puts output
      abort("plugin install failed (#{status})") unless status.zero?

      output, status = sandbox.bundle("impact", "--version")
      puts output
      abort("bundle impact failed (#{status})") unless status.zero?
    ensure
      sandbox.cleanup
    end
  end
end
