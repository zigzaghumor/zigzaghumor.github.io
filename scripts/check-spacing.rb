#!/usr/bin/env ruby
# frozen_string_literal: true

module SpacingChecker
  REQUIRED_SPACE_TOKENS = %w[
    --space-0 --space-1 --space-2 --space-3 --space-4 --space-5
    --space-6 --space-8 --space-10 --space-12 --space-16 --space-20 --space-24
  ].freeze

  GESTALT_LADDER = %w[
    --gap-inline-tight
    --gap-intra
    --gap-sub
    --gap-group
    --gap-nested-entry
    --gap-entry
    --gap-section
  ].freeze

  SPACING_PROP = /\A(margin(?:-(?:top|right|bottom|left|inline(?:-start|-end)?|block(?:-start|-end)?))?|padding(?:-(?:top|right|bottom|left|inline(?:-start|-end)?|block(?:-start|-end)?))?|gap|row-gap|column-gap|scroll-margin-top)\z/

  module_function

  def strip_comments(scss)
    scss.gsub(%r{/\*.*?\*/}m, "")
  end

  def extract_root_tokens(clean_scss)
    tokens = {}
    # Only inspect top-level :root block (before @media overrides)
    top_level = clean_scss.split(/@media\b/).first || ""
    top_level.scan(/:root\s*\{([^}]*)\}/m).flatten.each do |body|
      body.scan(/(--[a-zA-Z0-9_-]+)\s*:\s*([^;]+);/) do |name, val|
        tokens[name] = val.strip
      end
    end
    tokens
  end

  def resolve_px(token_name, tokens, depth = 0)
    return nil if depth > 6

    raw = tokens[token_name]
    return nil unless raw

    if raw.match?(/\A-?\d+(?:\.\d+)?px\z/)
      raw.sub("px", "").to_f
    elsif (m = raw.match(/\Avar\((--[a-zA-Z0-9_-]+)\)\z/))
      resolve_px(m[1], tokens, depth + 1)
    end
  end

  def multiple_of_4?(num)
    (num % 4).abs < 1e-6
  end

  def validate(root:, scss_rel_path: "_sass/local-overrides.scss")
    path = File.join(root, scss_rel_path)
    return ["missing #{scss_rel_path}"] unless File.file?(path)

    errors = []
    raw_scss = File.read(path, encoding: "UTF-8")
    clean = strip_comments(raw_scss)
    tokens = extract_root_tokens(clean)

    REQUIRED_SPACE_TOKENS.each do |tok|
      px = resolve_px(tok, tokens)
      if px.nil?
        errors << "#{scss_rel_path}: missing required 4px scale token #{tok}"
      elsif !multiple_of_4?(px)
        errors << "#{scss_rel_path}: token #{tok} (#{px}px) must be a multiple of 4px"
      end
    end

    ladder_values = []
    GESTALT_LADDER.each do |tok|
      px = resolve_px(tok, tokens)
      if px.nil?
        errors << "#{scss_rel_path}: missing Gestalt proximity token #{tok}"
      else
        errors << "#{scss_rel_path}: Gestalt token #{tok} (#{px}px) must be a multiple of 4px" unless multiple_of_4?(px)
        ladder_values << [tok, px]
      end
    end

    if ladder_values.length == GESTALT_LADDER.length
      ladder_values.each_cons(2) do |(smaller_name, smaller_px), (larger_name, larger_px)|
        unless smaller_px < larger_px
          errors << "#{scss_rel_path}: Gestalt proximity violation: #{smaller_name} (#{smaller_px}px) must be strictly less than #{larger_name} (#{larger_px}px)"
        end
      end
    end

    current_selector = ""
    raw_scss.each_line.with_index(1) do |line, lineno|
      stripped = line.gsub(%r{/\*.*?\*/}, "").strip
      next if stripped.empty? || stripped.start_with?("/*", "*")

      if stripped.end_with?("{") && !stripped.start_with?("@")
        current_selector = stripped.sub(/\{\z/, "").strip
        next
      end

      next unless (m = stripped.match(/\A([a-zA-Z-]+)\s*:\s*([^;]+);/))

      prop = m[1].downcase
      val = m[2].strip
      next unless prop.match?(SPACING_PROP)

      # Exempt standard screen-reader 1px negative clip margin in .sr-only
      next if current_selector == ".sr-only" && prop == "margin" && val == "-1px"

      val.scan(/(-?\d+(?:\.\d+)?)px\b/).flatten.each do |num_str|
        px = num_str.to_f
        unless multiple_of_4?(px)
          errors << "#{scss_rel_path}:#{lineno}: off-grid spacing '#{prop}: #{val}' (#{num_str}px is not a multiple of 4px)"
        end
      end
    end

    errors
  end
end

if $PROGRAM_NAME == __FILE__
  root = File.expand_path("..", __dir__)
  errors = SpacingChecker.validate(root: root)
  if errors.empty?
    puts "4px spacing scale tokens, Gestalt proximity ladder, and SCSS spacing declarations are valid."
  else
    warn errors.map { |e| "- #{e}" }.join("\n")
    exit 1
  end
end
