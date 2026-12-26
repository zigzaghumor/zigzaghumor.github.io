#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "minitest/autorun"
require "open3"
require "tmpdir"
require "yaml"

require_relative "check-spacing"
require_relative "check-translations"
require_relative "check-upstream-compat"
require_relative "validate-site"

class GuardsTest < Minitest::Test
  REPO_ROOT = File.expand_path("..", __dir__)

  def write_utf8(path, content)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content, encoding: "UTF-8")
  end

  def build_translation_fixture(dir, crlf: false, date_tag: "2026-09-rc.1", template_name: "home-content_v2.html")
    en_content = <<~YAML
      about:
        heading: About
        paragraphs:
          - "First paragraph."
      skills:
        heading: Skills
        groups:
          - label: AI
            items:
              - text: Python
                icon: fab fa-python
      education:
        heading: Education
        entries:
          - school: Warwick
            datetime: "#{date_tag}"
            details:
              - label: Coursework
                text: Econometrics
      experience:
        heading: Experience
        companies:
          - name: Insta360
            datetime: "2024-07"
            roles:
              - title: AI Solution Manager
                summary: Summary
                bullets:
                  - "Delivered agent workflows."
      honors:
        heading: Honors
        items:
          - datetime: "#{date_tag}"
            title: Award
            award: First Prize
    YAML
    en_raw = crlf ? en_content.gsub("\n", "\r\n") : en_content
    FileUtils.mkdir_p(File.join(dir, "_data"))
    File.binwrite(File.join(dir, "_data", "content_en.yml"), en_raw)
    write_utf8(File.join(dir, "_data", "content_zh.yml"), en_content)

    hash = Digest::SHA256.hexdigest(en_content)
    write_utf8(File.join(dir, "_data", "translations.yml"), <<~YAML)
      home:
        en: /
        zh-CN: /zh/
        source: _data/content_en.yml
        target: _data/content_zh.yml
        source_page: index.md
        target_page: zh/index.md
        source_hash: #{hash}
    YAML

    write_utf8(File.join(dir, "_data", "i18n.yml"), <<~YAML)
      en:
        navigation:
          home: Home
        back_to_top: Back to Top
      "zh-CN":
        navigation:
          home: 首页
        back_to_top: 返回顶部
    YAML

    write_utf8(File.join(dir, "index.md"), <<~MD)
      ---
      layout: homepage
      lang: en
      translation_key: home
      permalink: /
      ---

      {% include local/#{template_name} %}
    MD
    write_utf8(File.join(dir, "zh", "index.md"), <<~MD)
      ---
      layout: homepage
      lang: zh-CN
      translation_key: home
      permalink: /zh/
      ---

      {% include local/#{template_name} %}
    MD
  end

  def git!(dir, *args)
    out, err, status = Open3.capture3(
      { "GIT_AUTHOR_NAME" => "Test", "GIT_AUTHOR_EMAIL" => "t@example.com",
        "GIT_COMMITTER_NAME" => "Test", "GIT_COMMITTER_EMAIL" => "t@example.com" },
      "git", *args, chdir: dir
    )
    raise "git #{args.join(' ')} failed: #{err}" unless status.success?

    out.strip
  end

  def setup_upstream_git_fixture(base_dir)
    upstream_dir = File.join(base_dir, "upstream-repo")
    local_dir = File.join(base_dir, "local-repo")
    FileUtils.mkdir_p([upstream_dir, local_dir])

    git!(upstream_dir, "init", "-b", "main")
    write_utf8(File.join(upstream_dir, "_layouts", "default.html"), "<html>v1</html>\n")
    write_utf8(File.join(upstream_dir, "_sass", "minimal-light.scss"), "body { margin: 0; }\n")
    write_utf8(File.join(upstream_dir, "_includes", "head.html"), "<head>v1</head>\n")
    git!(upstream_dir, "add", ".")
    git!(upstream_dir, "commit", "-m", "upstream baseline")
    baseline_sha = git!(upstream_dir, "rev-parse", "HEAD")

    # Local repo has a completely unrelated root history (mirrors real zigzaghumor.github.io)
    git!(local_dir, "init", "-b", "master")
    write_utf8(File.join(local_dir, "_layouts", "default.html"), "<html>local synced v1</html>\n")
    write_utf8(File.join(local_dir, "_sass", "minimal-light.scss"), "body { margin: 0; }\n")
    write_utf8(File.join(local_dir, "_sass", "nav.scss"), ".topnav {}\n")
    write_utf8(File.join(local_dir, "_sass", "local-overrides.scss"), ":root {}\n")
    write_utf8(File.join(local_dir, "_includes", "head.html"), "<head>local synced v1</head>\n")
    write_utf8(File.join(local_dir, "_includes", "local", "navigation.html"), "<a href='/'>Home</a>\n")
    write_utf8(File.join(local_dir, "assets", "css", "style.scss"), "---\n---\n@import \"minimal-light\";\n@import \"nav\";\n@import \"local-overrides\";\n")
    write_utf8(File.join(local_dir, "assets", "js", "back-to-top.js"), "// js\n")
    git!(local_dir, "add", ".")
    git!(local_dir, "commit", "-m", "sync upstream")
    sync_sha = git!(local_dir, "rev-parse", "HEAD")

    write_utf8(File.join(local_dir, "_data", "upstream.yml"), <<~YAML)
      repository: example/upstream-theme
      branch: main
      baseline: #{baseline_sha}
      local_sync_commit: #{sync_sha}
      paths:
        - _layouts
        - _sass
        - assets/css
        - assets/js
        - _includes
      local_exclude:
        - _includes/local
        - _sass/local-overrides.scss
        - assets/js/back-to-top.js
    YAML
    git!(local_dir, "add", "_data/upstream.yml")
    git!(local_dir, "commit", "-m", "record upstream baseline")

    [upstream_dir, local_dir, baseline_sha, sync_sha]
  end

  def test_live_repository_translation_and_upstream_guards_pass
    tr = TranslationChecker.validate(root: REPO_ROOT)
    assert_empty tr[:errors], "Expected live repo translations to pass, got: #{tr[:errors]}"

    up = UpstreamCompatChecker.validate_local(root: REPO_ROOT)
    assert_empty up[:errors], "Expected live repo upstream local guard to pass, got: #{up[:errors]}"

    sp = SpacingChecker.validate(root: REPO_ROOT)
    assert_empty sp, "Expected live repo 4px spacing & Gestalt guard to pass, got: #{sp}"
  end

  def test_spacing_checker_accepts_valid_4px_gestalt_tokens_and_sr_only_exemption
    Dir.mktmpdir do |dir|
      write_utf8(File.join(dir, "_sass", "local-overrides.scss"), <<~SCSS)
        :root {
          --space-0: 0px; --space-1: 4px; --space-2: 8px; --space-3: 12px;
          --space-4: 16px; --space-5: 20px; --space-6: 24px; --space-8: 32px;
          --space-10: 40px; --space-12: 48px; --space-16: 64px; --space-20: 80px; --space-24: 96px;
          --gap-inline-tight: var(--space-1);
          --gap-intra: var(--space-2);
          --gap-sub: var(--space-3);
          --gap-group: var(--space-4);
          --gap-nested-entry: var(--space-6);
          --gap-entry: var(--space-8);
          --gap-section: var(--space-12);
        }
        .sr-only {
          margin: -1px;
        }
        .card {
          padding: var(--space-4);
          margin: 0 0 24px;
        }
      SCSS
      assert_empty SpacingChecker.validate(root: dir)
    end
  end

  def test_spacing_checker_rejects_inverted_gestalt_hierarchy_and_off_grid_pixels
    Dir.mktmpdir do |dir|
      write_utf8(File.join(dir, "_sass", "local-overrides.scss"), <<~SCSS)
        :root {
          --space-0: 0px; --space-1: 4px; --space-2: 8px; --space-3: 12px;
          --space-4: 16px; --space-5: 20px; --space-6: 24px; --space-8: 32px;
          --space-10: 40px; --space-12: 48px; --space-16: 64px; --space-20: 80px; --space-24: 96px;
          --gap-inline-tight: var(--space-4);
          --gap-intra: var(--space-2);
          --gap-sub: var(--space-3);
          --gap-group: var(--space-4);
          --gap-nested-entry: var(--space-6);
          --gap-entry: var(--space-8);
          --gap-section: var(--space-12);
        }
        .bad-card {
          padding: 16px 17px;
          gap: 6px;
        }
      SCSS
      errs = SpacingChecker.validate(root: dir)
      assert(errs.any? { |e| e.include?("Gestalt proximity violation") })
      assert(errs.any? { |e| e.include?("17px is not a multiple of 4px") })
      assert(errs.any? { |e| e.include?("6px is not a multiple of 4px") })
    end
  end

  def test_translation_checker_handles_crlf_prerelease_dates_and_special_template_names
    Dir.mktmpdir do |dir|
      build_translation_fixture(dir, crlf: true, date_tag: "2026-09-alpha.2+build.7", template_name: "home-content.v2-beta.html")
      result = TranslationChecker.validate(root: dir)
      assert_empty result[:errors]
    end
  end

  def test_translation_checker_rejects_divergent_inline_page_prose_and_missing_i18n_keys
    Dir.mktmpdir do |dir|
      build_translation_fixture(dir)
      write_utf8(File.join(dir, "zh", "index.md"), <<~MD)
        ---
        layout: homepage
        lang: zh-CN
        translation_key: home
        permalink: /zh/
        ---

        Hardcoded localized prose bypassing shared template.
      MD
      write_utf8(File.join(dir, "_data", "i18n.yml"), <<~YAML)
        en:
          navigation:
            home: Home
            blog: Blog
        "zh-CN":
          navigation:
            home: 首页
      YAML

      result = TranslationChecker.validate(root: dir)
      assert(result[:errors].any? { |e| e.include?("identical shared template body") })
      assert(result[:errors].any? { |e| e.include?("navigation.blog") })
    end
  end

  def test_translation_checker_rejects_deep_content_and_icon_mismatch
    Dir.mktmpdir do |dir|
      build_translation_fixture(dir)
      zh_path = File.join(dir, "_data", "content_zh.yml")
      zh = YAML.safe_load(File.read(zh_path, encoding: "UTF-8"))
      zh["about"]["paragraphs"] << "Extra untranslated paragraph"
      zh["skills"]["groups"][0]["items"][0]["icon"] = "fab fa-rust"
      write_utf8(zh_path, YAML.dump(zh))

      result = TranslationChecker.validate(root: dir)
      assert(result[:errors].any? { |e| e.include?("about.paragraphs count mismatch") })
      assert(result[:errors].any? { |e| e.include?("items[0].icon mismatch") })
    end
  end

  def test_upstream_checker_exempts_isolated_local_files_across_unrelated_histories
    Dir.mktmpdir do |base|
      upstream_dir, local_dir, = setup_upstream_git_fixture(base)

      # Upstream modifies _sass/minimal-light.scss and _includes/head.html
      write_utf8(File.join(upstream_dir, "_sass", "minimal-light.scss"), "body { margin: 0; color: #222; }\n")
      write_utf8(File.join(upstream_dir, "_includes", "head.html"), "<head>v2</head>\n")
      git!(upstream_dir, "add", ".")
      git!(upstream_dir, "commit", "-m", "upstream v2 update")

      # Local modifies ONLY isolated exempted files (including special filenames in _includes/local/)
      write_utf8(File.join(local_dir, "_sass", "local-overrides.scss"), ":root { --space-1: 4px; }\n")
      write_utf8(File.join(local_dir, "_includes", "local", "special-widget_v2.0-rc1.html"), "<div>ok</div>\n")
      git!(local_dir, "add", ".")
      git!(local_dir, "commit", "-m", "local isolated UI changes")

      result = UpstreamCompatChecker.compare_upstream(root: local_dir, fetch: true, remote_url: upstream_dir)
      assert_empty result[:errors], "Isolated local overrides must not trigger false-positive upstream overlap: #{result[:errors]}"
      assert_equal %w[_includes/head.html _sass/minimal-light.scss], result[:upstream_changed]
      assert_empty result[:overlap]
    end
  end

  def test_upstream_checker_detects_real_overlap_and_enforces_style_import_order
    Dir.mktmpdir do |base|
      upstream_dir, local_dir, = setup_upstream_git_fixture(base)

      # Both upstream and local modify _includes/head.html after sync
      write_utf8(File.join(upstream_dir, "_includes", "head.html"), "<head>upstream v2</head>\n")
      git!(upstream_dir, "add", ".")
      git!(upstream_dir, "commit", "-m", "upstream head update")

      write_utf8(File.join(local_dir, "_includes", "head.html"), "<head>local edit</head>\n")
      git!(local_dir, "add", ".")
      git!(local_dir, "commit", "-m", "local head edit")

      overlap_res = UpstreamCompatChecker.compare_upstream(root: local_dir, fetch: true, remote_url: upstream_dir)
      assert_equal ["_includes/head.html"], overlap_res[:overlap]
      assert(overlap_res[:errors].any? { |e| e.include?("potential integration overlap") })

      # Wrong import order in style.scss is caught by local validation
      write_utf8(File.join(local_dir, "assets", "css", "style.scss"), "---\n---\n@import \"local-overrides\";\n@import \"minimal-light\";\n")
      local_res = UpstreamCompatChecker.validate_local(root: local_dir)
      assert(local_res[:errors].any? { |e| e.include?("local-overrides last") })
    end
  end

  def test_upstream_checker_handles_shallow_clone_exemption_and_invalid_sync_sha
    Dir.mktmpdir do |base|
      _, local_dir, baseline_sha, = setup_upstream_git_fixture(base)

      # Add a newer commit so shallow depth=1 drops the older sync commit
      write_utf8(File.join(local_dir, "_sass", "local-overrides.scss"), ":root { --ok: 1; }\n")
      git!(local_dir, "add", ".")
      git!(local_dir, "commit", "-m", "post-sync commit")

      shallow_dir = File.join(base, "shallow-clone")
      git!(base, "clone", "--depth", "1", "file://#{local_dir}", shallow_dir)
      shallow_res = UpstreamCompatChecker.validate_local(root: shallow_dir)
      assert_empty shallow_res[:errors], "Shallow clone must exempt truncated sync history: #{shallow_res[:errors]}"

      # In full clone, bogus 40-hex sync commit must fail
      write_utf8(File.join(local_dir, "_data", "upstream.yml"), <<~YAML)
        repository: example/upstream-theme
        branch: main
        baseline: #{baseline_sha}
        local_sync_commit: #{'deadbeef' * 5}
        paths:
          - _layouts
        local_exclude:
          - _includes/local
          - _sass/local-overrides.scss
      YAML
      bad_res = UpstreamCompatChecker.validate_local(root: local_dir)
      assert(bad_res[:errors].any? { |e| e.include?("not found in local git history") })
    end
  end

  def test_site_validator_catches_unnormalized_mailto_and_404_prefix_regressions
    errors = []
    SiteValidator.check_mailto_links("index.html", '<a href="mailto:user (at) example.com?subject=Hi">Mail</a>', errors)
    assert_equal 1, errors.length
    assert_includes errors.first, "unnormalized or invalid mailto"

    clean_errors = []
    SiteValidator.check_mailto_links("index.html", '<a href="mailto:user@example.com?subject=Collaboration%20Inquiry">Mail</a>', clean_errors)
    assert_empty clean_errors

    Dir.mktmpdir do |dir|
      site_dir = File.join(dir, "_site")
      FileUtils.mkdir_p(File.join(dir, "assets", "img"))
      File.binwrite(File.join(dir, "assets", "img", "favicon.png"), "png")
      write_utf8(File.join(site_dir, "404.html"), <<~HTML)
        <!DOCTYPE html><html lang="en"><head>
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="robots" content="noindex">
        <link rel="icon" href="/assets/img/favicon.png" />
        </head><body>
        <div class="error-page"></div>
        <script>if (window.location.pathname.indexOf('/zh') === 0) {}</script>
        <button type="button" id="back-to-top" hidden>Back to Top</button>
        <script src="/assets/js/back-to-top.js" defer></script>
        </body></html>
      HTML

      val_errors = SiteValidator.validate(root: dir, site_dir: site_dir)
      assert(val_errors.any? { |e| e.include?("/zh prefix check must enforce segment boundary") })
      assert(val_errors.any? { |e| e.include?("missing synchronized Chinese navigation") })
    end
  end
end
