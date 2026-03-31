# frozen_string_literal: true

require "sentry/solid_queue/context_filter"

module Sentry
  module SolidQueue
    class ErrorHandler
      def call(exception, context = {}, retry_info = {})
        return unless Sentry.initialized?
        return if already_reported?(exception)

        scope = Sentry.get_current_scope

        context_filter = Sentry::SolidQueue::ContextFilter.new(context)

        Sentry::SolidQueue.capture_exception(
          exception,
          contexts: { solid_queue: context_filter.filtered },
          hint: { background: false }
        )

        mark_reported!(exception)
      ensure
        scope&.clear
      end

      private

      def already_reported?(exception)
        exception.instance_variable_get(:@_sentry_reported) == true
      end

      def mark_reported!(exception)
        exception.instance_variable_set(:@_sentry_reported, true)
      end
    end
  end
end
