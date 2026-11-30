require_relative "test_helper"
require "tmpdir"
require "fileutils"

class PayloadTest < Minitest::Test
  def setup
    @bin_dir = Dir.mktmpdir("bxftools-payload")
    @payload = Bxftools::Payload.new("fake", binary: "fake-bin", bin_dir: @bin_dir)
  end

  def teardown
    FileUtils.rm_rf(@bin_dir)
  end

  def test_paths_follow_the_name_and_architecture
    assert_match(/\Alinux_\w+\z/, @payload.suffix)
    assert_equal File.join(@bin_dir, "fake-#{@payload.suffix}.tar.gz"), @payload.archive_path
    assert_equal File.join(@bin_dir, "fake-#{@payload.suffix}", "fake-bin"), @payload.binary_path
  end

  def test_without_an_archive_it_is_unavailable
    refute @payload.supported?
    assert_nil @payload.ensure_binary!
    assert_equal({ ok: false, out: "[bxftools] fake unavailable for this platform (#{@payload.suffix})" }, @payload.run("x"))
  end

  def test_expands_on_first_use_keeping_folders_and_permissions
    build_archive

    assert_equal @payload.binary_path, @payload.ensure_binary!
    assert File.executable?(@payload.binary_path)
    assert_equal "data\n", File.read(File.join(@payload.payload_dir, "_internal", "data.txt"))
    assert_equal [], hidden_entries
  end

  def test_runs_with_the_bundled_libraries_ahead_of_the_hosts
    build_archive

    with_env("LD_LIBRARY_PATH" => "/host/lib") do
      assert_equal({ ok: true, out: "args=rick morty\nlib=#{@payload.payload_dir}:/host/lib\n" }, @payload.run("rick", :morty))
    end
  end

  def test_reports_a_failing_run
    build_archive(exit_code: 3)

    refute @payload.run[:ok]
  end

  def test_keeps_the_copy_a_racing_process_already_expanded
    build_archive
    FileUtils.mkdir_p(@payload.payload_dir)
    File.write(@payload.binary_path, "#!/bin/sh\necho winner\n")
    File.chmod(0o755, @payload.binary_path)

    @payload.send(:expand!)

    assert_equal({ ok: true, out: "winner\n" }, @payload.run)
    assert_equal [], hidden_entries
  end

  private

  def build_archive(exit_code: 0)
    Dir.mktmpdir do |src|
      File.write(File.join(src, "fake-bin"), "#!/bin/sh\necho \"args=$*\"\necho \"lib=$LD_LIBRARY_PATH\"\nexit #{exit_code}\n")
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
