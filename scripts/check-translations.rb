#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "yaml"

module TranslationChecker
  module_function

  def parse_page(path)
    content = File.read(path, encoding: "UTF-8").gsub("\r\n", "\n")
    match = content.match(/\A---\s*\n(.*?)\n---\s*\n(.*)\z/m)
    raise "missing front matter: #{path}" unless match

    meta = YAML.safe_load(match[1]) || {}
    body = match[2].strip
    [meta, body]
  end

  def collect_key_paths(node, prefix = "")
    return [] unless node.is_a?(Hash)

    node.keys.map(&:to_s).sort.flat_map do |key|
      full = prefix.empty? ? key : "#{prefix}.#{key}"
      val = node[key]
      val.is_a?(Hash) ? collect_key_paths(val, full) : [[full, val]]
    end
  end

  def check_i18n_parity(i18n_data, errors)
    unless i18n_data.is_a?(Hash) && i18n_data["en"].is_a?(Hash) && i18n_data["zh-CN"].is_a?(Hash)
      errors << "i18n parity: _data/i18n.yml must define both 'en' and 'zh-CN' maps"
      return
    end

    en_entries = collect_key_paths(i18n_data["en"]).to_h
    zh_entries = collect_key_paths(i18n_data["zh-CN"]).to_h

    (en_entries.keys - zh_entries.keys).each do |missing|
      errors << "i18n parity: key '#{missing}' missing in zh-CN"
    end
    (zh_entries.keys - en_entries.keys).each do |extra|
      errors << "i18n parity: key '#{extra}' missing in en"
    end

    en_entries.each do |key, val|
      errors << "i18n parity: en.#{key} must be a non-empty string" if val.nil? || val.to_s.strip.empty?
    end
    zh_entries.each do |key, val|
      errors << "i18n parity: zh-CN.#{key} must be a non-empty string" if val.nil? || val.to_s.strip.empty?
    end
  end

  def check_content_parity(en_data, zh_data, errors)
    en_paragraphs = en_data.dig("about", "paragraphs") || []
    zh_paragraphs = zh_data.dig("about", "paragraphs") || []
    if en_paragraphs.length != zh_paragraphs.length
      errors << "content parity: about.paragraphs count mismatch between en and zh"
    end

    en_groups = en_data.dig("skills", "groups") || []
    zh_groups = zh_data.dig("skills", "groups") || []
    if en_groups.length != zh_groups.length
      errors << "content parity: skills.groups count mismatch between en and zh"
    else
      en_groups.zip(zh_groups).each_with_index do |(eg, zg), gidx|
        eitems = eg["items"] || []
        zitems = zg["items"] || []
        if eitems.length != zitems.length
          errors << "content parity: skills.groups[#{gidx}].items count mismatch"
          next
        end
        eitems.zip(zitems).each_with_index do |(ei, zi), iidx|
          if ei["icon"].to_s != zi["icon"].to_s
            errors << "content parity: skills.groups[#{gidx}].items[#{iidx}].icon mismatch"
          end
        end
      end
    end

    en_edu = en_data.dig("education", "entries") || []
    zh_edu = zh_data.dig("education", "entries") || []
    if en_edu.length != zh_edu.length
      errors << "content parity: education.entries count mismatch between en and zh"
    else
      en_edu.zip(zh_edu).each_with_index do |(ee, ze), idx|
        if ee["datetime"].to_s != ze["datetime"].to_s
          errors << "content parity: education.entries[#{idx}].datetime mismatch"
        end
        if (ee["details"] || []).length != (ze["details"] || []).length
          errors << "content parity: education.entries[#{idx}].details count mismatch"
        end
      end
    end

    en_companies = en_data.dig("experience", "companies") || []
    zh_companies = zh_data.dig("experience", "companies") || []
    if en_companies.length != zh_companies.length
      errors << "content parity: experience.companies count mismatch between en and zh"
    else
      en_companies.zip(zh_companies).each_with_index do |(ec, zc), idx|
        if ec["datetime"].to_s != zc["datetime"].to_s
          errors << "content parity: experience.companies[#{idx}].datetime mismatch"
        end
        er = ec["roles"] || []
        zr = zc["roles"] || []
        if er.length != zr.length
          errors << "content parity: experience.companies[#{idx}].roles count mismatch"
          next
        end
        er.zip(zr).each_with_index do |(r1, r2), ridx|
          t1 = !r1["title"].to_s.strip.empty?
          t2 = !r2["title"].to_s.strip.empty?
          if t1 != t2
            errors << "content parity: experience.companies[#{idx}].roles[#{ridx}].title presence mismatch"
          end
          s1 = !r1["summary"].to_s.strip.empty?
          s2 = !r2["summary"].to_s.strip.empty?
          if s1 != s2
            errors << "content parity: experience.companies[#{idx}].roles[#{ridx}].summary presence mismatch"
          end
          if (r1["bullets"] || []).length != (r2["bullets"] || []).length
            errors << "content parity: experience.companies[#{idx}].roles[#{ridx}].bullets count mismatch"
          end
        end
      end
    end

    en_honors = en_data.dig("honors", "items") || []
    zh_honors = zh_data.dig("honors", "items") || []
    if en_honors.length != zh_honors.length
      errors << "content parity: honors.items count mismatch between en and zh"
    else
      en_honors.zip(zh_honors).each_with_index do |(eh, zh), idx|
        if eh["datetime"].to_s != zh["datetime"].to_s
          errors << "content parity: honors.items[#{idx}].datetime mismatch"
        end
      end
    end
  end

  def validate(root:, update: false)
    data_path = File.join(root, "_data", "translations.yml")
    errors = []
    unless File.file?(data_path)
      return { errors: ["missing _data/translations.yml"], updated: false }
    end

    translations = YAML.safe_load(File.read(data_path, encoding: "UTF-8")) || {}

    translations.each do |key, entry|
      source = File.join(root, entry.fetch("source"))
      target = File.join(root, entry.fetch("target"))
      source_page = File.join(root, entry.fetch("source_page"))
      target_page = File.join(root, entry.fetch("target_page"))

      [source, target, source_page, target_page].each do |path|
        errors << "#{key}: missing #{path.delete_prefix(root + File::SEPARATOR)}" unless File.file?(path)
      end
      next unless [source, target, source_page, target_page].all? { |path| File.file?(path) }

      normalized_source = File.binread(source).gsub("\r\n", "\n")
      current_hash = Digest::SHA256.hexdigest(normalized_source)
      if update
        entry["source_hash"] = current_hash
      elsif current_hash != entry["source_hash"]
        errors << "#{key}: English source changed; review #{entry['target']} and run this script with --update"
      end

      begin
        source_meta, source_body = parse_page(source_page)
        target_meta, target_body = parse_page(target_page)
      rescue RuntimeError => e
        errors << "#{key}: #{e.message}"
        next
      end

      errors << "#{key}: English translation_key mismatch" unless source_meta["translation_key"] == key
      errors << "#{key}: Chinese translation_key mismatch" unless target_meta["translation_key"] == key
      errors << "#{key}: English lang must be en" unless source_meta["lang"] == "en"
      errors << "#{key}: Chinese lang must be zh-CN" unless target_meta["lang"] == "zh-CN"
      errors << "#{key}: English permalink mismatch" unless source_meta["permalink"] == entry["en"]
      errors << "#{key}: Chinese permalink mismatch" unless target_meta["permalink"] == entry["zh-CN"]
      errors << "#{key}: paired pages must share identical layout" unless source_meta["layout"] == target_meta["layout"]
      if source_body != target_body
        errors << "#{key}: paired pages must render identical shared template body"
      end
      unless source_body.match?(/\A\{%-?\s*include\s+local\/[a-zA-Z0-9_.-]+\s*-?%\}\z/)
        errors << "#{key}: route page body must delegate solely to a shared _includes/local/ template"
      end
    end

    en_content_path = File.join(root, "_data", "content_en.yml")
    zh_content_path = File.join(root, "_data", "content_zh.yml")
    if File.file?(en_content_path) && File.file?(zh_content_path)
      en_data = YAML.safe_load(File.read(en_content_path, encoding: "UTF-8")) || {}
      zh_data = YAML.safe_load(File.read(zh_content_path, encoding: "UTF-8")) || {}
      check_content_parity(en_data, zh_data, errors)
    else
      errors << "content parity: missing _data/content_en.yml or _data/content_zh.yml"
    end

    i18n_path = File.join(root, "_data", "i18n.yml")
    if File.file?(i18n_path)
      i18n_data = YAML.safe_load(File.read(i18n_path, encoding: "UTF-8"))
      check_i18n_parity(i18n_data, errors)
    else
      errors << "i18n parity: missing _data/i18n.yml"
    end

    if update && errors.empty?
      File.write(data_path, YAML.dump(translations), encoding: "UTF-8")
      return { errors: [], updated: true }
    end

    { errors: errors, updated: false }
  end
end

if $PROGRAM_NAME == __FILE__
  root = File.expand_path("..", __dir__)
  result = TranslationChecker.validate(root: root, update: ARGV.include?("--update"))
  if result[:errors].empty?
    if result[:updated]
      puts "Updated translation source hashes."
    else
      puts "Translation mappings, shared templates, i18n keys, structural parity, and source hashes are current."
    end
  else
    warn result[:errors].map { |error| "- #{error}" }.join("\n")
    exit 1
  end
end
