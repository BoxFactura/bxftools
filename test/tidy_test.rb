require_relative "test_helper"
require "tmpdir"
require "fileutils"

class TidyTest < Minitest::Test
  include FakePayload

  def test_ships_as_the_tidy_payload
    assert_equal [ "tidy", "tidy" ], [ Bxftools::Tidy.payload.name, Bxftools::Tidy.payload.binary ]
  end

  def test_clean_xml_passes_paths_as_arguments_not_through_a_shell
    with_fake_payload(Bxftools::Tidy) do
      assert_equal "-q|--indent|auto|--wrap|500|--show-warnings|no|-o|/out/morty $HOME.xml|-xml|/in/rick's factura.xml|", Bxftools::Tidy.clean_xml("/in/rick's factura.xml", "/out/morty $HOME.xml")[:out]
    end
  end

  # End-to-end wherever a payload ships for this platform. script/smoke_test.sh
  # runs it on every supported distro release.
  def test_clean_xml_escapes_bare_ampersands
    skip "no tidy payload for #{Bxftools::Tidy.payload.suffix}" unless Bxftools::Tidy.supported?

    Dir.mktmpdir do |dir|
      out = File.join(dir, "clean.xml")
      Bxftools::Tidy.clean_xml(File.expand_path("fixtures/payloads/broken.xml", __dir__), out)

      assert_includes File.read(out), 'Descripcion="Tornillos &amp; tuercas"'
    end
  end
end
