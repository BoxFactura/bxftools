require_relative "test_helper"
require "tmpdir"
require "fileutils"

class BxfzipTest < Minitest::Test
  include FakePayload

  def test_ships_as_the_bxfzip_payload
    assert_equal [ "bxfzip", "bxfzip" ], [ Bxftools::Bxfzip.payload.name, Bxftools::Bxfzip.payload.binary ]
  end

  def test_append_passes_paths_as_arguments_not_through_a_shell
    with_fake_payload(Bxftools::Bxfzip) do
      assert_equal "-z|/out/neo's $HOME.zip|-p|/tmp/lote 1|", Bxftools::Bxfzip.append("/out/neo's $HOME.zip", "/tmp/lote 1")[:out]
    end
  end

  def test_append_takes_what_to_delete_and_what_to_leave_last
    with_fake_payload(Bxftools::Bxfzip) do
      assert_equal [ "-z|a.zip|-p|lote|-d|.bxfdata|--last|map.csv|.bxfdata|", "-z|a.zip|-d|neo.pdf|trinity.pdf|", "-z|a.zip|-p|lote|" ],
        [ Bxftools::Bxfzip.append("a.zip", "lote", delete: ".bxfdata", last: [ "map.csv", ".bxfdata" ])[:out],
          Bxftools::Bxfzip.append("a.zip", delete: [ "neo.pdf", "trinity.pdf" ])[:out],
          Bxftools::Bxfzip.append("a.zip", "lote", delete: [], last: nil)[:out] ]
    end
  end

  # End-to-end wherever the payloads ship for this platform: the three batches
  # of an export, each one replacing the entry the one before left last.
  def test_builds_a_zip_in_batches
    skip "no bxfzip payload for #{Bxftools::Bxfzip.payload.suffix}" unless Bxftools::Bxfzip.supported? && Bxftools::Unar.supported?

    Dir.mktmpdir do |dir|
      zip = File.join(dir, "facturas.zip")
      File.write(File.join(dir, "map.csv"), "1,neo\n")
      batches = [ [ "facturas.xlsx", "pdf/neo.pdf" ], [ "pdf/trinity.pdf" ], [ "pdf/morpheus.pdf" ] ].each_with_index.map do |files, i|
        files.each { |file| FileUtils.mkdir_p(File.dirname(File.join(dir, "lote#{i}", file))) && File.write(File.join(dir, "lote#{i}", file), file) }
        File.join(dir, "lote#{i}")
      end

      results = [
        Bxftools::Bxfzip.append(zip, batches[0], last: [ File.join(dir, "map.csv"), ".bxfdata" ]),
        Bxftools::Bxfzip.append(zip, batches[1], delete: ".bxfdata", last: [ File.join(dir, "map.csv"), ".bxfdata" ]),
        Bxftools::Bxfzip.append(zip, batches[2], delete: ".bxfdata")
      ]

      assert_equal [ { ok: true, out: "" } ] * 3, results
      Bxftools::Unar.run("-force-overwrite", "-no-directory", "-output-directory", File.join(dir, "out"), zip)
      assert_equal [ "facturas.xlsx", "pdf/morpheus.pdf", "pdf/neo.pdf", "pdf/trinity.pdf" ],
        Dir.glob("**/*", File::FNM_DOTMATCH, base: File.join(dir, "out")).select { |file| File.file?(File.join(dir, "out", file)) }.sort
    end
  end

  def test_reports_why_it_failed
    skip "no bxfzip payload for #{Bxftools::Bxfzip.payload.suffix}" unless Bxftools::Bxfzip.supported?

    Dir.mktmpdir do |dir|
      result = Bxftools::Bxfzip.append(File.join(dir, "a.zip"), File.join(dir, "missing"))

      assert_equal [ false, true ], [ result[:ok], result[:out].include?("does not exist or is not a directory") ]
    end
  end
end
