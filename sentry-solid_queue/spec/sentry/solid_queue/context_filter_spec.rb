require "spec_helper"
require "sentry/solid_queue/context_filter"

RSpec.describe Sentry::SolidQueue::ContextFilter do
  let(:context) do
    {
      "class" => "MyJob",
      "job_id" => "123",
      "arguments" => ["arg1"],
      "queue_name" => "default"
    }
  end

  subject { described_class.new(context) }

  describe "#transaction_name" do
    it "returns SolidQueue/JobClass" do
      expect(subject.transaction_name).to eq("SolidQueue/MyJob")
    end
  end

  describe "#filtered" do
    it "returns the context duplicated" do
      expect(subject.filtered).to eq(context)
      expect(subject.filtered).not_to be(context)
    end

    it "strips _aj_ prefix from ActiveJob reserved keys" do
      context_with_aj = context.merge(
        "arguments" => [{ "_aj_globalid" => "gid://app/User/1", "_aj_symbol_keys" => ["name"] }]
      )
      filter = described_class.new(context_with_aj)
      result = filter.filtered

      args = result["arguments"].first
      expect(args).to have_key("globalid")
      expect(args).to have_key("symbol_keys")
      expect(args).not_to have_key("_aj_globalid")
      expect(args).not_to have_key("_aj_symbol_keys")
    end

    it "converts GlobalID objects to strings" do
      skip "GlobalID not available" unless defined?(GlobalID)

      gid = GlobalID.new("gid://app/User/1")
      context_with_gid = context.merge("arguments" => [gid])
      filter = described_class.new(context_with_gid)
      result = filter.filtered

      expect(result["arguments"].first).to be_a(String)
    end
  end
end
