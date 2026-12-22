require "open3"
require "rbconfig"
require "fileutils"
require "tmpdir"

module Bxftools
  # A prebuilt tool shipped as bin/<name>-<platform>.tar.gz, one archive for
  # each supported distro release, named as the bxfzip gem named its binaries:
  # bxfunar-ubuntu-24.04_amd64.tar.gz, tidy-debian-12_amd64.tar.gz.
  #
  # The one for this host is picked from /etc/os-release and the CPU, or forced
  # with BXFTOOLS_SUFFIX (e.g. "debian-12_amd64" on a distro derived from
  # Debian 12). script/platforms lists the releases; script/build.sh has the
  # recipes, and .github/workflows/payloads.yml builds them and runs them on a
  # fresh image of each release before committing them.
  #
  # An archive holds the binary and only the shared libraries its release's
  # base image lacks; the rest resolve from the host. It is expanded next to
  # itself on first use.
  class Payload
    ENV_SUFFIX = "BXFTOOLS_SUFFIX"

    attr_reader :name, :binary, :bin_dir

    def initialize(name, binary: name, bin_dir: File.expand_path("../../bin", __dir__), os_release: "/etc/os-release")
      @name = name
      @binary = binary
      @bin_dir = bin_dir
      @os_release = os_release
    end

    # e.g. "ubuntu-24.04_amd64"
    def suffix
      override = ENV[ENV_SUFFIX].to_s
      override.empty? ? "#{distro}_#{architecture}" : override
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

    # A payload ships for this platform.
    def supported?
      File.exist?(archive_path)
    end

    # The platforms a payload ships for, e.g. [ "debian-12_amd64", "ubuntu-24.04_amd64" ].
    def platforms
      Dir.glob("#{name}-*.tar.gz", base: bin_dir).map { |file| file.delete_prefix("#{name}-").delete_suffix(".tar.gz") }.sort
    end

    # Absolute path to the ready-to-run binary, expanding the archive on first
    # call. nil when no payload ships for this platform.
    def ensure_binary!
      return unless supported?

      expand! unless File.executable?(binary_path)
      binary_path if File.executable?(binary_path)
    end

    # Runs the tool and captures stdout and stderr: { ok:, out: }. +stdin_data+
    # is what the tool reads from its standard input, byte for byte.
    def run(*args, stdin_data: nil)
      path = ensure_binary!
      return { ok: false, out: unavailable } unless path

      out, status = Open3.capture2e(env, path, *args.flatten.map(&:to_s), stdin_data: stdin_data.to_s, binmode: true)
      { ok: status.success?, out: out.force_encoding(Encoding.default_external) }
    end

    # Replaces the current process with the tool. Used by the executables in bin/.
    def exec!(*args)
      path = ensure_binary!
      abort unavailable unless path

      Kernel.exec(env, path, *args.flatten.map(&:to_s))
    end

    # The bundled libraries take precedence over the host's.
    def env
      { "LD_LIBRARY_PATH" => [ payload_dir, ENV["LD_LIBRARY_PATH"] ].compact.reject(&:empty?).join(":") }
    end

    private

    def unavailable
      "[bxftools] no #{name} payload for this platform (#{suffix}); it ships for #{platforms.join(', ')}. " \
        "Set #{ENV_SUFFIX} to run one of those."
    end

    # "ubuntu-24.04", "debian-12": ID and VERSION_ID of /etc/os-release. A
    # payload only runs on the release it was built on, since it leans on that
    # release's libraries: Ubuntu 26.10 does not get ubuntu-26.04's.
    def distro
      id, version = os_release.values_at("ID", "VERSION_ID")
      [ id || "unknown", version ].compact.join("-")
    end

    def os_release
      File.foreach(@os_release).filter_map { |line| line.chomp.match(/\A(\w+)="?(.*?)"?\z/)&.captures }.to_h
    rescue SystemCallError
      {}
    end

    def architecture
      case RbConfig::CONFIG["host_cpu"]
      when "arm64", "aarch64" then "arm64"
      when "x86_64" then "amd64"
      else RbConfig::CONFIG["host_cpu"]
      end
    end

    # Expands into a scratch dir and renames it into place, so no process ever
    # runs a half-written payload. The lock makes processes that start together
    # wait for the first one instead of each expanding its own copy.
    def expand!
      File.open(archive_path) do |archive|
        archive.flock(File::LOCK_EX)
        next if File.executable?(binary_path)

        scratch = Dir.mktmpdir(".#{name}-", bin_dir)
        begin
          next unless system("tar", "-xzf", archive_path, "-C", scratch)

          File.chmod(0o755, scratch) # mktmpdir makes it private to this user
          FileUtils.rm_rf(payload_dir) # what an expansion from before the rename left, if anything
          File.rename(scratch, payload_dir)
        ensure
          FileUtils.rm_rf(scratch) if File.exist?(scratch)
        end
      end
    end
  end
end
