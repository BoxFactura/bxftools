require "forwardable"
require_relative "payload"

module Bxftools
  # Ships HTML Tidy, replacing the standalone tidy_bxf gem. Used to repair
  # malformed CFDI XML. See Payload for how it is packaged.
  class Tidy
    class << self
      extend Forwardable
      def_delegators :payload, :run, :ensure_binary!, :supported?, :binary_path

      def payload
        @payload ||= Payload.new("tidy")
      end

      # Writes a cleaned-up copy of the XML at +src+ to +out+. Tidy exits 1 when
      # it only had warnings, so check that +out+ exists rather than :ok.
      def clean_xml(src, out)
        run("-q", "--indent", "auto", "--wrap", "500", "--show-warnings", "no", "-o", out, "-xml", src)
      end
    end
  end
end
