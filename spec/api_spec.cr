require "spec"
require "../src/markd"

describe Markd::Options do
  describe "#base_url" do
    it "it disabled by default" do
      options = Markd::Options.new
      Markd.to_html("[foo](bar)", options).should eq %(<p><a href="bar">foo</a></p>\n)
      Markd.to_html("![](bar)", options).should eq %(<p><img src="bar" alt="" /></p>\n)
    end

    it "absolutizes relative urls" do
      options = Markd::Options.new
      options.base_url = URI.parse("http://example.com")
      Markd.to_html("[foo](bar)", options).should eq %(<p><a href="http://example.com/bar">foo</a></p>\n)
      Markd.to_html("[foo](https://example.com/baz)", options).should eq %(<p><a href="https://example.com/baz">foo</a></p>\n)
      Markd.to_html("![](bar)", options).should eq %(<p><img src="http://example.com/bar" alt="" /></p>\n)
      Markd.to_html("![](https://example.com/baz)", options).should eq %(<p><img src="https://example.com/baz" alt="" /></p>\n)
    end
  end
end

describe Markd::Node do
  describe "#to_s" do
    it "prints the node type and its object id in hex" do
      node = Markd::Node.new(Markd::Node::Type::Paragraph)
      node.to_s.should eq "#<Markd::Node:0x#{node.object_id.to_s(16)} @type=Paragraph>"
    end

    it "prints the parent, next sibling and data" do
      parent = Markd::Node.new(Markd::Node::Type::Document)
      child = Markd::Node.new(Markd::Node::Type::Heading)
      sibling = Markd::Node.new(Markd::Node::Type::Paragraph)
      parent.append_child(child)
      parent.append_child(sibling)
      child.data["level"] = 2

      child.to_s.should eq "#<Markd::Node:0x#{child.object_id.to_s(16)} @type=Heading" \
                           " @parent=#{parent}" \
                           " @next=#{sibling}" \
                           " @data={\"level\" => 2}>"
    end
  end
end
