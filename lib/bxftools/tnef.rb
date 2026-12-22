require "forwardable"
require_relative "payload"

module Bxftools
  # Ships tnef, replacing the tnef_binary gem. Used to unpack the winmail.dat
  # Outlook attaches to emails. See Payload for how it is packaged.
  #
  # The tinnef gem runs whatever command it is given with "-K -C <dir>" and the
  # winmail.dat on stdin; `bundle exec tnef` (bin/tnef) is that command.
  class Tnef
    class << self
      extend Forwardable
      def_delegators :payload, :run, :exec!, :ensure_binary!, :supported?, :binary_path

      def payload
        @payload ||= Payload.new("tnef")
      end
    end
  end
end
