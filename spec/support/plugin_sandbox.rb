# frozen_string_literal: true

require "bundler"
require "fileutils"
require "open3"
require "tmpdir"

# Installs this gem as a Bundler plugin from a throwaway copy.
#
# `bundle plugin install --path DIR` deletes DIR when the plugin fails to
# load, so the real checkout must never be given to it. Everything here works
# on a copy under the system temporary directory.
class PluginSandbox
  ROOT = File.expand_path("../..", __dir__)

  attr_reader :dir

  def initialize
    @dir = File.realpath(Dir.mktmpdir("bundler-impact-plugin"))
    copy_gem
    FileUtils.mkdir_p(app)
    File.write(File.join(app, "Gemfile"), %(source "https://rubygems.org"\n))
  end

  # The copy of the gem: only the files the gem ships, plus its gemspec.
  def gem_copy
    File.join(dir, "gem")
  end

  # An empty project to install the plugin into.
  def app
    File.join(dir, "app")
  end

  def install
    self.class.refuse_checkout!(gem_copy)
    bundle("plugin", "install", "bundler-impact", "--path", gem_copy)
  end

  # @return [Array(String, Integer)] combined output and exit status
  def bundle(*args)
    env = {
      "BUNDLE_GEMFILE" => File.join(app, "Gemfile"),
      "BUNDLE_USER_HOME" => File.join(dir, "home"),
      # A plugin installed from a path resolves its dependencies from installed
      # gems only, so the child must see the gems this process sees (in CI
      # they live in vendor/bundle, which an unbundled environment drops).
      "GEM_PATH" => Gem.path.join(File::PATH_SEPARATOR),
    }
    Bundler.with_unbundled_env do
      output, status = Open3.capture2e(env, "bundle", *args, chdir: app)
      [output, status.exitstatus]
    end
  end

  def cleanup
    FileUtils.remove_entry(dir) if File.directory?(dir)
  end

  def self.refuse_checkout!(path)
    resolved = File.realpath(path)
    inside_checkout = resolved == ROOT || resolved.start_with?("#{ROOT}/")
    raise ArgumentError, "refusing to install a plugin from the checkout: #{resolved}" if inside_checkout || File.exist?(File.join(resolved, ".git"))
  end

  private

  def copy_gem
    spec = Gem::Specification.load(File.join(ROOT, "bundler-impact.gemspec"))
    [*spec.files, "bundler-impact.gemspec"].uniq.each do |file|
      target = File.join(gem_copy, file)
      FileUtils.mkdir_p(File.dirname(target))
      FileUtils.cp(File.join(ROOT, file), target)
    end
  end
end
