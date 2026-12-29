require "./spec_helper"

describe "Markdown parser regressions" do
  it "treats CR, CRLF, and LF as line endings" do
    Markd.to_html("line1\rline2\r\nline3\n").should eq("<p>line1\nline2\nline3</p>\n")
  end

  it "keeps the final block's source line with or without a trailing newline" do
    options = Markd::Options.new(source_pos: true)
    ["a", "a\n"].each do |input|
      Markd.to_html(input, options).should eq(%(<p data-source-pos="1:1-1:1">a</p>\n))
    end
  end

  it "keeps unmatched link openers from crossing paragraphs" do
    Markd.to_html("[open\n\nclose](url)").should eq("<p>[open</p>\n<p>close](url)</p>\n")
  end

  it "treats malformed entity references as text without swallowing inlines" do
    Markd.to_html("&;").should eq("<p>&amp;;</p>\n")
    Markd.to_html("x & *hi* &amp;").should eq("<p>x &amp; <em>hi</em> &amp;</p>\n")
  end

  it "does not copy the remaining paragraph for each entity" do
    input = "&amp;" * 2048
    before = GC.stats.total_bytes
    html = Markd.to_html(input)
    allocated = GC.stats.total_bytes - before
    html.should eq("<p>#{input}</p>\n")
    # Copying all the suffixes alone would allocate over 10 MiB.
    allocated.should be < 5 * 1024 * 1024
  end

  it "only decodes complete entities at the current byte offset" do
    Markd.to_html("é & &amp; &#x41; &#12345678; &;").should eq("<p>é &amp; &amp; A &amp;#12345678; &amp;;</p>\n")
  end

  it "decodes numeric entities above the basic multilingual plane" do
    Markd.to_html("&#x1F600;").should eq("<p>😀</p>\n")
    Markd.to_html("[x](&#x1F600;)").should eq(%(<p><a href="%F0%9F%98%80">x</a></p>\n))
    Markd.to_html("&#x110000;").should eq("<p>�</p>\n")
  end

  it "preserves URI escapes in inline links, references, and autolinks" do
    Markd.to_html("[x](a%2Fb)").should eq(%(<p><a href="a%2Fb">x</a></p>\n))
    Markd.to_html("[r]: /a%3Fb%26c\n\n[r]").should eq(%(<p><a href="/a%3Fb%26c">r</a></p>\n))
    Markd.to_html("<https://example.com/a%26b>").should eq(
      %(<p><a href="https://example.com/a%26b">https://example.com/a%26b</a></p>\n)
    )
  end

  it "resolves one-character labels" do
    Markd.to_html("[r]: /url\n\n[x][r]").should eq(%(<p><a href="/url">x</a></p>\n))
  end

  it "collapses whitespace in reference labels" do
    Markd.to_html("[a  b]: /url\n\n[a b]").should eq(%(<p><a href="/url">a b</a></p>\n))
    Markd.to_html("[a\tb]: /url\t\n\n[a b]").should eq(%(<p><a href="/url">a b</a></p>\n))
  end

  it "normalizes form feeds and vertical tabs in labels and rejects blank labels" do
    ["\f", "\v"].each do |space|
      Markd.to_html("[#{space}a#{space}b]: /u\n\n[a b]").should eq(%(<p><a href="/u">a b</a></p>\n))
      Markd.to_html("[#{space}]: /u").should eq("<p>[#{space}]: /u</p>\n")
    end
  end

  it "uses Unicode spaces and symbols to determine emphasis boundaries" do
    Markd.to_html("a*💡*").should eq("<p>a*💡*</p>\n")
    Markd.to_html("a\u2002*💡*").should eq("<p>a\u2002<em>💡</em></p>\n")
    Markd.to_html("*a*\u00A0b").should eq("<p><em>a</em>\u00A0b</p>\n")
    Markd.to_html("*a\u2002* b").should eq("<p>*a\u2002* b</p>\n")
  end

  it "recognizes Setext headings inside block quotes" do
    Markd.to_html("> foo\n> ---").should eq("<blockquote>\n<h2>foo</h2>\n</blockquote>\n")
  end

  it "does not leave an empty paragraph before a thematic break after a definition" do
    Markd.to_html("> [foo]: /url\n> ---\n\n[foo]").should eq(
      %(<blockquote>\n<hr />\n</blockquote>\n<p><a href="/url">foo</a></p>\n)
    )
    Markd.to_html("> [foo]: /url\n> Title\n> ---").should eq("<blockquote>\n<h2>Title</h2>\n</blockquote>\n")
  end

  it "ends a table before an ATX heading that contains a pipe" do
    options = Markd::Options.new(gfm: true)
    html = Markd.to_html("A | B\n--- | ---\n# Heading | Text", options)
    html.should eq("<table>\n<thead>\n<tr>\n<th>A</th>\n<th>B</th>\n</tr>\n</thead>\n</table>\n<h1>Heading | Text</h1>\n")
  end

  it "preserves UTF-8 characters while scanning autolinks" do
    options = Markd::Options.new(autolink: true)
    Markd.to_html("ä @foo", options).should eq("<p>ä @foo</p>\n")
  end

  it "emits punctuation and following text once after autolinks" do
    options = Markd::Options.new(autolink: true)
    Markd.to_html("www.example.com/...? tail", options).should eq(
      %(<p><a href="http://www.example.com/">www.example.com/</a>...? tail</p>\n)
    )
    Markd.to_html("(http://www.example.com/path.) end", options).should eq(
      %(<p>(<a href="http://www.example.com/path">http://www.example.com/path</a>.) end</p>\n)
    )
  end

  it "links a scheme URL with a single-label host" do
    options = Markd::Options.new(autolink: true)
    Markd.to_html("**Autolink and http://inlines**", options).should eq(
      %(<p><strong>Autolink and <a href="http://inlines">http://inlines</a></strong></p>\n)
    )
  end

  it "keeps ports, queries and fragments on scheme autolinks" do
    options = Markd::Options.new(autolink: true)
    %w[http://localhost:3000/docs http://localhost?mode=debug http://localhost#top https://example.org:8080?q=x#y].each do |url|
      Markd.to_html(url, options).should eq(%(<p><a href="#{url}">#{url}</a></p>\n))
    end
  end

  it "does not link a prefix of an unsupported authority" do
    options = Markd::Options.new(autolink: true)
    %w[https://café.org http://alice@example.org http://localhost:bad/path http://example.org:80oops].each do |url|
      Markd.to_html(url, options).should eq("<p>#{url}</p>\n")
    end
  end

  it "leaves delimiters after a host or port for the inline parser" do
    options = Markd::Options.new(autolink: true)
    Markd.to_html("http://localhost:3000; next", options).should eq(
      %(<p><a href="http://localhost:3000">http://localhost:3000</a>; next</p>\n)
    )
    Markd.to_html("www.example.org`code`", options).should eq(
      %(<p><a href="http://www.example.org">www.example.org</a><code>code</code></p>\n)
    )
  end

  it "trims punctuation and unmatched parentheses in either order" do
    options = Markd::Options.new(autolink: true)
    %w[https://example.org/path https://example.org/a(b)].each do |url|
      Markd.to_html("(#{url}).", options).should eq(%(<p>(<a href="#{url}">#{url}</a>).</p>\n))
    end
  end

  it "keeps balanced URL brackets inside image and link labels" do
    options = Markd::Options.new(autolink: true)
    url = "https://example.org/?tags[]=x"
    Markd.to_html("![see #{url} now](pic.png)", options).should eq(%(<p><img src="pic.png" alt="see #{url} now" /></p>\n))
    Markd.to_html("[see #{url}](/p)", options).should eq(%(<p><a href="/p">see #{url}</a></p>\n))
    Markd.to_html("[see https://example.org/a\\]b](/p)", options).should eq(
      %(<p><a href="/p">see https://example.org/a]b</a></p>\n)
    )
  end

  it "links a one-character address after an embedded mailto prefix" do
    options = Markd::Options.new(autolink: true)
    Markd.to_html("xmailto:a@b.com", options).should eq(%(<p>xmailto:<a href="mailto:a@b.com">a@b.com</a></p>\n))
  end

  it "retains autolink alongside the pending fixture tag" do
    fixtures = extract_spec_tests(File.join(__DIR__, "fixtures/gfm-regression.txt"))
    fixtures["Regression tests"].values.find!(&.["markdown"].includes?("[^widely-cited]"))
      .["test_tags"].split.should eq(%w[footnotes autolink pending])
  end

  it "keeps explicit links and autolinks from nesting" do
    options = Markd::Options.new(autolink: true)
    Markd.to_html("[www.example.com](/p)", options).should eq(%(<p><a href="/p">www.example.com</a></p>\n))
    Markd.to_html("[label a@b.com](/p)", options).should eq(%(<p><a href="/p">label a@b.com</a></p>\n))
    Markd.to_html("[see https://example.com/a](/p)", options).should eq(
      %(<p><a href="/p">see https://example.com/a</a></p>\n)
    )
    Markd.to_html("[<https://example.com>](u)").should eq(
      %(<p>[<a href="https://example.com">https://example.com</a>](u)</p>\n)
    )
  end

  it "autolinks URLs inside literal brackets" do
    options = Markd::Options.new(autolink: true)
    Markd.to_html("[see www.example.com", options).should eq(
      %(<p>[see <a href="http://www.example.com">www.example.com</a></p>\n)
    )
    Markd.to_html("[see https://example.com/a]", options).should eq(
      %(<p>[see <a href="https://example.com/a">https://example.com/a</a>]</p>\n)
    )
  end
end
