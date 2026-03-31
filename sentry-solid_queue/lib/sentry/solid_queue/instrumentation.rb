# frozen_string_literal: true

require "sentry/solid_queue/context_filter"

module Sentry
  module SolidQueue
    module Instrumentation
      def self.included(base)
        base.around_enqueue do |job, block|
          next block.call unless Sentry.initialized?
          next block.call unless job.class.queue_adapter_name == "solid_queue"

          sentry_context = {
            "user" => Sentry.get_current_scope.user
          }

          if Sentry.configuration.solid_queue.propagate_traces
            sentry_context["trace_propagation_headers"] = Sentry.get_trace_propagation_headers
          end

          sentry_context.compact!

          job.instance_variable_set(:@_sentry_context, sentry_context) unless sentry_context.empty?

          Sentry.with_child_span(op: "queue.publish", description: job.class.name) do |span|
            if span
              span.set_data(Span::DataConventions::MESSAGING_MESSAGE_ID, job.job_id)
              span.set_data(Span::DataConventions::MESSAGING_DESTINATION_NAME, job.queue_name)
            end

            block.call
          end
        end

        base.around_perform do |job, block|
          next block.call unless Sentry.initialized?
          next block.call unless job.class.queue_adapter_name == "solid_queue"

          sentry_context = job.instance_variable_get(:@_sentry_context) || {}

          Sentry.clone_hub_to_current_thread
          scope = Sentry.get_current_scope

          if (user = sentry_context["user"])
            scope.set_user(user)
          end

          context = {
            "class" => job.class.name,
            "job_id" => job.job_id,
            "queue_name" => job.queue_name,
            "arguments" => job.arguments
          }

          scope.set_contexts(solid_queue: context)
          scope.set_tags(queue: job.queue_name, jid: job.job_id)

          context_filter = Sentry::SolidQueue::ContextFilter.new(context)
          scope.set_transaction_name(context_filter.transaction_name, source: :task)

          transaction = Sentry.start_transaction(transaction: Sentry.continue_trace(
            sentry_context["trace_propagation_headers"] || {},
            name: scope.transaction_name,
            op: "queue.process",
            origin: "auto.queue.solid_queue"
          ))

          finish_transaction = ->(txn, status) {
            return unless txn
            txn.set_http_status(status)
            txn.finish
          }

          if transaction
            scope.set_span(transaction)

            transaction.set_data(Span::DataConventions::MESSAGING_MESSAGE_ID, job.job_id)
            transaction.set_data(Span::DataConventions::MESSAGING_DESTINATION_NAME, job.queue_name)

            if job.enqueued_at
              latency = ((Time.now - job.enqueued_at) * 1000).to_i
              transaction.set_data(Span::DataConventions::MESSAGING_MESSAGE_RECEIVE_LATENCY, latency)
            end

            retry_count = job.executions
            if retry_count > 0
              transaction.set_data(Span::DataConventions::MESSAGING_MESSAGE_RETRY_COUNT, retry_count)
            end
          end

          # Store context in thread-local for ErrorHandler access via on_thread_error
          Thread.current[:_sentry_solid_queue_context] = context
          Thread.current[:_sentry_solid_queue_retry_info] = {
            executions: job.executions
          }

          begin
            block.call
          rescue Exception => e
            finish_transaction.call(transaction, 500)
            raise
          end

          finish_transaction.call(transaction, 200)
          scope.clear
          Thread.current[:_sentry_solid_queue_context] = nil
          Thread.current[:_sentry_solid_queue_retry_info] = nil
        end
      end

      def serialize
        super.merge("_sentry_context" => @_sentry_context)
      end

      def deserialize(job_data)
        super
        @_sentry_context = job_data["_sentry_context"]
      end
    end
  end
end
