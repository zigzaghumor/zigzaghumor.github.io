#!/usr/bin/env ruby
# frozen_string_literal: true

require "open3"
require "yaml"

module UpstreamCompatChecker
  HEX_SHA = /\A[0-9a-f]{40}\z/i

  module_function

  def git(root, *args)
    out, err, status = Open3.capture3("git", *args, chdir: root)
    [out.strip, err.strip, status.success?]
  end

  def shallow_repo?(root)
    out, _, ok = git(root, "rev-parse", "--is-shallow-repository")
    ok && out == "true"
  end

  def excluded_path?(rel_path, exclude_list)
    normalized = rel_path.tr("\\", "/").sub(%r{\A\./}, "")
    exclude_list.any? do |ex|
      clean_ex = ex.tr("\\", "/").sub(%r{/\z}, "")
      normalized == clean_ex || normalized.start_with?("#{clean_ex}/")
    end
  end

  def validate_local(root:)
    errors = []
    config_path = File.join(root, "_data", "upstream.yml")
    unless File.file?(config_path)
      return { errors: ["missing _data/upstream.yml"], config: nil }
    end

    config = YAML.safe_load(File.read(config_path, encoding: "UTF-8")) || {}
    repo = config["repository"].to_s.strip
    branch = config["branch"].to_s.strip
    baseline = config["baseline"].to_s.strip
    local_sync = config["local_sync_commit"].to_s.strip
    paths = Array(config["paths"]).map(&:to_s).map(&:strip).reject(&:empty?)
    local_exclude = Array(config["local_exclude"]).map(&:to_s).map(&:strip).reject(&:empty?)

    errors << "upstream.yml: repository must match owner/name" unless repo.match?(%r{\A[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\z})
    errors << "upstream.yml: branch must be non-empty" if branch.empty?
    errors << "upstream.yml: baseline must be a 40-char commit SHA" unless baseline.match?(HEX_SHA)
    errors << "upstream.yml: local_sync_commit must be a 40-char commit SHA" unless local_sync.match?(HEX_SHA)
    errors << "upstream.yml: paths must be non-empty" if paths.empty?

    %w[_includes/local _sass/local-overrides.scss].each do |required_isolated|
      unless local_exclude.include?(required_isolated)
        errors << "upstream.yml: local_exclude must isolate #{required_isolated}"
      end
      full = File.join(root, required_isolated)
      unless File.exist?(full)
        errors << "upstream isolation: missing #{required_isolated}"
      end
    end

    paths.each do |rel|
      errors << "upstream.yml: tracked path '#{rel}' does not exist" unless File.exist?(File.join(root, rel))
    end

    style_entry = File.join(root, "assets", "css", "style.scss")
    if File.file?(style_entry)
      imports = File.read(style_entry, encoding: "UTF-8").scan(/@import\s+["']([^"']+)["']/).flatten
      expected = %w[minimal-light nav local-overrides]
      unless imports == expected
        errors << "assets/css/style.scss: expected imports #{expected.inspect} with local-overrides last, found #{imports.inspect}"
      end
    else
      errors << "missing assets/css/style.scss"
    end

    if local_sync.match?(HEX_SHA) && File.exist?(File.join(root, ".git"))
      _, _, has_commit = git(root, "cat-file", "-e", "#{local_sync}^{commit}")
      if !has_commit && !shallow_repo?(root)
        errors << "upstream.yml: local_sync_commit #{local_sync} not found in local git history"
      elsif has_commit
        _, _, is_anc = git(root, "merge-base", "--is-ancestor", local_sync, "HEAD")
        errors << "upstream.yml: local_sync_commit #{local_sync} is not an ancestor of HEAD" unless is_anc
      end
    end

    { errors: errors, config: config }
  end

  def compare_upstream(root:, fetch: false, remote_url: nil)
    local = validate_local(root: root)
    return local.merge(overlap: [], upstream_changed: [], unchanged: false) unless local[:errors].empty?

    config = local[:config]
    errors = []
    repo = config["repository"].strip
    branch = config["branch"].strip
    baseline = config["baseline"].strip
    local_sync = config["local_sync_commit"].strip
    paths = Array(config["paths"])
    local_exclude = Array(config["local_exclude"])

    target_url = remote_url || "https://github.com/#{repo}.git"
    existing_url, _, has_remote = git(root, "remote", "get-url", "upstream")
    if !has_remote
      _, err, ok = git(root, "remote", "add", "upstream", target_url)
      return { errors: ["unable to add upstream remote: #{err}"], overlap: [], upstream_changed: [], unchanged: false } unless ok
    elsif remote_url && existing_url != target_url
      git(root, "remote", "set-url", "upstream", target_url)
    end

    if fetch
      _, err, ok = git(root, "fetch", "upstream", branch)
      return { errors: ["unable to fetch upstream: #{err}"], overlap: [], upstream_changed: [], unchanged: false } unless ok
    end

    _, _, has_baseline = git(root, "cat-file", "-e", "#{baseline}^{commit}")
    unless has_baseline
      return { errors: ["baseline commit #{baseline} is unavailable (run with --fetch)"], overlap: [], upstream_changed: [], unchanged: false }
    end

    latest, _, has_ref = git(root, "rev-parse", "upstream/#{branch}")
    unless has_ref
      return { errors: ["upstream/#{branch} ref is unavailable (run with --fetch)"], overlap: [], upstream_changed: [], unchanged: false }
    end

    if latest == baseline
      return { errors: [], overlap: [], upstream_changed: [], unchanged: true, baseline: baseline }
    end

    _, _, is_anc = git(root, "merge-base", "--is-ancestor", baseline, latest)
    unless is_anc
      return { errors: ["upstream history no longer contains recorded baseline #{baseline}"], overlap: [], upstream_changed: [], unchanged: false }
    end

    up_out, _, _ = git(root, "diff", "--name-only", "#{baseline}..#{latest}", "--", *paths)
    loc_out, _, _ = git(root, "diff", "--name-only", "#{local_sync}..HEAD", "--", *paths)

    upstream_changed = up_out.lines.map(&:strip).reject(&:empty?).reject { |p| excluded_path?(p, local_exclude) }.uniq.sort
    local_changed = loc_out.lines.map(&:strip).reject(&:empty?).reject { |p| excluded_path?(p, local_exclude) }.uniq.sort
    overlap = (upstream_changed & local_changed).sort

    unless overlap.empty?
      errors << "potential integration overlap:\n  #{overlap.join("\n  ")}"
    end

    {
      errors: errors,
      overlap: overlap,
      upstream_changed: upstream_changed,
      local_changed: local_changed,
      unchanged: false,
      baseline: baseline,
      latest: latest
    }
  end
end

if $PROGRAM_NAME == __FILE__
  root = File.expand_path("..", __dir__)
  if ARGV.include?("--fetch") || ARGV.include?("--compare")
    result = UpstreamCompatChecker.compare_upstream(root: root, fetch: ARGV.include?("--fetch"))
    if result[:errors].empty?
      if result[:unchanged]
        puts "Upstream is unchanged at #{result[:baseline]}."
      else
        puts "Changed upstream tracked paths (#{result[:upstream_changed].length}):"
        result[:upstream_changed].each { |p| puts "  #{p}" }
        puts "Upstream changes do not overlap locally modified tracked files."
      end
    else
      warn result[:errors].map { |e| "- #{e}" }.join("\n")
      exit 1
    end
  else
    result = UpstreamCompatChecker.validate_local(root: root)
    if result[:errors].empty?
      puts "Upstream metadata, sync baseline, and local customization boundaries are valid."
    else
      warn result[:errors].map { |e| "- #{e}" }.join("\n")
      exit 1
    end
  end
end
