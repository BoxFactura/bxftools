require_relative "bxftools/credentials"
require_relative "bxftools/binary_manager"
require_relative "bxftools/captcha_model"
require_relative "bxftools/payload"
require_relative "bxftools/unar"
require_relative "bxftools/tidy"
require_relative "bxftools/pdfdetach"
# Formerly the insensitive_hash_bxf gem. Stays a top-level class: rows in the
# app's database are stored as YAML tagged !ruby/hash-with-ivars:InsensitiveHash.
require_relative "insensitive_hash"

module Bxftools
  class Error < StandardError; end
  class MissingKeyError < Error; end
  class DecryptionError < Error; end
end
