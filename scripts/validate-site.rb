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

check_common_regressions = lambda do |relative_path, html|
  unless html.include?(%(<meta name="viewport" content="width=device-width, initial-scale=1" />))
    errors << "#{relative_path}: missing clean viewport meta tag"
  end
  errors << "#{relative_path}: legacy scale.fix.js script should not be present" if html.include?("scale.fix.js")
  errors << "#{relative_path}: viewport must not restrict zoom with maximum-scale" if html.include?("maximum-scale")
  errors << "#{relative_path}: legacy vanilla-back-to-top script should not be present" if html.include?("vanilla-back-to-top")
  unless html.include?(%(<button type="button" id="back-to-top" hidden>))
    errors << "#{relative_path}: missing native hidden back-to-top button"
  end
  unless html.match?(%r{<script\s+src="[^"]*assets/js/back-to-top\.js"\s+defer></script>})
    errors << "#{relative_path}: missing deferred back-to-top.js script"
  end
end

pages.each do |relative_path, (lang, canonical)|
  path = File.join(SITE, relative_path)
  unless File.file?(path)
    errors << "missing generated page: #{relative_path}"
    next
  end

  html = File.read(path, encoding: "UTF-8")
  check_common_regressions.call(relative_path, html)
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
  errors << "#{relative_path}: missing accessible language switch" unless html.include?("language-link") && html.include?("site-icon-language") && html.include?("hreflang=") && html.include?("lang-pair")
  target_lang = lang == "zh-CN" ? "en" : "zh-CN"
  language_link_tag = html[/<a\b[^>]*class="[^"]*language-link[^"]*"[^>]*>/]
  if language_link_tag.nil?
    errors << "#{relative_path}: missing language-link anchor"
  else
    errors << "#{relative_path}: language-link anchor must not set lang" if language_link_tag.match?(/\slang=/)
    errors << "#{relative_path}: language-link anchor must not override accessible name with aria-label" if language_link_tag.match?(/\baria-label=/)
  end
  errors << "#{relative_path}: lang-target must declare lang=\"#{target_lang}\"" unless html.include?(%(<span class="lang-target" lang="#{target_lang}">))
  errors << "#{relative_path}: topnav DOM order must follow visual order (button.icon -> #myLinks -> language-link)" unless html.match?(/<button\b[^>]*class="icon".*?<div id="myLinks">.*?language-link/m)
  unless html.include?("family=Source+Sans+3:wght@400;500;600;700") && html.include?("family=IBM+Plex+Mono:wght@500")
    errors << "#{relative_path}: upstream font stylesheets missing"
  end
  unless html.include?(%(rel="preload" as="style")) && html.include?(%(<noscript><link rel="stylesheet"))
    errors << "#{relative_path}: Google Fonts stylesheet must load asynchronously with noscript fallback"
  end
  if html.include?("family=Ubuntu+Mono")
    errors << "#{relative_path}: unused Ubuntu Mono font should not load"
  end
  if html.include?("family=Noto+Sans+SC") || html.include?("family=Noto+Serif+SC")
    errors << "#{relative_path}: external Noto CJK font stylesheets should not load"
  end

  if lang == "zh-CN"
    if html.include?("family=Crimson+Pro")
      errors << "#{relative_path}: unused Crimson Pro font should not load on Chinese pages"
    end
    unless html.include?("商业智能")
      errors << "#{relative_path}: missing localized Chinese metadata"
    end
  else
    unless html.include?("family=Crimson+Pro:ital,wght@0,400;0,600;1,500;1,600")
      errors << "#{relative_path}: Crimson Pro font stylesheet missing on non-Chinese page"
    end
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
  check_common_regressions.call("404.html", html)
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
