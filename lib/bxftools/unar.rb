require "forwardable"
require_relative "payload"

module Bxftools
  # Ships the `unar` archive extractor, replacing the standalone unar_bxf gem.
  # See Payload for how it is packaged.
  class Unar
    class << self
      extend Forwardable
      def_delegators :payload, :run, :exec!, :ensure_binary!, :supported?, :binary_path

      def payload
        @payload ||= Payload.new("bxfunar", binary: "unar")
      end
    end
  end
end
