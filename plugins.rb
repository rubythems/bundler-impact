# frozen_string_literal: true

# Loaded by Bundler when this gem is installed as a plugin:
#   bundle plugin install bundler-impact
#
# Bundler loads this file inside an anonymous module, so constants are
# referenced from the top level and the command class is not nested in Bundler.
require "bundler/impact"

# Registers `bundle impact` with Bundler's plugin system.
class BundlerImpactCommand < ::Bundler::Plugin::API
  command "impact"

  def exec(_command, args)
    exit(::Bundler::Impact::CLI.run(args))
  end
end
