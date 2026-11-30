require_relative "test_helper"
require "tmpdir"
require "fileutils"

class TidyTest < Minitest::Test
  def test_ships_as_the_tidy_payload
    assert_equal [ "tidy", "tidy" ], [ Bxftools::Tidy.payload.name, Bxftools::Tidy.payload.binary ]
  end

  def test_clean_xml_passes_paths_as_arguments_not_through_a_shell
    Dir.mktmpdir do |dir|
      fake = Bxftools::Payload.new("tidy", bin_dir: dir)
      Dir.mktmpdir do |src|
        File.write(File.join(src, "tidy"), "#!/bin/sh\nprintf '%s|' \"$@\"\n")
        File.chmod(0o755, File.join(src, "tidy"))
        system("tar", "-czf", fake.archive_path, "-C", src, ".", exception: true)
      end

      with_payload(fake) do
        result = Bxftools::Tidy.clean_xml("/in/rick's factura.xml", "/out/morty $HOME.xml")

        assert_equal "-q|--indent|auto|--wrap|500|--show-warnings|no|-o|/out/morty $HOME.xml|-xml|/in/rick's factura.xml|", result[:out]
      end
    end
  end

  # End-to-end wherever a payload is committed for this architecture.
  # script/smoke_test.sh runs it on every supported distro in CI.
  def test_clean_xml_escapes_bare_ampersands
    skip "no tidy payload for #{Bxftools::Tidy.payload.suffix}" unless Bxftools::Tidy.supported?

    Dir.mktmpdir do |dir|
      out = File.join(dir, "clean.xml")
      Bxftools::Tidy.clean_xml(File.expand_path("fixtures/payloads/broken.xml", __dir__), out)

      assert_includes File.read(out), 'Descripcion="Tornillos &amp; tuercas"'
    end
  end

  private

  def with_payload(payload)
    saved = Bxftools::Tidy.payload
    Bxftools::Tidy.instance_variable_set(:@payload, payload)
    yield
  ensure
    Bxftools::Tidy.instance_variable_set(:@payload, saved)
  end
end
