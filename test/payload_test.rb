require_relative "test_helper"
require "tmpdir"
require "fileutils"

class PayloadTest < Minitest::Test
  TOOLS = %w[bxfunar tidy pdfdetach tnef bxfzip emlunpack].freeze

  def setup
    @bin_dir = Dir.mktmpdir("bxftools-payload")
    @saved_suffix = ENV.delete("BXFTOOLS_SUFFIX")
    @payload = Bxftools::Payload.new("fake", binary: "fake-bin", bin_dir: @bin_dir)
  end

  def teardown
    ENV["BXFTOOLS_SUFFIX"] = @saved_suffix
    FileUtils.rm_rf(@bin_dir)
  end

  def test_paths_follow_the_name_and_platform
    assert_equal File.join(@bin_dir, "fake-#{@payload.suffix}.tar.gz"), @payload.archive_path
    assert_equal File.join(@bin_dir, "fake-#{@payload.suffix}", "fake-bin"), @payload.binary_path
  end

  def test_the_platform_is_the_distro_release_and_the_cpu
    assert_equal [ "ubuntu-24.04", "debian-12", "ubuntu-22.04" ],
      [ distro("ID=ubuntu\nVERSION_ID=\"24.04\"\n"), distro("ID=debian\nVERSION_ID=\"12\"\n"), distro("NAME=\"Ubuntu\"\nVERSION_ID=\"22.04\"\nID=ubuntu\nID_LIKE=debian\n") ]
    assert_match(/\Adebian-13_\w+\z/, payload_on("ID=debian\nVERSION_ID=\"13\"\n").suffix)
  end

  # A payload leans on the libraries of the release it was built on: the
  # ubuntu-26.04 pdfdetach does not start on 26.10, which has another libssl.
  def test_a_release_only_runs_its_own_payloads
    assert_equal [ "ubuntu-26.10", "fedora-43", "debian", "unknown" ],
      [ distro("ID=ubuntu\nVERSION_ID=\"26.10\"\n"), distro("ID=fedora\nVERSION_ID=43\n"), distro("ID=debian\n"),
        Bxftools::Payload.new("fake", bin_dir: @bin_dir, os_release: "/nonexistent").suffix.rpartition("_").first ]
  end

  def test_the_suffix_can_be_forced
    ENV["BXFTOOLS_SUFFIX"] = "debian-12_amd64"

    assert_equal File.join(@bin_dir, "fake-debian-12_amd64.tar.gz"), payload_on("ID=linuxmint\nVERSION_ID=\"22\"\n").archive_path
  end

  def test_without_an_archive_it_is_unavailable_and_says_what_ships
    FileUtils.touch(File.join(@bin_dir, "fake-debian-12_amd64.tar.gz"))
    FileUtils.touch(File.join(@bin_dir, "fake-ubuntu-24.04_amd64.tar.gz"))
    FileUtils.touch(File.join(@bin_dir, "other-debian-13_amd64.tar.gz"))
    payload = payload_on("ID=fedora\nVERSION_ID=43\n")

    refute payload.supported?
    assert_nil payload.ensure_binary!
    assert_equal [ "debian-12_amd64", "ubuntu-24.04_amd64" ], payload.platforms
    assert_equal({ ok: false, out: "[bxftools] no fake payload for this platform (#{payload.suffix}); it ships for " \
                                   "debian-12_amd64, ubuntu-24.04_amd64. Set BXFTOOLS_SUFFIX to run one of those." }, payload.run("x"))
  end

  def test_expands_on_first_use_keeping_folders_and_permissions
    build_archive

    assert_equal @payload.binary_path, @payload.ensure_binary!
    assert File.executable?(@payload.binary_path)
    assert_equal "data\n", File.read(File.join(@payload.payload_dir, "_internal", "data.txt"))
    assert_equal "755", format("%o", File.stat(@payload.payload_dir).mode & 0o777), "other users of the gem can run it too"
    assert_equal [], hidden_entries
  end

  def test_runs_with_the_bundled_libraries_ahead_of_the_hosts
    build_archive

    with_env("LD_LIBRARY_PATH" => "/host/lib") do
      assert_equal({ ok: true, out: "args=rick morty\nlib=#{@payload.payload_dir}:/host/lib\n" }, @payload.run("rick", :morty))
    end
  end

  def test_feeds_the_tool_its_standard_input_byte_for_byte
    build_archive(script: "cat")
    bytes = "\xFF\x00winmail\r\n\x1A".b

    assert_equal bytes, @payload.run(stdin_data: bytes)[:out].b
  end

  def test_reports_a_failing_run
    build_archive(exit_code: 3)

    refute @payload.run[:ok]
  end

  def test_keeps_the_copy_another_process_already_expanded
    build_archive
    FileUtils.mkdir_p(@payload.payload_dir)
    File.write(@payload.binary_path, "#!/bin/sh\necho winner\n")
    File.chmod(0o755, @payload.binary_path)

    @payload.send(:expand!)

    assert_equal({ ok: true, out: "winner\n" }, @payload.run)
    assert_equal [], hidden_entries
  end

  # Back to the Future
  def test_first_runs_started_together_all_get_the_binary
    build_archive

    runs = with_env("LD_LIBRARY_PATH" => nil) do
      %w[marty doc jennifer biff].map do |name|
        Thread.new { Bxftools::Payload.new("fake", binary: "fake-bin", bin_dir: @bin_dir).run(name) }
      end.map(&:value)
    end

    assert_equal %w[marty doc jennifer biff].map { |name| { ok: true, out: "args=#{name}\nlib=#{@payload.payload_dir}\n" } }, runs
    assert_equal [], hidden_entries
  end

  def test_an_expansion_left_without_its_binary_is_done_again
    build_archive
    FileUtils.mkdir_p(File.join(@payload.payload_dir, "_internal"))
    File.write(File.join(@payload.payload_dir, "_internal", "half.txt"), "half")

    assert_equal @payload.binary_path, @payload.ensure_binary!
    assert_equal [ "data.txt" ], Dir.children(File.join(@payload.payload_dir, "_internal"))
  end

  def test_a_broken_archive_leaves_nothing_behind
    File.write(@payload.archive_path, "not a tar.gz")

    result = :unset
    capture_subprocess_io { result = @payload.ensure_binary! } # tar says why on stderr

    assert_nil result
    assert_equal [ File.basename(@payload.archive_path) ], Dir.children(@bin_dir)
  end

  # Every image in script/platforms has been built: rake payloads:build.
  def test_every_tool_ships_for_every_supported_platform
    platforms = File.readlines(File.expand_path("../script/platforms", __dir__), chomp: true).reject(&:empty?).map { |image| "#{image.tr(':', '-')}_amd64" }.sort

    assert_equal TOOLS.to_h { |tool| [ tool, platforms ] }, TOOLS.to_h { |tool| [ tool, Bxftools::Payload.new(tool).platforms ] }
  end

  private

  def payload_on(os_release)
    path = File.join(@bin_dir, "os-release")
    File.write(path, os_release)
    Bxftools::Payload.new("fake", binary: "fake-bin", bin_dir: @bin_dir, os_release: path)
  end

  def distro(os_release)
    payload_on(os_release).suffix.rpartition("_").first
  end

  def build_archive(exit_code: 0, script: "echo \"args=$*\"\necho \"lib=$LD_LIBRARY_PATH\"")
    Dir.mktmpdir do |src|
      File.write(File.join(src, "fake-bin"), "#!/bin/sh\n#{script}\nexit #{exit_code}\n")
      File.chmod(0o755, File.join(src, "fake-bin"))
      FileUtils.mkdir_p(File.join(src, "_internal"))
      File.write(File.join(src, "_internal", "data.txt"), "data\n")
      system("tar", "-czf", @payload.archive_path, "-C", src, ".", exception: true)
    end
  end

  # Scratch dirs from expanding (.fake-XXXX).
  def hidden_entries
    Dir.children(@bin_dir).grep(/\A\./)
  end

  def with_env(vars)
    saved = vars.keys.to_h { |key| [ key, ENV[key] ] }
    vars.each { |key, value| ENV[key] = value }
    yield
  ensure
    saved.each { |key, value| ENV[key] = value }
  end
end
