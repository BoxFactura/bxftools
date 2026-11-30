require_relative "test_helper"
require "tmpdir"

class UnarTest < Minitest::Test
  def test_ships_as_the_bxfunar_payload
    assert_equal [ "bxfunar", "unar" ], [ Bxftools::Unar.payload.name, Bxftools::Unar.payload.binary ]
  end

  # End-to-end wherever a payload is committed for this architecture.
  # script/smoke_test.sh runs it on every supported distro in CI.
  def test_extracts_a_rar
    skip "no bxfunar payload for #{Bxftools::Unar.payload.suffix}" unless Bxftools::Unar.supported?

    Dir.mktmpdir do |dir|
      result = Bxftools::Unar.run("-force-overwrite", "-output-directory", dir, File.expand_path("fixtures/payloads/cfdi.rar", __dir__))

      assert result[:ok], result[:out]
      assert_equal [ "F10_publico_general.xml" ], Dir.glob("#{dir}/**/*.xml").map { |path| File.basename(path) }
    end
  end
end
