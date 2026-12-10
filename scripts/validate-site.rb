#!/usr/bin/env ruby

ROOT = File.expand_path("..", __dir__)
SITE = File.join(ROOT, "_site")

pages = {
  "index.html" => ["en", "https://zhihangzhao.com/"],
  "experience/index.html" => ["en", "https://zhihangzhao.com/experience/"],
  "honors/index.html" => ["en", "https://zhihangzhao.com/honors/"],
  "zh/index.html" => ["zh-CN", "https://zhihangzhao.com/zh/"],
  "zh/experience/index.html" => ["zh-CN", "https://zhihangzhao.com/zh/experience/"],
  "zh/honors/index.html" => ["zh-CN", "https://zhihangzhao.com/zh/honors/"]
}

errors = []
pages.each do |relative_path, (lang, canonical)|
  path = File.join(SITE, relative_path)
  unless File.file?(path)
    errors << "missing generated page: #{relative_path}"
    next
  end

  html = File.read(path, encoding: "UTF-8")
  errors << "#{relative_path}: incorrect html lang" unless html.include?(%(<html lang="#{lang}">))
  errors << "#{relative_path}: incorrect canonical" unless html.include?(%(rel="canonical" href="#{canonical}"))
  %w[en zh-CN x-default].each do |hreflang|
    errors << "#{relative_path}: missing hreflang #{hreflang}" unless html.include?(%(hreflang="#{hreflang}"))
  end
  icon_links = html.scan(/<link\b[^>]*\brel="icon"[^>]*>/i)
  errors << "#{relative_path}: expected exactly 1 icon link, found #{icon_links.length}" unless icon_links.length == 1
  errors << "#{relative_path}: unexpected favicon-dark.png reference" if html.include?("favicon-dark.png")
  errors << "#{relative_path}: missing hero header" unless html.include?(%(<header class="hero">))
  errors << "#{relative_path}: missing active navigation state" unless html.include?(%(aria-current="page"))
  errors << "#{relative_path}: missing accessible language switch" unless html.include?("language-link") && html.include?("fa-language") && html.include?("hreflang=") && html.include?("lang-pair")
  errors << "#{relative_path}: language switch must remain visible before the collapsible links" unless html.match?(/language-link.*?<div id="myLinks">/m)
  unless html.include?("family=Crimson+Pro") && html.include?("family=Source+Sans+3") && html.include?("family=IBM+Plex+Mono")
    errors << "#{relative_path}: upstream font stylesheets missing"
  end

  if lang == "zh-CN"
    unless html.include?("family=Noto+Sans+SC")
      errors << "#{relative_path}: Chinese Noto Sans SC font stylesheet missing"
    end
    if html.include?("family=Noto+Serif+SC")
      errors << "#{relative_path}: unused Noto Serif SC stylesheet should not load on Chinese pages"
    end
    unless html.include?("商业智能")
      errors << "#{relative_path}: missing localized Chinese metadata"
    end
  elsif html.include?("family=Noto+Sans+SC") || html.include?("family=Noto+Serif+SC")
    errors << "#{relative_path}: Chinese fallback fonts should load only on Chinese pages"
  end
end

%w[index.html zh/index.html].each do |relative_path|
  path = File.join(SITE, relative_path)
  next unless File.file?(path)

  html = File.read(path, encoding: "UTF-8")
  errors << "#{relative_path}: missing Contact section" unless html.include?(%(<div class="contact-panel" id="contact" role="region"))
end

not_found = File.join(SITE, "404.html")
if File.file?(not_found)
  html = File.read(not_found, encoding: "UTF-8")
  icon_links = html.scan(/<link\b[^>]*\brel="icon"[^>]*>/i)
  errors << "404.html: expected exactly 1 icon link, found #{icon_links.length}" unless icon_links.length == 1
  errors << "404.html: unexpected favicon-dark.png reference" if html.include?("favicon-dark.png")
  errors << "404.html: missing noindex meta tag" unless html.include?(%(name="robots" content="noindex"))
  errors << "404.html: missing error page content" unless html.include?(%(class="error-page"))
else
  errors << "missing generated page: 404.html"
end

favicon_path = File.join(ROOT, "assets", "img", "favicon.png")
if File.file?(favicon_path)
  favicon_size = File.size(favicon_path)
  errors << "assets/img/favicon.png exceeds 5120 bytes (#{favicon_size} bytes)" if favicon_size > 5120
else
  errors << "missing favicon asset: assets/img/favicon.png"
end

if errors.empty?
  puts "Validated six localized pages, 404 page, hero headers, Contact sections, canonical URLs, and hreflang links."
else
  warn errors.map { |error| "- #{error}" }.join("\n")
  exit 1
end
