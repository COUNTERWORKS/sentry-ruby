# frozen_string_literal: true

module Sentry
  module SolidQueue
    class ContextFilter
      ACTIVEJOB_RESERVED_PREFIX_REGEX = /^_aj_/
      SOLID_QUEUE_NAME = "SolidQueue"

      attr_reader :context

      def initialize(context)
        @context = context
        @has_global_id = defined?(GlobalID)
      end

      def transaction_name
        "#{SOLID_QUEUE_NAME}/#{context["class"]}"
      end

      def filtered
        filter_context(context)
      end

      private

      def filter_context(hash)
        case hash
        when Array
          hash.map { |arg| filter_context(arg) }
        when Hash
          Hash[hash.map { |key, value| filter_context_hash(key, value) }]
        else
          if has_global_id? && hash.is_a?(GlobalID)
            hash.to_s
          else
            hash
          end
        end
      end

      def filter_context_hash(key, value)
        key_s = key.to_s
        key_s = key_s.sub(ACTIVEJOB_RESERVED_PREFIX_REGEX, "") if key_s.match?(ACTIVEJOB_RESERVED_PREFIX_REGEX)
        [key_s, filter_context(value)]
      end

      def has_global_id?
        @has_global_id
      end
    end
  end
end
