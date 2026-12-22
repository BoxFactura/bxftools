require_relative "test_helper"
require "tmpdir"

class PdfdetachTest < Minitest::Test
  include FakePayload

  def test_ships_as_the_pdfdetach_payload
    assert_equal [ "pdfdetach", "pdfdetach" ], [ Bxftools::Pdfdetach.payload.name, Bxftools::Pdfdetach.payload.binary ]
  end

  def test_saveall_passes_paths_as_arguments_not_through_a_shell
    with_fake_payload(Bxftools::Pdfdetach) do
      assert_equal "-saveall|-o|/out/morty $HOME|/in/rick's factura.pdf|", Bxftools::Pdfdetach.saveall("/in/rick's factura.pdf", "/out/morty $HOME")[:out]
    end
  end

  # End-to-end wherever a payload ships for this platform. script/smoke_test.sh
  # runs it on every supported distro release.
  def test_saveall_writes_the_embedded_xml
    skip "no pdfdetach payload for #{Bxftools::Pdfdetach.payload.suffix}" unless Bxftools::Pdfdetach.supported?

    Dir.mktmpdir do |dir|
      result = Bxftools::Pdfdetach.saveall(File.expand_path("fixtures/payloads/cfdi.pdf", __dir__), dir)

      assert result[:ok], result[:out]
      assert_includes File.read(File.join(dir, "factura cfdi.xml")), 'Total="100.00"'
    end
  end
end
