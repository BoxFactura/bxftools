require_relative "test_helper"
require "tmpdir"
require "open3"

class TnefTest < Minitest::Test
  include FakePayload

  FIXTURE = File.expand_path("fixtures/payloads/winmail.dat", __dir__)

  def test_ships_as_the_tnef_payload
    assert_equal [ "tnef", "tnef" ], [ Bxftools::Tnef.payload.name, Bxftools::Tnef.payload.binary ]
  end

  def test_unpack_passes_the_folder_as_an_argument_not_through_a_shell
    with_fake_payload(Bxftools::Tnef) do
      assert_equal "-K|-C|/out/morty $HOME|", Bxftools::Tnef.unpack("winmail bytes", "/out/morty $HOME")[:out]
    end
  end

  # End-to-end wherever a payload ships for this platform. script/smoke_test.sh
  # runs it on every supported distro release.
  def test_unpack_writes_the_attachments_of_a_winmail_dat
    skip "no tnef payload for #{Bxftools::Tnef.payload.suffix}" unless Bxftools::Tnef.supported?

    Dir.mktmpdir do |dir|
      result = Bxftools::Tnef.unpack(File.binread(FIXTURE), dir)

      assert result[:ok], result[:out]
      assert_equal [ [ "bookmark.htm", 85_805 ], [ "zappa_av1.jpg", 2_937 ] ], Dir.children(dir).sort.map { |name| [ name, File.size(File.join(dir, name)) ] }
    end
  end

  def test_unpack_fails_on_what_is_not_a_winmail_dat
    skip "no tnef payload for #{Bxftools::Tnef.payload.suffix}" unless Bxftools::Tnef.supported?

    Dir.mktmpdir do |dir|
      assert_equal [ false, [] ], [ Bxftools::Tnef.unpack("not a winmail.dat", dir)[:ok], Dir.children(dir) ]
    end
  end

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
