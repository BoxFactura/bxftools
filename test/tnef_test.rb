require_relative "test_helper"
require "tmpdir"
require "open3"

class TnefTest < Minitest::Test
  FIXTURE = File.expand_path("fixtures/payloads/winmail.dat", __dir__)

  def test_ships_as_the_tnef_payload
    assert_equal [ "tnef", "tnef" ], [ Bxftools::Tnef.payload.name, Bxftools::Tnef.payload.binary ]
  end

  # End-to-end wherever a payload ships for this platform. script/smoke_test.sh
  # runs it on every supported distro release.
  def test_lists_the_attachments_of_a_winmail_dat
    skip "no tnef payload for #{Bxftools::Tnef.payload.suffix}" unless Bxftools::Tnef.supported?

    result = Bxftools::Tnef.run("--list", FIXTURE)

    assert result[:ok], result[:out]
    assert_equal [ "bookmark.htm", "zappa_av1.jpg" ], result[:out].lines.map { |line| line.split("|").first.strip }.sort
  end

  # The way the app's tinnef gem calls it: `<command> -K -C <dir>`, winmail.dat on stdin.
  def test_the_executable_unpacks_a_winmail_dat_from_stdin
    skip "no tnef payload for #{Bxftools::Tnef.payload.suffix}" unless Bxftools::Tnef.supported?

    Dir.mktmpdir do |dir|
      out, status = Open3.capture2e(File.expand_path("../bin/tnef", __dir__), "-K", "-C", dir, stdin_data: File.binread(FIXTURE), binmode: true)

      assert status.success?, out
      assert_equal [ "bookmark.htm", "zappa_av1.jpg" ], Dir.children(dir).sort
    end
  end
end
