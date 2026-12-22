require "dotenv/load" # BXFTOOLS_KEY decrypts the bxfpdf module
require "minitest/autorun"
require "tmpdir"
require "webmock/minitest"
require_relative "../lib/bxftools"

# Bxftools::Pdf keeps the compiled WebAssembly module here between runs (compiling it takes a few
# seconds); the bxfpdf processes the tests start find it through the environment.
ENV["BXFTOOLS_CACHE_DIR"] = File.expand_path("../tmp/wasm-cache", __dir__)

module FakePayload
  # Runs the block with +tool+ (Bxftools::Tidy, Bxftools::Bxfzip ...) backed by a
  # binary that prints each argument it gets followed by "|", so a test sees what
  # the tool was given, spaces and quotes included.
  def with_fake_payload(tool)
    Dir.mktmpdir do |dir|
      real = tool.payload
      fake = Bxftools::Payload.new(real.name, binary: real.binary, bin_dir: dir)
      Dir.mktmpdir do |src|
        File.write(File.join(src, real.binary), "#!/bin/sh\nprintf '%s|' \"$@\"\n")
        File.chmod(0o755, File.join(src, real.binary))
        system("tar", "-czf", fake.archive_path, "-C", src, ".", exception: true)
      end
      tool.instance_variable_set(:@payload, fake)
      yield
    ensure
      tool.instance_variable_set(:@payload, real)
    end
  end
end
