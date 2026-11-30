require "forwardable"
require_relative "payload"

module Bxftools
  # Ships poppler's pdfdetach, replacing the pdfdetach gem. Used to pull CFDI
  # XML embedded in PDF invoices. See Payload for how it is packaged.
  class Pdfdetach
    class << self
      extend Forwardable
      def_delegators :payload, :run, :ensure_binary!, :supported?, :binary_path

      def payload
        @payload ||= Payload.new("pdfdetach")
      end

      # Writes every file embedded in the PDF at +src+ into the existing
      # directory +out_dir+, under its embedded name.
      def saveall(src, out_dir)
        run("-saveall", "-o", out_dir, src)
      end
    end
  end
end
