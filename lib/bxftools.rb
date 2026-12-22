require_relative "bxftools/captcha_model"
require_relative "bxftools/payload"
require_relative "bxftools/unar"
require_relative "bxftools/tidy"
require_relative "bxftools/pdfdetach"
require_relative "bxftools/tnef"
require_relative "bxftools/bxfzip"
require_relative "bxftools/emlunpack"
# Formerly the insensitive_hash_bxf gem. Stays a top-level class: rows in the
# app's database are stored as YAML tagged !ruby/hash-with-ivars:InsensitiveHash.
require_relative "insensitive_hash"

module Bxftools
  class Error < StandardError; end
  class MissingKeyError < Error; end
  class DecryptionError < Error; end

  # CFDI XML → PDF. Loaded on first use: it brings in wasmtime.
  autoload :Pdf, File.expand_path("bxftools/pdf", __dir__)
  autoload :Cipher, File.expand_path("bxftools/cipher", __dir__)
end
