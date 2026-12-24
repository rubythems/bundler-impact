# frozen_string_literal: true

# Loaded by Bundler when this gem is installed as a plugin:
#   bundle plugin install bundler-impact
#
# KEEP THIS FILE TRIVIAL. If loading it raises, `bundle plugin install` treats
# the install as failed and deletes the plugin's directory. With
# `--path DIR` that directory is DIR itself, so a mistake here can delete a
# developer's checkout. Therefore:
#
# - Nothing is required at load time. The library loads when the command runs.
# - Bundler loads this file inside an anonymous module, so every constant is
#   referenced from the top level and the class is not nested in `Bundler`.
#
# To try the plugin from a checkout, use `rake plugin:try`, which installs
# from a throwaway copy. Never run `bundle plugin install --path` on a checkout.
class BundlerImpactCommand < ::Bundler::Plugin::API
  command "impact"

  def exec(_command, args)
    require "bundler/impact"
    exit(::Bundler::Impact::CLI.run(args))
  rescue ::LoadError => error
    warn("bundle impact: could not load bundler-impact: #{error.message}")
    exit(4)
  end
end
