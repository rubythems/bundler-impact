# frozen_string_literal: true

require "bundler"
require "rubygems/package"
require "tmpdir"
require "fileutils"

module Bundler
  module Impact
    # Finds the source of one gem version: the installed copy when there is
    # one, otherwise a fetched copy unpacked to a temporary directory.
    # Nothing is installed and no gem code is run.
    class GemSource
      WORKDIR_PREFIX = "bundler-impact-"

      def initialize(shell: Shell, gem_dirs: nil, workdir: nil, **)
        @shell = shell
        @gem_dirs = gem_dirs || default_gem_dirs
        @workdir = workdir
        @owns_workdir = workdir.nil?
      end

      # @return [String] the directory to scan
      def path(name, version, remote: nil, **)
        scan_root(installed(name, version) || fetched(name, version, remote: remote))
      end

      # Removes only a work directory this object created itself, and only
      # when it is where and what `Dir.mktmpdir` made: this is the one place
      # the gem deletes anything.
      def cleanup
        return unless @owns_workdir && @workdir

        FileUtils.remove_entry(@workdir) if removable?(@workdir)
        @workdir = nil
      end

      private

      def default_gem_dirs
        dirs = Gem.path.dup
        begin
          dirs.unshift(Bundler.bundle_path.to_s)
        rescue Bundler::BundlerError
          # No Gemfile here; RubyGems' own directories are all there is.
        end
        dirs.uniq
      end

      def installed(name, version)
        @gem_dirs.each do |dir|
          candidate = File.join(dir, "gems", "#{name}-#{version}")
          return candidate if File.directory?(candidate)
        end
        nil
      end

      def fetched(name, version, remote: nil)
        target = File.join(workdir, "#{name}-#{version}")
        return target if File.directory?(target)

        command = ["gem", "fetch", name, "--version", version, "--platform", "ruby"]
        command.push("--clear-sources", "--source", remote) if remote
        out, err, status = @shell.capture(*command, chdir: workdir)
        gem_file = File.join(workdir, "#{name}-#{version}.gem")
        unless status.zero? && File.file?(gem_file)
          raise Error, "could not fetch #{name} #{version}: #{(err.strip.empty? ? out : err).strip}"
        end

        Gem::Package.new(gem_file).extract_files(target)
        target
      end

      def workdir
        @workdir ||= Dir.mktmpdir(WORKDIR_PREFIX)
      end

      def removable?(dir)
        return false unless File.directory?(dir) && !File.symlink?(dir)

        File.basename(dir).start_with?(WORKDIR_PREFIX) &&
          File.dirname(File.realpath(dir)) == File.realpath(Dir.tmpdir)
      end

      # A gem's tests and benchmarks are not what a consumer calls.
      def scan_root(gem_root)
        lib = File.join(gem_root, "lib")
        File.directory?(lib) ? lib : gem_root
      end
    end
  end
end
