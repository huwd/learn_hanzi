require "rails_helper"

RSpec.describe ApplicationHelper, type: :helper do
  describe "#hanzi_size_class" do
    it "returns text-9xl for a single character" do
      expect(helper.hanzi_size_class("你")).to eq("text-9xl")
    end

    it "returns text-9xl for two characters" do
      expect(helper.hanzi_size_class("你好")).to eq("text-9xl")
    end

    it "returns text-8xl for three characters" do
      expect(helper.hanzi_size_class("你好吗")).to eq("text-8xl")
    end

    it "returns text-7xl for four or more characters" do
      expect(helper.hanzi_size_class("你好吗？")).to eq("text-7xl")
    end
  end

  describe "#nav_link_to" do
    it "marks the link as the current page when the path matches" do
      allow(helper.request).to receive(:path).and_return("/review")

      expect(helper.nav_link_to("Review", "/review")).to eq('<a aria-current="page" href="/review">Review</a>')
    end

    it "marks the link as current for pages beneath its path" do
      allow(helper.request).to receive(:path).and_return("/learn/progress/trajectory/hsk1")

      expect(helper.nav_link_to("Progress", "/learn/progress")).to include('aria-current="page"')
    end

    it "does not mark a link whose path only shares a prefix" do
      allow(helper.request).to receive(:path).and_return("/reviewers")

      expect(helper.nav_link_to("Review", "/review")).not_to include("aria-current")
    end

    it "does not mark other links" do
      allow(helper.request).to receive(:path).and_return("/settings")

      expect(helper.nav_link_to("Review", "/review")).to eq('<a href="/review">Review</a>')
    end
  end
end
