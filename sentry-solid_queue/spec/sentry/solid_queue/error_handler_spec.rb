require "spec_helper"

RSpec.describe Sentry::SolidQueue::ErrorHandler do
  subject { described_class.new }

  let(:transport) do
    Sentry.get_current_client.transport
  end

  before do
    perform_basic_setup
  end

  describe "#call" do
    it "captures exception via Sentry" do
      exception = RuntimeError.new("boom")

      subject.call(exception)

      expect(transport.events.count).to eq(1)
      event = transport.events.first.to_h
      expect(event[:exception][:values][0][:type]).to eq("RuntimeError")
      expect(event[:exception][:values][0][:value]).to match("boom")
      expect(event[:exception][:values][0][:mechanism][:handled]).to eq(false)
      expect(event[:exception][:values][0][:mechanism][:type]).to eq("solid_queue")
    end

    it "captures exception with context" do
      exception = RuntimeError.new("boom context")
      context = { "class" => "MyJob", "job_id" => "123" }

      subject.call(exception, context)

      expect(transport.events.count).to eq(1)
      event = transport.events.first.to_h
      expect(event[:contexts][:solid_queue]).to eq({ "class" => "MyJob", "job_id" => "123" })
    end

    it "marks exception as reported" do
      exception = RuntimeError.new("boom")

      subject.call(exception)

      expect(exception.instance_variable_get(:@_sentry_reported)).to eq(true)
    end

    it "skips already reported exceptions" do
      exception = RuntimeError.new("boom")
      exception.instance_variable_set(:@_sentry_reported, true)

      subject.call(exception)

      expect(transport.events.count).to eq(0)
    end

    it "clears scope in ensure" do
      exception = RuntimeError.new("boom")
      scope = Sentry.get_current_scope
      scope.set_tags(queue: "default")

      subject.call(exception)

      expect(Sentry.get_current_scope.tags).to be_empty
    end

    context "when report_after_job_retries is true" do
      before do
        Sentry.configuration.solid_queue.report_after_job_retries = true
      end

      it "reports on first execution (executions == 0, no retry_on configured)" do
        exception = RuntimeError.new("first failure")

        subject.call(exception, {}, executions: 0)

        expect(transport.events.count).to eq(1)
      end

      it "reports after retries exhausted (executions > 0)" do
        exception = RuntimeError.new("final retry")

        subject.call(exception, {}, executions: 3)

        expect(transport.events.count).to eq(1)
      end

      it "reports when retry info is not available" do
        exception = RuntimeError.new("no retry info")

        subject.call(exception, {})

        expect(transport.events.count).to eq(1)
      end
    end
  end
end
