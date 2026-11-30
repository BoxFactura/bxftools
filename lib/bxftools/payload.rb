require "open3"
require "rbconfig"
require "fileutils"
require "tmpdir"

module Bxftools
  # A prebuilt tool shipped as bin/<name>-linux_<arch>.tar.gz.
  #
  # Every payload is built once, on the oldest supported distro, and carries
  # every shared library it needs except glibc. A binary linked against an older
  # glibc runs on any newer one, so the same archive serves every supported
  # platform. .github/workflows/payloads.yml builds them and runs them on each
  # supported distro before committing them; script/build.sh has the recipes.
  #
  # The archive is expanded next to itself on first use.
  class Payload
    attr_reader :name, :binary, :bin_dir

    def initialize(name, binary: name, bin_dir: File.expand_path("../../bin", __dir__))
      @name = name
      @binary = binary
      @bin_dir = bin_dir
    end

    # e.g. "linux_amd64"
    def suffix
      "linux_#{architecture}"
    end

    def archive_path
      File.join(bin_dir, "#{name}-#{suffix}.tar.gz")
    end

    def payload_dir
      File.join(bin_dir, "#{name}-#{suffix}")
    end

    def binary_path
      File.join(payload_dir, binary)
    end

    # A payload ships for this architecture.
    def supported?
      File.exist?(archive_path)
    end

    # Absolute path to the ready-to-run binary, expanding the archive on first
    # call. nil when no payload ships for this architecture.
    def ensure_binary!
      return unless supported?

      expand! unless File.executable?(binary_path)
      binary_path if File.executable?(binary_path)
    end

    # Runs the tool and captures stdout and stderr: { ok:, out: }.
    def run(*args)
      path = ensure_binary!
      return { ok: false, out: "[bxftools] #{name} unavailable for this platform (#{suffix})" } unless path

      out, status = Open3.capture2e(env, path, *args.flatten.map(&:to_s))
      { ok: status.success?, out: out }
    end

    # Replaces the current process with the tool. Used by the executables in bin/.
    def exec!(*args)
      path = ensure_binary!
      abort "[bxftools] no #{name} payload for this platform (#{suffix})" unless path

      Kernel.exec(env, path, *args.flatten.map(&:to_s))
    end

    # The bundled libraries take precedence over the host's.
    def env
      { "LD_LIBRARY_PATH" => [ payload_dir, ENV["LD_LIBRARY_PATH"] ].compact.reject(&:empty?).join(":") }
    end

    private

    def architecture
      case RbConfig::CONFIG["host_cpu"]
      when "arm64", "aarch64" then "arm64"
      when "x86_64" then "amd64"
      else RbConfig::CONFIG["host_cpu"]
      end
    end

    # Expands into a scratch dir and renames it into place, so a process racing
    # us never sees a half-written payload. The loser of the race keeps the
    # winner's copy.
    def expand!
      scratch = Dir.mktmpdir(".#{name}-", bin_dir)
      return unless system("tar", "-xzf", archive_path, "-C", scratch)

      File.rename(scratch, payload_dir)
    rescue Errno::EEXIST, Errno::ENOTEMPTY
      nil
    ensure
      FileUtils.rm_rf(scratch) if scratch && File.exist?(scratch)
    end
  end
end
