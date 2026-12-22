require "forwardable"
require_relative "payload"

module Bxftools
  # Ships tnef, replacing the tnef_binary gem. Used to unpack the winmail.dat
  # Outlook attaches to emails. See Payload for how it is packaged.
  class Tnef
    class << self
      extend Forwardable
      def_delegators :payload, :run, :exec!, :ensure_binary!, :supported?, :binary_path

      def payload
        @payload ||= Payload.new("tnef")
      end

      # Writes the attachments of a winmail.dat, given as its bytes, into the
      # existing directory +out_dir+. A wrong checksum is only a warning (-K),
      # as it was with the tinnef gem.
      def unpack(winmail, out_dir)
        run("-K", "-C", out_dir, stdin_data: winmail)
      end
    end
  end
end
