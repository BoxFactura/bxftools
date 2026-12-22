require_relative "test_helper"
require "tmpdir"
require "fileutils"

class EmlunpackTest < Minitest::Test
  include FakePayload

  def test_ships_as_the_emlunpack_payload
    assert_equal [ "emlunpack", "emlunpack" ], [ Bxftools::Emlunpack.payload.name, Bxftools::Emlunpack.payload.binary ]
  end

  def test_unpack_passes_paths_as_arguments_not_through_a_shell
    with_fake_payload(Bxftools::Emlunpack) do
      assert_equal "-p|/in/rick's mails|-o|/out/morty $HOME|", Bxftools::Emlunpack.unpack("/in/rick's mails", "/out/morty $HOME")[:out]
    end
  end

  # End-to-end wherever a payload ships for this platform. script/smoke_test.sh
  # runs it on every supported distro release.
  def test_unpack_writes_an_attachment_with_an_encoded_accented_name
    skip "no emlunpack payload for #{Bxftools::Emlunpack.payload.suffix}" unless Bxftools::Emlunpack.supported?

    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "eml"))
      FileUtils.cp(File.expand_path("fixtures/payloads/attachment.eml", __dir__), File.join(dir, "eml"))

      result = Bxftools::Emlunpack.unpack(File.join(dir, "eml"), File.join(dir, "attachments"))

      assert result[:ok], result[:out]
      assert_equal [ "Factura señor ñandú.xml" ], Dir.children(File.join(dir, "attachments"))
      assert_includes File.read(File.join(dir, "attachments", "Factura señor ñandú.xml")), 'Total="100.00"'
    end
  end
end
