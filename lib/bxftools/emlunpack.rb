require "forwardable"
require_relative "payload"

module Bxftools
  # Ships emlunpack (src/emlunpack), replacing the emlunpack gem. Writes out the
  # attachments of .eml files; the app turns to it when the mail gem finds none
  # in an email. See Payload for how it is packaged.
  class Emlunpack
    class << self
      extend Forwardable
      def_delegators :payload, :run, :exec!, :ensure_binary!, :supported?, :binary_path

      def payload
        @payload ||= Payload.new("emlunpack")
      end

      # Writes the attachments of every .eml in the folder +eml_dir+ into
      # +out_dir+, which is created when missing.
      def unpack(eml_dir, out_dir)
        run("-p", eml_dir, "-o", out_dir)
      end
    end
  end
end
