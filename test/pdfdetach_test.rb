require_relative "test_helper"
require "tmpdir"

class PdfdetachTest < Minitest::Test
  def test_ships_as_the_pdfdetach_payload
    assert_equal [ "pdfdetach", "pdfdetach" ], [ Bxftools::Pdfdetach.payload.name, Bxftools::Pdfdetach.payload.binary ]
  end

  def test_saveall_passes_paths_as_arguments_not_through_a_shell
    Dir.mktmpdir do |dir|
      fake = Bxftools::Payload.new("pdfdetach", bin_dir: dir)
      Dir.mktmpdir do |src|
        File.write(File.join(src, "pdfdetach"), "#!/bin/sh\nprintf '%s|' \"$@\"\n")
        File.chmod(0o755, File.join(src, "pdfdetach"))
        system("tar", "-czf", fake.archive_path, "-C", src, ".", exception: true)
      end

      with_payload(fake) do
        result = Bxftools::Pdfdetach.saveall("/in/rick's factura.pdf", "/out/morty $HOME")

        assert_equal "-saveall|-o|/out/morty $HOME|/in/rick's factura.pdf|", result[:out]
      end
    end
  end

  # End-to-end wherever a payload is committed for this architecture.
  # script/smoke_test.sh runs it on every supported distro in CI.
  def test_saveall_writes_the_embedded_xml
    skip "no pdfdetach payload for #{Bxftools::Pdfdetach.payload.suffix}" unless Bxftools::Pdfdetach.supported?

    Dir.mktmpdir do |dir|
      result = Bxftools::Pdfdetach.saveall(File.expand_path("fixtures/payloads/cfdi.pdf", __dir__), dir)

      assert result[:ok], result[:out]
      assert_includes File.read(File.join(dir, "factura cfdi.xml")), 'Total="100.00"'
    end
  end

  private

  def with_payload(payload)
    saved = Bxftools::Pdfdetach.payload
    Bxftools::Pdfdetach.instance_variable_set(:@payload, payload)
    yield
  ensure
    Bxftools::Pdfdetach.instance_variable_set(:@payload, saved)
  end
end
