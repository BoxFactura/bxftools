require "forwardable"
require_relative "payload"

module Bxftools
  # Ships bxfzip (src/bxfzip), replacing the bxfzip gem. Builds a zip a batch at
  # a time without rewriting it. See Payload for how it is packaged.
  class Bxfzip
    class << self
      extend Forwardable
      def_delegators :payload, :run, :exec!, :ensure_binary!, :supported?, :binary_path

      def payload
        @payload ||= Payload.new("bxfzip")
      end

      # Updates the zip at +zip+, creating it when there is none. In this order:
      # drops the entries named in +delete+, adds every file under +folder+, and
      # appends the file +last+ ([ path, name in the zip ]) so that it stays the
      # last entry, the one the next batch can delete without leaving a gap.
      def append(zip, folder = nil, delete: [], last: nil)
        args = [ "-z", zip ]
        args.push("-p", folder) if folder
        args.push("-d", *Array(delete)) unless Array(delete).empty?
        args.push("--last", *last) if last
        run(*args)
      end
    end
  end
end
