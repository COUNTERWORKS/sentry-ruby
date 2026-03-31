require "spec_helper"

RSpec.describe Sentry::SolidQueue::Configuration do
  it "initializes without error" do
    expect { described_class.new }.not_to raise_error
  end

  it "defaults report_after_job_retries to false" do
    config = described_class.new
    expect(config.report_after_job_retries).to eq(false)
  end

  it "defaults propagate_traces to true" do
    config = described_class.new
    expect(config.propagate_traces).to eq(true)
  end

  it "allows setting propagate_traces" do
    config = described_class.new
    config.propagate_traces = false
    expect(config.propagate_traces).to eq(false)
  end
end
